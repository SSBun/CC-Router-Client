import SwiftUI

enum ProviderFormMode: Identifiable, Codable, Hashable {
    case add
    case edit(String)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let name): "edit-\(name)"
        }
    }
}

struct ProviderFormView: View {
    let mode: ProviderFormMode
    let configManager: ConfigManager
    let onBack: () -> Void

    @State private var name = ""
    @State private var type: ProviderType = .anthropicCompatible
    @State private var baseUrl = ""
    @State private var apiKey = ""
    @State private var customHeaders = ""
    @State private var modelEntries: [ModelDef] = []
    @State private var newModelId = ""
    @State private var newModelContext = ""
    @State private var editingModelIndex: Int?
    @State private var errorMessage: String?

    // Fetch models state
    @State private var fetchedModels: [ModelDef] = []
    @State private var selectedModelIds: Set<String> = []
    @State private var isFetchingModels = false
    @State private var showModelPicker = false
    @State private var toast: ToastItem?

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            formContent
            footer
        }
        .toastOverlay($toast)
    }

    // MARK: - Form

    private var formContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                field("Name") {
                    TextField("e.g. Anthropic, OpenRouter, Local Proxy", text: $name)
                        .textFieldStyle(.roundedBorder)
                }

                field("Provider Type") {
                    Picker("", selection: $type) {
                        ForEach(ProviderType.allCases, id: \.self) { t in
                            Text(t.displayName).tag(t)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }

                field("Base URL") {
                    TextField("https://api.anthropic.com", text: $baseUrl)
                        .textFieldStyle(.roundedBorder)
                    Text("API endpoint root — no trailing slash")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.appSecondaryText)
                }

                field("API Key") {
                    SecureField("sk-ant-...", text: $apiKey)
                        .textFieldStyle(.roundedBorder)
                    Text("Supports ${ENV_VAR} syntax for environment variables")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.appSecondaryText)
                }

                field("Custom Headers") {
                    TextEditor(text: $customHeaders)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.appText)
                        .frame(minHeight: 64)
                        .overlay {
                            if customHeaders.isEmpty {
                                Text("KEY=VALUE\nOne per line")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(Color.appPlaceholder)
                                    .allowsHitTesting(false)
                                    .padding(.top, 8)
                                    .padding(.leading, 4)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color.appSeparator)
                        }
                    Text("One per line, KEY=VALUE format")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.appSecondaryText)
                }

                modelsField

                if let error = errorMessage {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.appError)
                }
            }
            .padding(16)
        }
    }

    // MARK: - Models Field

    private var modelsField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("MODELS")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.appSecondaryText)
                Spacer()
                Text("\(modelEntries.count) model\(modelEntries.count == 1 ? "" : "s")")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.appSecondaryText)
                if !fetchedModels.isEmpty {
                    Button {
                        showModelPicker = true
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .popover(isPresented: $showModelPicker) {
                        modelPickerPopover
                    }
                }
                Button {
                    fetchModels()
                } label: {
                    if isFetchingModels {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.down.circle")
                            .font(.system(size: 11))
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(baseUrl.isEmpty || isFetchingModels)
                .help("Fetch available models from provider API")
            }

            // Add / edit row
            HStack(spacing: 6) {
                TextField("model-id", text: $newModelId)
                    .font(.system(size: 11, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: .infinity)

                TextField("ctx", text: $newModelContext)
                    .font(.system(size: 11, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 56)

                if editingModelIndex != nil {
                    Button {
                        cancelEdit()
                    } label: {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    addOrUpdateModel()
                } label: {
                    Image(systemName: editingModelIndex != nil ? "checkmark.circle.fill" : "plus.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.appAccent)
                }
                .buttonStyle(.plain)
                .disabled(newModelId.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            // Model list
            VStack(spacing: 0) {
                ForEach(Array(modelEntries.enumerated()), id: \.offset) { idx, model in
                    modelCell(idx: idx, model: model)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(modelEntries.isEmpty ? Color.clear : Color.appSeparator)
            }
        }
    }

    private func modelCell(idx: Int, model: ModelDef) -> some View {
        let isEditingThis = editingModelIndex == idx

        return HStack(spacing: 8) {
            Text(model.id)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(isEditingThis ? Color.appAccent : Color.appText)
                .lineLimit(1)

            Spacer()

            if let cw = model.contextWindow {
                Text(formatContext(cw))
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.appAccent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.appAccent.opacity(0.1))
                    .clipShape(Capsule())
            }

            Button {
                startEdit(idx: idx)
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.appSecondaryText)
            }
            .buttonStyle(.plain)

            Button {
                modelEntries.remove(at: idx)
                if editingModelIndex == idx { cancelEdit() }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.appSecondaryText.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isEditingThis ? Color.appAccent.opacity(0.06) : Color.clear)
        .overlay(alignment: .bottom) {
            if idx < modelEntries.count - 1 {
                Divider().padding(.leading, 10)
            }
        }
    }

    // MARK: - Model Picker Popover

    private var modelPickerPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Available Models")
                .font(.system(size: 12, weight: .semibold))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(fetchedModels, id: \.id) { model in
                        Toggle(isOn: Binding(
                            get: { selectedModelIds.contains(model.id) },
                            set: { onSelect in
                                if onSelect {
                                    selectedModelIds.insert(model.id)
                                } else {
                                    selectedModelIds.remove(model.id)
                                }
                            }
                        )) {
                            HStack(spacing: 4) {
                                Text(model.id)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Color.appText)
                                    .lineLimit(1)
                                if let cw = model.contextWindow {
                                    Text(formatContext(cw))
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(Color.appSecondaryText)
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
            .frame(maxHeight: 250)

            HStack {
                Button("Select All") {
                    selectedModelIds = Set(fetchedModels.map(\.id))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Deselect All") {
                    selectedModelIds.removeAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("Apply") {
                    applySelectedModels()
                    showModelPicker = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .frame(width: 340)
    }

    private func field(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label.uppercased())
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.appSecondaryText)
            content()
        }
    }

    // MARK: - Model editing

    private func startEdit(idx: Int) {
        let model = modelEntries[idx]
        newModelId = model.id
        newModelContext = model.contextWindow.map(String.init) ?? ""
        editingModelIndex = idx
    }

    private func cancelEdit() {
        newModelId = ""
        newModelContext = ""
        editingModelIndex = nil
    }

    private func addOrUpdateModel() {
        let trimmedId = newModelId.trimmingCharacters(in: .whitespaces)
        guard !trimmedId.isEmpty else { return }

        let cw = Int(newModelContext.trimmingCharacters(in: .whitespaces))
        let model = ModelDef(id: trimmedId, contextWindow: cw)

        if let idx = editingModelIndex {
            modelEntries[idx] = model
        } else {
            modelEntries.append(model)
        }
        cancelEdit()
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 8) {
            Button("Cancel") { onBack() }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .keyboardShortcut(.cancelAction)

            Button("Save Provider") { save() }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: - Fetch Models

    private func fetchModels() {
        let trimmedUrl = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedUrl.isEmpty else {
            showToast("Base URL is required to fetch models", isError: true, storage: $toast)
            return
        }

        isFetchingModels = true
        errorMessage = nil

        let urlStr = "\(trimmedUrl)/v1/models"

        guard let url = URL(string: urlStr) else {
            showToast("Invalid URL: \(urlStr)", isError: true, storage: $toast)
            isFetchingModels = false
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15

        switch type {
        case .anthropicCompatible:
            request.setValue(trimmedKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        case .openaiCompatible:
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
        }

        URLSession.shared.dataTask(with: request) { data, _, error in
            Task { @MainActor in
                isFetchingModels = false

                if let error {
                    showToast("Fetch failed: \(error.localizedDescription)", isError: true, storage: $toast)
                    return
                }

                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let modelsArray = json["data"] as? [[String: Any]] else {
                    showToast("Invalid response from provider", isError: true, storage: $toast)
                    return
                }

                fetchedModels = modelsArray.compactMap { entry in
                    guard let id = entry["id"] as? String else { return nil }
                    let cw = entry["context_window"] as? Int
                    return ModelDef(id: id, contextWindow: cw)
                }.sorted { $0.id < $1.id }
                if fetchedModels.isEmpty {
                    showToast("No models found", isError: true, storage: $toast)
                } else {
                    showToast("Found \(fetchedModels.count) models", isError: false, storage: $toast)
                    selectedModelIds = Set(modelEntries.map(\.id))
                    showModelPicker = true
                }
            }
        }.resume()
    }

    private func applySelectedModels() {
        for modelId in selectedModelIds.sorted() {
            if !modelEntries.contains(where: { $0.id == modelId }) {
                if let fetched = fetchedModels.first(where: { $0.id == modelId }) {
                    modelEntries.append(fetched)
                } else {
                    modelEntries.append(ModelDef(id: modelId))
                }
            }
        }
        // Remove unselected models
        modelEntries = modelEntries.filter { selectedModelIds.contains($0.id) }
    }

    private func formatContext(_ n: Int) -> String {
        if n >= 1_000_000 { return "\(n / 1_000_000)M" }
        return "\(n / 1000)K"
    }

    // MARK: - Actions

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUrl = baseUrl.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedName.isEmpty else {
            errorMessage = "Name is required"
            return
        }
        guard !trimmedUrl.isEmpty else {
            errorMessage = "Base URL is required"
            return
        }

        var headers: [String: String]?
        if !customHeaders.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            var dict: [String: String] = [:]
            for line in customHeaders.split(separator: "\n") {
                let parts = line.split(separator: "=", maxSplits: 1)
                if parts.count == 2 {
                    dict[String(parts[0]).trimmingCharacters(in: .whitespaces)] =
                        String(parts[1]).trimmingCharacters(in: .whitespaces)
                }
            }
            if !dict.isEmpty { headers = dict }
        }

        let provider = Provider(
            type: type,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            baseUrl: trimmedUrl,
            headers: headers,
            models: modelEntries
        )

        switch mode {
        case .add:
            configManager.setProvider(name: trimmedName, provider: provider)
        case .edit(let originalName):
            if trimmedName != originalName {
                configManager.renameProvider(oldName: originalName, newName: trimmedName)
            }
            configManager.setProvider(name: trimmedName, provider: provider)
        }

        onBack()
    }

    // MARK: - Init

    init(mode: ProviderFormMode, configManager: ConfigManager, onBack: @escaping () -> Void) {
        self.mode = mode
        self.configManager = configManager
        self.onBack = onBack

        if case .edit(let name) = mode {
            let provider = configManager.config.providers[name]
            _name = State(initialValue: name)
            _type = State(initialValue: provider?.type ?? .anthropicCompatible)
            _baseUrl = State(initialValue: provider?.baseUrl ?? "")
            _apiKey = State(initialValue: provider?.apiKey ?? "")
            _customHeaders = State(initialValue: provider?.headers?.map { "\($0.key)=\($0.value)" }.joined(separator: "\n") ?? "")
            _modelEntries = State(initialValue: provider?.models ?? [])
        }
    }
}

#Preview("Add Provider") {
    ProviderFormView(
        mode: .add,
        configManager: .preview,
        onBack: {}
    )
    .frame(width: 480, height: 620)
}

#Preview("Edit Provider") {
    ProviderFormView(
        mode: .edit("anthropic"),
        configManager: .preview,
        onBack: {}
    )
    .frame(width: 480, height: 620)
}
