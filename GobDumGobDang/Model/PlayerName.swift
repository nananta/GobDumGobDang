import Foundation

/// The name other players see. A phone introduces itself as "Nitin's iPhone", or, when the
/// system hides that, as "iPhone". The table should say who is sitting there.
nonisolated enum PlayerName {
    static func forNearby(saved: String, deviceName: String) -> String {
        if let chosen = chosen(saved) { return chosen }
        return clip(person(in: deviceName))
    }

    static func forOnline(saved: String, gameCenterName: String) -> String {
        if let chosen = chosen(saved) { return chosen }
        let display = gameCenterName.trimmingCharacters(in: .whitespacesAndNewlines)
        return display.isEmpty ? "Player" : clip(display)
    }

    /// Keeps a name short enough to type, before it is clipped to what a nearby session can carry.
    static func typed(_ text: String) -> String {
        text.count > 40 ? String(text.prefix(40)) : text
    }

    /// "Nitin's iPhone" names the phone. The person is Nitin. A name the player chose themselves stays whole.
    static func person(in deviceName: String) -> String {
        let raw = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return "Player" }
        if let name = possessiveOwner(raw) { return name }
        if let name = separatedOwner(raw) { return name }
        if let name = particleOwner(raw) { return name }
        if let name = parentheticalOwner(raw) { return name }
        return raw
    }

    static func looksLikeDevice(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return false }
        return deviceHeads.contains { head in
            lower == head || lower.hasPrefix(head + " ") || lower.hasPrefix(head + "(")
        }
    }

    private static func chosen(_ saved: String) -> String? {
        let trimmed = saved.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return clip(trimmed)
    }

    /// A nearby display name has to fit in 63 UTF-8 bytes or the session refuses it.
    private static func clip(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "Player" }
        var result = cleaned
        while result.utf8.count > 63 {
            result.removeLast()
        }
        let trimmed = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Player" : trimmed
    }

    /// "Nitin's iPhone", including a curly apostrophe. The last "'s" wins, so "O'Brien's iPad" stays O'Brien.
    private static func possessiveOwner(_ raw: String) -> String? {
        let marks: Set<Character> = ["'", "’", "‘", "ʼ"]
        var search = raw.startIndex
        var person: String?
        while search < raw.endIndex {
            guard let mark = raw[search...].firstIndex(where: { marks.contains($0) }) else { break }
            let afterMark = raw.index(after: mark)
            guard afterMark < raw.endIndex else { break }
            let ess = raw[afterMark]
            let afterEss = raw.index(after: afterMark)
            if (ess == "s" || ess == "S"), afterEss < raw.endIndex, raw[afterEss].isWhitespace {
                let owner = String(raw[..<mark]).trimmingCharacters(in: .whitespaces)
                let device = String(raw[afterEss...]).trimmingCharacters(in: .whitespaces)
                if !owner.isEmpty, looksLikeDevice(device) {
                    person = owner
                }
            }
            search = afterMark
        }
        return person
    }

    /// "iPhone de Nitin", "iPhone ของ นิติน", and "Nitin sin iPhone".
    private static func separatedOwner(_ raw: String) -> String? {
        let deviceFirst = [" de ", " von ", " van ", " di ", " của ", " ของ ", " milik "]
        for separator in deviceFirst {
            guard let range = raw.range(of: separator, options: .caseInsensitive) else { continue }
            let device = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let person = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if looksLikeDevice(device), !person.isEmpty { return person }
        }
        if let range = raw.range(of: " sin ", options: .caseInsensitive) {
            let person = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let device = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if looksLikeDevice(device), !person.isEmpty { return person }
        }
        return nil
    }

    /// "Nitin的iPhone", "NitinのiPad", "Nitin의 iPhone".
    private static func particleOwner(_ raw: String) -> String? {
        for particle in ["的", "の", "의"] {
            guard let range = raw.range(of: particle, options: .backwards) else { continue }
            let person = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let device = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !person.isEmpty, looksLikeDevice(device) { return person }
        }
        return nil
    }

    /// "iPhone (Маша)". A trailing "(2)" is a second phone, not a person.
    private static func parentheticalOwner(_ raw: String) -> String? {
        guard raw.hasSuffix(")"), let open = raw.lastIndex(of: "(") else { return nil }
        let device = String(raw[..<open]).trimmingCharacters(in: .whitespaces)
        let inside = raw.index(after: open)..<raw.index(before: raw.endIndex)
        let person = String(raw[inside]).trimmingCharacters(in: .whitespaces)
        guard looksLikeDevice(device), person.contains(where: { $0.isLetter }) else { return nil }
        return person
    }

    private static let deviceHeads = [
        "iphone", "ipad", "ipod", "apple watch", "macbook", "imac",
        "mac mini", "mac pro", "mac studio", "mac",
    ]
}
