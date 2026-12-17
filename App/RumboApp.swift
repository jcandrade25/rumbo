import SwiftUI

@main
struct RumboApp: App {
    init() {
        Diagnostics.start()
        Theme.registerLetters()
        Demo.shared.start()
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}
