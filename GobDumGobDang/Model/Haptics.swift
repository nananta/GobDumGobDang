import UIKit

/// Touch feedback for card play. Does nothing when the player has turned haptics off.
enum Haptics {
    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true
    }

    /// Picking up or selecting a card.
    static func select() {
        guard isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// A card landing on the table.
    static func place() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// A capture being collected.
    static func capture() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    /// A ×2 or ×3 mark firing on a capture.
    static func multiplier() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 1)
    }

    static func finish(won: Bool) {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(won ? .success : .warning)
    }
}
