import SwiftUI

struct SettingsView: View {
    let configManager: ConfigManager
    let serverManager: ServerManager

    var body: some View {
        TabView {
            GeneralSettingsTab(
                configManager: configManager,
                serverManager: serverManager
            )
            .tabItem {
                Label("General", systemImage: "gearshape")
            }

            RoutesSettingsTab(configManager: configManager)
                .tabItem {
                    Label("Routes", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                }

            IntegrationSettingsTab(configManager: configManager)
                .tabItem {
                    Label("Integration", systemImage: "terminal")
                }
        }
        .frame(width: 450, height: 380)
    }
}

// MARK: - General Tab

struct GeneralSettingsTab: View {
    let configManager: ConfigManager
    let serverManager: ServerManager

    @State private var port: String = ""
    @State private var autoStart = false
    @State private var shellPath: String = ""
    @State private var toast: ToastItem?

    private struct ToastItem {
        let message: String
        let isError: Bool
    }

    var body: some View {
        Form {
            Section("Server") {
                HStack {
                    Text("Port")
                    Spacer()
                    TextField("", text: $port)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                        .font(.system(size: 13, design: .monospaced))
                        .multilineTextAlignment(.trailing)
                        .onChange(of: port) { _, newValue in
                            if let p = Int(newValue), p > 0 {
                                configManager.updateServer(
                                    host: configManager.config.server.host, port: p
                                )
                            }
                        }
                }

                HStack(spacing: 8) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.appSecondaryText)
                    Text("http://\(configManager.config.server.host):\(String(configManager.config.server.port))")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Color.appAccent)
                    Spacer()
                    Button {
                        let url = "http://\(configManager.config.server.host):\(String(configManager.config.server.port))"
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(url, forType: .string)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.appSecondaryText)
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(serverManager.isRunning ? Color.appSuccess : Color.appSecondaryText.opacity(0.4))
                            .frame(width: 7, height: 7)
                        Text(serverManager.isRunning ? "Running" : "Stopped")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(serverManager.isRunning ? Color.appSuccess : Color.appSecondaryText)
                    }
                    Spacer()
                    if serverManager.isRunning {
                        Button("Restart") {
                            serverManager.restart(config: configManager.config) {
                                showToast("Server restarted", isError: false)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button("Stop") {
                            serverManager.stop()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Button("Start") {
                            serverManager.start(config: configManager.config)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            Section("Shell") {
                HStack {
                    Text("Shell Path")
                    Spacer()
                    TextField("", text: $shellPath)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, design: .monospaced))
                        .multilineTextAlignment(.trailing)
                        .frame(width: 180)
                        .onChange(of: shellPath) { _, newValue in
                            let trimmed = newValue.trimmingCharacters(in: .whitespaces)
                            if !trimmed.isEmpty {
                                AppPreferences.shared.shellPath = trimmed
                            }
                        }
                }
                Text("Used to run CLI commands. Login shell loads your shell profile.")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.appSecondaryText)
            }

            Section("Behavior") {
                Toggle("Auto-start on launch", isOn: $autoStart)
            }

            if !serverManager.isInstalled {
                Section("CLI Installation") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("CC-Router CLI is not installed")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color.appError)
                            Spacer()
                            Button {
                                serverManager.installCLI()
                            } label: {
                                if serverManager.isInstalling {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Text("Install")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(serverManager.isInstalling)
                        }

                        if serverManager.isInstalling {
                            Text("Installing @ssbun/cc-router globally via npm...")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.appSecondaryText)
                        }

                        if !serverManager.installOutput.isEmpty {
                            ScrollView {
                                Text(serverManager.installOutput)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Color.appSecondaryText)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 60)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding()
        .overlay(alignment: .top) {
            if let toast {
                toastView(toast)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: toast != nil)
    }

    init(configManager: ConfigManager, serverManager: ServerManager) {
        self.configManager = configManager
        self.serverManager = serverManager
        _port = State(initialValue: "\(configManager.config.server.port)")
        _shellPath = State(initialValue: AppPreferences.shared.shellPath)
    }

    private func showToast(_ message: String, isError: Bool) {
        toast = ToastItem(message: message, isError: isError)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            toast = nil
        }
    }

    private func toastView(_ toast: ToastItem) -> some View {
        HStack(spacing: 6) {
            Image(systemName: toast.isError ? "exclamationmark.triangle" : "checkmark.circle")
                .font(.system(size: 12))
            Text(toast.message)
                .font(.system(size: 12))
        }
        .foregroundStyle(toast.isError ? Color.appError : Color.appSuccess)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.appSurface)
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(toast.isError ? Color.appError.opacity(0.4) : Color.appSuccess.opacity(0.4))
                }
        )
        .padding(.top, 4)
    }
}

// MARK: - Routes Tab

private enum ModelTier: String, CaseIterable {
    case opus
    case sonnet
    case haiku

    var displayName: String { rawValue.capitalized }
    var matchPattern: String { "*\(rawValue)*" }
    var description: String {
        switch self {
        case .opus: "Most capable"
        case .sonnet: "Balanced"
        case .haiku: "Fastest"
        }
    }
}

struct RoutesSettingsTab: View {
    let configManager: ConfigManager

    var body: some View {
        Form {
            Section("Model Mapping") {
                Text("Map each Claude Code model tier to a provider model.")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.appSecondaryText)
                    .listRowSeparator(.hidden)

                ForEach(ModelTier.allCases, id: \.self) { tier in
                    tierRow(tier: tier)
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    private func tierRow(tier: ModelTier) -> some View {
        let route = configManager.config.routes.first(where: { $0.match == tier.matchPattern })
        let selectedProvider = route?.provider ?? configManager.config.providers.keys.first ?? ""
        let availableModels = configManager.config.providers[selectedProvider]?.models ?? []

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tier.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.appText)
                Text(tier.description)
                    .font(.system(size: 11))
                    .foregroundStyle(Color.appSecondaryText)
            }
            .frame(width: 60, alignment: .leading)

            Image(systemName: "arrow.right")
                .font(.system(size: 10))
                .foregroundStyle(Color.appSecondaryText)

            Picker("", selection: Binding(
                get: { selectedProvider },
                set: { newProvider in
                    let models = configManager.config.providers[newProvider]?.models ?? []
                    let model = models.first
                    updateOrCreateTierRoute(tier: tier, provider: newProvider, model: model)
                }
            )) {
                ForEach(Array(configManager.config.providers.keys.sorted()), id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .labelsHidden()

            if availableModels.isEmpty {
                Text("No models configured")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.appSecondaryText.opacity(0.6))
                    .frame(maxWidth: .infinity)
            } else {
                Picker("", selection: Binding(
                    get: { route?.model ?? availableModels.first ?? "" },
                    set: { newModel in
                        updateOrCreateTierRoute(tier: tier, provider: selectedProvider, model: newModel)
                    }
                )) {
                    ForEach(availableModels, id: \.self) { model in
                        Text(model).tag(model)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func updateOrCreateTierRoute(tier: ModelTier, provider: String, model: String?) {
        let existing = configManager.config.routes.firstIndex(where: { $0.match == tier.matchPattern })
        let cleanedModel = model?.trimmingCharacters(in: .whitespaces)
        let route = Route(match: tier.matchPattern, provider: provider, model: cleanedModel?.isEmpty == true ? nil : cleanedModel)

        if let idx = existing {
            configManager.config.routes[idx] = route
        } else {
            configManager.config.routes.append(route)
        }
        configManager.saveDebounced()
    }
}

// MARK: - Integration Tab

struct IntegrationSettingsTab: View {
    let configManager: ConfigManager

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Shell Configuration")
                    .font(.system(size: 13, weight: .medium))
                Text("Add these exports to your shell profile (~/.zshrc or ~/.bashrc)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.appSecondaryText)
            }

            HStack(alignment: .top, spacing: 8) {
                Text(configManager.envExports)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.appText)
                    .textSelection(.enabled)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(configManager.envExports, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.appSecondaryText)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color.appSurface.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.appSeparator)
            }

            Spacer()
        }
        .padding()
    }
}

#Preview("Settings") {
    SettingsView(configManager: .preview, serverManager: .previewRunning)
}
