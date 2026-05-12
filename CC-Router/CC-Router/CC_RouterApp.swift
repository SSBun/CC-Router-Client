import SwiftUI

@main
struct CC_RouterApp: App {
    @State private var configManager = ConfigManager()
    @State private var serverManager = ServerManager()

    var body: some Scene {
        WindowGroup {
            AppView(configManager: configManager, serverManager: serverManager)
                .onAppear {
                    serverManager.setConfigManager(configManager)
                }
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        WindowGroup(for: ProviderFormMode.self) { $mode in
            Group {
                if let mode {
                    ProviderFormView(
                        mode: mode,
                        configManager: configManager,
                        onBack: { closeCurrentWindow() }
                    )
                }
            }
            .frame(width: 480, height: 520)
            .background(WindowModalHelper())
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)
        .restorationBehavior(.disabled)

        Settings {
            SettingsView(configManager: configManager, serverManager: serverManager)
        }
    }

    private func closeCurrentWindow() {
        DispatchQueue.main.async {
            NSApp.keyWindow?.close()
        }
    }
}

private struct WindowModalHelper: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let formWindow = view.window else { return }
            guard let mainWindow = NSApp.windows.first(where: {
                $0 != formWindow && $0.isVisible && $0.canBecomeMain
            }) else { return }
            mainWindow.addChildWindow(formWindow, ordered: .above)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
