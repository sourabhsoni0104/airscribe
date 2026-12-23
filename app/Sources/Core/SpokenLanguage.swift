import Foundation

/// A language the user can dictate in, as offered by the language pickers.
///
/// The locale used to be a free-text field, so a typo such as "en_IN " or
/// "hindi" silently failed when recording began.
struct SpokenLanguage: Identifiable, Hashable, Sendable {
    let id: String
    let name: String

    static let automatic = SpokenLanguage(id: "auto", name: "Detect automatically")

    /// Regions are listed only where they change recognition noticeably.
    private static let identifiers = [
        "en-US", "en-GB", "en-IN", "en-AU", "en-CA", "hi-IN",
        "ar-SA", "zh-CN", "zh-TW", "yue-CN", "cs-CZ", "da-DK", "nl-NL", "fil-PH",
        "fi-FI", "fr-FR", "fr-CA", "de-DE", "el-GR", "hu-HU", "id-ID", "it-IT",
        "ja-JP", "ko-KR", "ms-MY", "fa-IR", "pl-PL", "pt-BR", "pt-PT", "ro-RO",
        "ru-RU", "es-ES", "es-MX", "sv-SE", "th-TH", "tr-TR", "vi-VN"
    ]

    static let all: [SpokenLanguage] = {
        let listed = identifiers.map { SpokenLanguage(id: $0, name: displayName(for: $0)) }
        return Array(listed.prefix(6)) + listed.dropFirst(6).sorted { $0.name < $1.name }
    }()

    /// Every choice to show, including a saved locale that is not in the list,
    /// so opening Settings never discards what the user typed in an older version.
    static func choices(including saved: String) -> [SpokenLanguage] {
        let standard = [automatic] + all
        guard !saved.isEmpty, !standard.contains(where: { $0.id == saved }) else { return standard }
        return standard + [SpokenLanguage(id: saved, name: displayName(for: saved))]
    }

    static func displayName(for identifier: String) -> String {
        if identifier.lowercased() == automatic.id { return automatic.name }
        return Locale(identifier: "en").localizedString(forIdentifier: identifier) ?? identifier
    }
}
