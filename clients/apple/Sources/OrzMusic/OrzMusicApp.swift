import SwiftUI

@main
struct OrzMusicApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                #if os(macOS)
                .frame(minWidth: 960, minHeight: 620)
                #endif
        }
    }
}
