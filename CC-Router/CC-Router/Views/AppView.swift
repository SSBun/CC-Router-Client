import SwiftUI

struct AppView: View {
    let configManager: ConfigManager
    let serverManager: ServerManager

    var body: some View {
        ProviderListView(
            configManager: configManager,
            serverManager: serverManager
        )
        .frame(minWidth: 480, idealWidth: 480, maxWidth: 480)
        .frame(minHeight: 500, idealHeight: 600)
    }
}
