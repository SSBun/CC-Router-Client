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
    @State private var modelsText = ""
    @State private var errorMessage: String?

    // Fetch models state
    @State private var fetchedModels: [String] = []
    @State private var selectedModels: Set<String> = []
    @State private var isFetchingModels = false
    @State private var showModelPicker = false
    @State private var toast: Toast?

    private struct Toast {
        let message: String
        let type: ToastType
        enum ToastType { case success, error }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var title: String {
        isEditing ? "Edit Provider" : "Add Provider"
    }

    var body: some View {
        VStack(spacing: 0) {
            formContent
            footer
        }
        .overlay(alignment: .top) {
            if let toast {
                HStack(spacing: 6) {
                    Image(systemName: toast.type == .success ? "checkmark.circle" : "exclamationmark.triangle")
                        .font(.system(size: 12))
                    Text(toast.message)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(toast.type == .success ? Color.appSuccess : Color.appError)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.appSurface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(toast.type == .success ? Color.appSuccess.opacity(0.3) : Color.appError.opacity(0.3))
                }
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast != nil)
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
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("MODELS")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.appSecondaryText)
                Spacer()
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

            TextEditor(text: $modelsText)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color.appText)
                .frame(minHeight: 64)
                .overlay {
                    if modelsText.isEmpty {
                        Text("claude-sonnet-4-20250514\ngpt-4o\n...")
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
            Text("One model ID per line")
                .font(.system(size: 10))
                .foregroundStyle(Color.appSecondaryText)
        }
    }

    // MARK: - Model Picker Popover

    private var modelPickerPopover: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Available Models")
                .font(.system(size: 12, weight: .semibold))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(fetchedModels, id: \.self) { model in
                        Toggle(isOn: Binding(
                            get: { selectedModels.contains(model) },
                            set: { onSelect in
                                if onSelect {
                                    selectedModels.insert(model)
                                } else {
                                    selectedModels.remove(model)
                                }
                            }
                        )) {
                            Text(model)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Color.appText)
                                .lineLimit(1)
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
            .frame(maxHeight: 250)

            HStack {
                Button("Select All") {
                    selectedModels = Set(fetchedModels)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Deselect All") {
                    selectedModels.removeAll()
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
        .frame(width: 300)
    }

    private func field(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label.uppercased())
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.appSecondaryText)
            content()
        }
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
            showToast("Base URL is required to fetch models", type: .error)
            return
        }

        isFetchingModels = true
        errorMessage = nil

        let urlStr = "\(trimmedUrl)/v1/models"

        guard let url = URL(string: urlStr) else {
            showToast("Invalid URL: \(urlStr)", type: .error)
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
                    showToast("Fetch failed: \(error.localizedDescription)", type: .error)
                    return
                }

                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let modelsArray = json["data"] as? [[String: Any]] else {
                    showToast("Invalid response from provider", type: .error)
                    return
                }

                fetchedModels = modelsArray.compactMap { $0["id"] as? String }.sorted()
                if fetchedModels.isEmpty {
                    showToast("No models found", type: .error)
                } else {
                    showToast("Found \(fetchedModels.count) models", type: .success)
                    selectedModels = Set(modelsText.split(separator: "\n").map {
                        $0.trimmingCharacters(in: .whitespaces)
                    }.filter { !$0.isEmpty })
                    showModelPicker = true
                }
            }
        }.resume()
    }

    private func applySelectedModels() {
        let existing = modelsText.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let combined = existing.filter { !selectedModels.contains($0) } + selectedModels.sorted()
        modelsText = combined.joined(separator: "\n")
    }

    private func showToast(_ message: String, type: Toast.ToastType) {
        toast = Toast(message: message, type: type)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            toast = nil
        }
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

        let models = modelsText.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        let provider = Provider(
            type: type,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            baseUrl: trimmedUrl,
            headers: headers,
            models: models
        )

        switch mode {
        case .add:
            configManager.addProvider(name: trimmedName, provider: provider)
        case .edit(let originalName):
            if trimmedName != originalName {
                configManager.renameProvider(oldName: originalName, newName: trimmedName)
            }
            configManager.updateProvider(name: trimmedName, provider: provider)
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
            _modelsText = State(initialValue: provider?.models.joined(separator: "\n") ?? "")
        }
    }
}

#Preview("Add Provider") {
    ProviderFormView(
        mode: .add,
        configManager: .preview,
        onBack: {}
    )
    .frame(width: 480, height: 580)
}

#Preview("Edit Provider") {
    ProviderFormView(
        mode: .edit("anthropic"),
        configManager: .preview,
        onBack: {}
    )
    .frame(width: 480, height: 580)
}
