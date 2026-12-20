import AppIntents
import SwiftUI

@main
struct StardiveApp: App {
    @StateObject private var session = SessionController.shared

    init() {
        #if DEBUG
        DebugServer.shared.start()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
        }
    }
}

/// Starts a session from the Action Button, Shortcuts or Siri. It opens the app because iOS
/// only lets an app begin recording and request a Live Activity while it is in front.
struct StartSessionIntent: AppIntent {
    static var title: LocalizedStringResource = "启动 Stardive"
    static var description = IntentDescription("开始聆听，让你用语音告诉 iPhone 要做什么。")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        await SessionController.shared.start()
        return .result()
    }
}

struct StardiveShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartSessionIntent(),
            phrases: ["启动 \(.applicationName)", "让 \(.applicationName) 开始干活"],
            shortTitle: "启动 Stardive",
            systemImageName: "waveform"
        )
    }
}
