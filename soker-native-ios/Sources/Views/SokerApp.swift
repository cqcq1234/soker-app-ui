import SwiftUI

@main
struct SokerApp: App {
    @State private var store = SokerStore.live()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.data.signedIn { SokerRoot(store: store) }
                else { SignedOutView(store: store) }
            }
            .preferredColorScheme(.light)
            .tint(DesignTokens.Palette.ink)
            .environment(\.locale, Locale(identifier: "zh-Hans"))
        }
    }
}
