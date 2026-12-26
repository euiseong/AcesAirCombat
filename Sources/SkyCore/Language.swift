import Foundation

/// The language of everything the player reads.
public enum Language: String, CaseIterable, Codable, Sendable {
    case korean, english

    /// Set before the first page is drawn, and again when the player chooses another one. Nothing that is kept for longer
    /// than a flight may hold on to the text of one language: it keeps a `Phrase`.
    public static var current = Language.korean

    /// The first of the player's languages that the game speaks. Somebody with neither reads English.
    public static var ofSystem: Language { first(of: Locale.preferredLanguages) }

    public static func first(of tags: [String]) -> Language {
        for tag in tags {
            switch tag.prefix(while: { $0.isLetter }).lowercased() {
            case "ko": return .korean
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    /// As its own speakers call it.
    public var name: String { self == .korean ? "한국어" : "English" }
}

/// Text in both languages, side by side so that neither is forgotten. As a wrapper, `@Phrase var title: String` is the
/// one in the language of the moment.
@propertyWrapper
public struct Phrase: Sendable {
    public let korean: String
    public let english: String

    public init(_ korean: String, _ english: String) {
        self.korean = korean
        self.english = english
    }

    public var wrappedValue: String { Language.current == .korean ? korean : english }
}

/// The same for text that is used at once.
public func tr(_ korean: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    Language.current == .korean ? korean() : english()
}
