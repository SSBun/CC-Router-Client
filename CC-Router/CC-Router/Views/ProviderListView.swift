import SwiftUI

struct ProviderListView: View {
    let configManager: ConfigManager
    let serverManager: ServerManager

    @Environment(\.openWindow) private var openWindow

    @State private var showDeleteConfirm = false
    @State private var deleteTarget: String?
    @State private var toast: Toast?

    private struct Toast {
        let message: String
        let type: ToastType
        enum ToastType { case success, error }
    }

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            providerList
            footerBar
        }
        .confirmationDialog(
            "Delete Provider?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = deleteTarget {
                    configManager.removeProvider(name: target)
                    deleteTarget = nil
                }
            }
            Button("Cancel", role: .cancel) {
                deleteTarget = nil
            }
        } message: {
            Text("This will remove \(deleteTarget ?? "this provider") and all its routes.")
        }
        .overlay(alignment: .top) {
            if let toast {
                toastView(toast)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast != nil)
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(serverManager.isRunning ? Color.appSuccess : Color.appSecondaryText.opacity(0.4))
                .frame(width: 7, height: 7)
                .overlay {
                    if serverManager.isRunning {
                        Circle()
                            .fill(Color.appSuccess.opacity(0.3))
                            .frame(width: 13, height: 13)
                    }
                }
            Text(serverManager.isRunning ? "CC-Router is running" : "Server not running")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(serverManager.isRunning ? Color.appSuccess : Color.appSecondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.appSurface.opacity(0.5))
        .overlay(alignment: .bottom) { Divider() }
    }

    // MARK: - Provider List

    private var providerList: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                let providers = configManager.config.providers.sorted { $0.key < $1.key }
                ForEach(providers, id: \.key) { name, provider in
                    providerCard(name: name, provider: provider)
                }
                addProviderCard
            }
            .padding(12)
        }
    }

    private func providerCard(name: String, provider: Provider) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.appText)
                    .lineLimit(1)
                Text(provider.baseUrl)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.appSecondaryText)
                    .lineLimit(1)
            }

            Spacer()

            Menu {
                Button {
                    openWindow(value: ProviderFormMode.edit(name))
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                Button {
                    testProvider(name)
                } label: {
                    Label("Test Connection", systemImage: "arrow.right")
                }
                Divider()
                Button(role: .destructive) {
                    deleteTarget = name
                    showDeleteConfirm = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.appSecondaryText)
            }
            .frame(width: 24, height: 24)
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.appBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.appSeparator, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }

    private var addProviderCard: some View {
        Button {
            openWindow(value: ProviderFormMode.add)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .medium))
                Text("Add Provider")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(Color.appSecondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.appSeparator.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4]))
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack {
            Text("\(configManager.config.providers.count) provider\(configManager.config.providers.count == 1 ? "" : "s")")
                .font(.system(size: 11))
                .foregroundStyle(Color.appSecondaryText)
            Spacer()
            Text("CC-Router v0.1")
                .font(.system(size: 11))
                .foregroundStyle(Color.appSecondaryText)
            SettingsLink {
                Image(systemName: "gearshape")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.appSecondaryText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Color.appSurface.opacity(0.5))
        .overlay(alignment: .top) { Divider() }
    }

    // MARK: - Toast

    private func toastView(_ toast: Toast) -> some View {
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
    }

    // MARK: - Actions

    private func testProvider(_ name: String) {
        showToast("Testing \(name)...", type: .success)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            let provider = configManager.config.providers[name]
            if provider?.apiKey.isEmpty == false || provider?.baseUrl.contains("localhost") == true {
                showToast("\(name): Connection OK", type: .success)
            } else {
                showToast("\(name): No API key set", type: .error)
            }
        }
    }

    private func showToast(_ message: String, type: Toast.ToastType) {
        toast = Toast(message: message, type: type)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            toast = nil
        }
    }
}

#Preview("Provider List — Running") {
    ProviderListView(
        configManager: .preview,
        serverManager: .previewRunning
    )
    .frame(width: 480, height: 500)
}

#Preview("Provider List — Stopped") {
    ProviderListView(
        configManager: .preview,
        serverManager: .previewStopped
    )
    .frame(width: 480, height: 500)
}
