import SwiftUI
import TipKit

@main
struct VoiceItApp: App {
    init() {
        try? Tips.configure()
    }

    var body: some Scene {
        WindowGroup {
            SoundboardView()
        }
    }
}
