import AppIntents
import Foundation

struct OpenPackedIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Packed"
    static var description = IntentDescription("Open Packed.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result(dialog: "Opening Packed")
    }
}

struct OpenPackedListeningIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Packed Listening"
    static var description = IntentDescription("Open Packed to the voice tab and start listening.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "packed.shortcut.startMic")
        return .result(dialog: "Opening Packed listening")
    }
}

struct PackedShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenPackedIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Launch \(.applicationName)"
            ],
            shortTitle: "Open Packed",
            systemImageName: "shippingbox.fill"
        )

        AppShortcut(
            intent: OpenPackedListeningIntent(),
            phrases: [
                "Start \(.applicationName) listening",
                "Open \(.applicationName) listening",
                "Start \(.applicationName) voice input",
                "Open \(.applicationName) voice input"
            ],
            shortTitle: "Start Listening",
            systemImageName: "mic.fill"
        )
    }
}
