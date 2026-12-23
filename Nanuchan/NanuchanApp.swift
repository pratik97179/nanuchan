import SwiftUI

@main
struct NanuchanApp: App {
    init() { Lettering.register() }

    var body: some Scene {
        WindowGroup {
            HomeView()
        }
    }
}
