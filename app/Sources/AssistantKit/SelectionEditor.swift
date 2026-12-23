import Foundation

/// Edits to selected text that need no language model, so they are instant,
/// exact, and available on Macs without Apple Intelligence.
enum SelectionEditor {
    static func apply(_ command: String, to selection: String) -> String? {
        let words = command.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !fillers.contains($0) }
        let lines = selection.components(separatedBy: .newlines)
        switch words.joined(separator: " ") {
        case "uppercase", "upper case", "all caps", "caps", "capital letters", "capitals":
            return selection.localizedUppercase
        case "lowercase", "lower case", "small letters":
            return selection.localizedLowercase
        case "title case", "titlecase", "capitalize", "capitalise":
            return selection.localizedCapitalized
        case "bullets", "bullet list", "bulleted list", "bullet points", "list":
            return list(lines, selection) { _, item in "- \(item)" }
        case "numbered list", "number list", "numbers":
            return list(lines, selection) { index, item in "\(index + 1). \(item)" }
        case "one line", "single line", "one paragraph", "single paragraph", "remove line breaks":
            return lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
        case "sort", "sort lines", "alphabetical order", "sort alphabetically":
            return lines.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.joined(separator: "\n")
        case "quotes", "quote", "quotation marks":
            return "“\(selection)”"
        default:
            return nil
        }
    }

    private static let fillers: Set<String> = [
        "make", "turn", "convert", "change", "put", "set", "write", "format", "please", "this", "that", "it",
        "these", "those", "the", "text", "selection", "into", "in", "to", "as", "a", "an", "of", "with"
    ]

    private static func list(_ lines: [String], _ selection: String, _ format: (Int, String) -> String) -> String {
        var items = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if items.count == 1 {
            // A single paragraph becomes one item per sentence.
            items = []
            selection.enumerateSubstrings(in: selection.startIndex..., options: .bySentences) { sentence, _, _, _ in
                if let sentence = sentence?.trimmingCharacters(in: .whitespacesAndNewlines), !sentence.isEmpty { items.append(sentence) }
            }
        }
        return items
            .map { $0.replacingOccurrences(of: #"^(?:[-•*]|\d+[.)])\s+"#, with: "", options: .regularExpression) }
            .enumerated().map { format($0.offset, $0.element) }.joined(separator: "\n")
    }
}
