import Foundation

/// Protects quoted text and discussion of punctuation from command expansion.
/// An explicit “literal question mark” escape inserts the words themselves.
struct DictationLiteralProtection {
    private(set) var text: String
    private var values: [(marker: String, value: String)] = []

    init(_ source: String) {
        text = source
        protect(pattern: #"\"[^\"\n]*\"|“[^”\n]*”|`[^`\n]*`"#)
        let phrases = ["at the rate symbol", "exclamation mark", "question mark", "semicolon symbol",
            "underscore symbol", "forward slash symbol", "period symbol", "colon symbol", "comma symbol",
            "at symbol", "at sign", "hash symbol", "hash sign", "full stop", "dot symbol", "new paragraph", "new line"]
            .map(NSRegularExpression.escapedPattern).joined(separator: "|")
        let literalTerms = phrases + "|um|uh|erm"
        protect(pattern: #"(?i)\bliteral\s+("# + literalTerms + #")\b"#, valueGroup: 1)
        protect(pattern: #"(?i)\b(?:word|words|phrase|term|text|string|say|said|write|type|print|a|an|the)\s+(?:"# + phrases + #")\b"#)
        // "Delete the word um" names the sound. "The um factory" and "he said um
        // we should" are ordinary hesitation, unless the sentence ends there.
        protect(pattern: #"(?i)\b(?:word|words|phrase|term|text|string|say|write|type|print)\s+(?:um|uh|erm)\b"#)
        protect(pattern: #"(?i)\b(?:said|a|an|the)\s+(?:um|uh|erm)\b(?=\s*[.!?]?\s*$)"#)
        protect(pattern: #"(?i)\b(?:"# + phrases + #")\b(?=\s+(?:is|isn't|means|refers|sounds|represents|should|can|was|works)\b)"#)
    }

    func restoring(in output: String) -> String {
        // Later protected spans may contain earlier markers.
        values.reversed().reduce(output) { $0.replacingOccurrences(of: $1.marker, with: $1.value) }
    }

    private mutating func protect(pattern: String, valueGroup: Int = 0) {
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return }
        let source = text as NSString
        let matches = expression.matches(in: text, range: NSRange(location: 0, length: source.length))
        let result = NSMutableString(string: text)
        for match in matches.reversed() {
            // Choose a private-use scalar absent from the user's text.
            var scalar = 0xF0000 + values.count
            while text.contains(String(UnicodeScalar(scalar)!))
                || values.contains(where: { $0.marker == String(UnicodeScalar(scalar)!) }) { scalar += 1 }
            let marker = String(UnicodeScalar(scalar)!)
            values.append((marker, source.substring(with: match.range(at: valueGroup))))
            result.replaceCharacters(in: match.range, with: marker)
        }
        text = result as String
    }
}
