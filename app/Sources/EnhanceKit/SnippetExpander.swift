import Foundation

/// A phrase the user says that is replaced by text they saved.
struct Snippet: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var trigger: String
    var text: String
}

struct SnippetExpander: Sendable {
    let snippets: [Snippet]

    /// Longest first, so "my work address" wins over "my work".
    init(_ snippets: [Snippet]) {
        self.snippets = snippets
            .filter { !Self.words($0.trigger).isEmpty && !$0.text.isEmpty }
            .sorted { $0.trigger.count > $1.trigger.count }
    }

    /// The expansion when the whole dictation is one trigger phrase.
    ///
    /// Handled separately so it is inserted exactly as saved, without a full
    /// stop, an email greeting, or a rewrite by a language model.
    func exactMatch(_ transcript: String, now: Date = Date()) -> String? {
        let spoken = Self.words(transcript)
        guard !spoken.isEmpty else { return nil }
        return snippets.first { Self.words($0.trigger) == spoken }.map { Self.fill($0.text, now: now) }
    }

    /// Replaces trigger phrases inside a longer sentence.
    func expand(_ text: String, now: Date = Date()) -> String {
        guard !snippets.isEmpty else { return text }
        // One pass over all triggers, so a trigger that appears inside another
        // snippet's text is not expanded again.
        let alternatives = snippets.map { snippet in
            "(" + Self.words(snippet.trigger)
                .map(NSRegularExpression.escapedPattern(for:))
                .joined(separator: #"[\s,.\-]+"#) + ")"
        }
        guard let expression = try? NSRegularExpression(
            pattern: #"(?<![\p{L}\p{M}\p{N}])(?:"# + alternatives.joined(separator: "|") + #")(?![\p{L}\p{M}\p{N}])"#,
            options: .caseInsensitive
        ) else { return text }
        let source = text as NSString
        var output = ""
        var position = 0
        for match in expression.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            guard let index = snippets.indices.first(where: { match.range(at: $0 + 1).location != NSNotFound }) else { continue }
            output += source.substring(with: NSRange(location: position, length: match.range.location - position))
            output += Self.fill(snippets[index].text, now: now)
            position = NSMaxRange(match.range)
        }
        return output + source.substring(from: position)
    }

    private static func fill(_ text: String, now: Date) -> String {
        text
            .replacingOccurrences(of: "{date}", with: now.formatted(date: .long, time: .omitted))
            .replacingOccurrences(of: "{time}", with: now.formatted(date: .omitted, time: .shortened))
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.!?;:-")))
            .filter { !$0.isEmpty }
    }
}
