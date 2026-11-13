import Foundation

/// Validates generative polish before it replaces what the speaker actually said.
///
/// A language model can return text that is shorter than the input for two very
/// different reasons: it removed filler words, or its output was cut off by a
/// token limit. The second case silently deletes the end of a dictation, so
/// candidates that lose too much content, or that drop numbers, are rejected
/// and the unpolished text is kept instead.
enum PolishGuard {
    /// Polish may compress, but losing nearly half the words means the tail is
    /// missing rather than tightened.
    static let minimumRetainedWordRatio = 0.55

    static func isPlausible(_ candidate: String, polishOf original: String, mode: WritingMode = .general) -> Bool {
        let cleanedCandidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedOriginal = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedCandidate.isEmpty else { return false }
        guard !cleanedOriginal.isEmpty else { return true }
        if mode == .code {
            // Literal string values are data. A cleaner must not remove fillers,
            // expand symbols, change case, or paraphrase inside them.
            let quoted = #/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|`[^`]*`/#
            guard cleanedOriginal.matches(of: quoted).map({ String($0.output) })
                    == cleanedCandidate.matches(of: quoted).map({ String($0.output) }),
                  !cleanedCandidate.hasPrefix("```") else { return false }
            // A fluent rewrite that flips == to != or swaps numeric operands
            // changes the program. Compare syntax in order, outside strings and
            // comments. Whitespace changes must not alter the token count.
            guard codeInvariants(in: cleanedOriginal) == codeInvariants(in: cleanedCandidate) else { return false }
        }

        let originalWords = mode == .code ? lexicalTokens(in: cleanedOriginal) : words(in: cleanedOriginal)
        let candidateWords = mode == .code ? lexicalTokens(in: cleanedCandidate) : words(in: cleanedCandidate)
        guard !originalWords.isEmpty else { return true }

        let floorCount = max(1, Int((Double(originalWords.count) * minimumRetainedWordRatio).rounded(.down)))
        guard candidateWords.count >= floorCount else { return false }

        // Runaway output means the model answered or padded the dictation.
        guard cleanedCandidate.count <= max(cleanedOriginal.count * 3, cleanedOriginal.count + 200) else {
            return false
        }

        // A substring check accepted 5 -> 15 and 1.5 -> 5.1. Compare complete
        // numeric tokens, including repeated values, before accepting a rewrite.
        guard numbers(in: cleanedOriginal) == numbers(in: cleanedCandidate) else { return false }

        // Preserve distinctive technical identifiers even if the rest of the
        // sentence is rephrased. This is deliberately not a proper-name guesser.
        let candidateTokens = Set(lexicalTokens(in: cleanedCandidate).map { $0.lowercased() })
        for token in lexicalTokens(in: cleanedOriginal) {
            let uppercaseCount = token.filter(\.isUppercase).count
            let isIdentifier = uppercaseCount >= 2 || token.contains("_") || token.contains("@")
            if isIdentifier, !candidateTokens.contains(token.lowercased()) { return false }
        }
        return true
    }

    /// Validates a generated translation of a transcript.
    ///
    /// Translation legitimately rewrites almost every word, so length alone says
    /// nothing. What must survive is the material the speaker did not translate:
    /// Latin-script names and terms they said verbatim, and every number.
    static func isPlausibleTranslation(_ candidate: String, of original: String) -> Bool {
        let cleanedCandidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedOriginal = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedCandidate.isEmpty else { return false }
        guard !cleanedOriginal.isEmpty else { return true }
        guard cleanedCandidate.count >= max(1, cleanedOriginal.count / 3),
              cleanedCandidate.count <= max(cleanedOriginal.count * 3, cleanedOriginal.count + 40) else {
            return false
        }

        let originalLatinTerms = cleanedOriginal.matches(
            of: /[A-Za-z][A-Za-z0-9'’._-]*/
        ).map { String($0.output).lowercased() }
        let foldedCandidate = cleanedCandidate.lowercased()
        guard originalLatinTerms.allSatisfy({ foldedCandidate.contains($0) }) else {
            return false
        }

        return numbers(in: cleanedOriginal) == numbers(in: cleanedCandidate)
    }

    private static func numbers(in value: String) -> [String] {
        value.matches(of: #/[+\-−]?\p{Nd}+(?:[.,:/\-]\p{Nd}+)*(?:\s?%)?/#)
            .map { String($0.output).replacingOccurrences(of: " ", with: "") }
            .sorted()
    }

    private static func codeInvariants(in value: String) -> [String] {
        // Ordered alternatives keep operator characters inside literals/comments
        // from being mistaken for executable syntax. Preserve keywords as well:
        // changing true to false or dropping return is not formatting.
        let pattern = #/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|`(?:[^`\\]|\\.)*`|\/\/[^\n]*|\/\*[\s\S]*?\*\/|\b(?:true|false|null|nil|None|True|False|undefined|return|throw|break|continue|const|let|var|if|else|for|while|async|await)\b|\b\d+(?:\.\d+)?\b|[=+\-*\/%!<>&|^~?:]+|[()\[\]{},;.]|[\p{L}_$][\p{L}\p{N}_$]*/#
        return value.matches(of: pattern).compactMap { match in
            let token = String(match.output)
            let keywords: Set<String> = ["true", "false", "null", "nil", "None", "True", "False", "undefined",
                "return", "throw", "break", "continue", "const", "let", "var", "if", "else", "for", "while", "async", "await"]
            if keywords.contains(token) || token.first?.isLetter == false && token.first != "_" && token.first != "$" {
                return token
            }
            return nil
        }
    }

    private static func lexicalTokens(in value: String) -> [String] {
        value.matches(of: /[\p{L}\p{N}]+(?:[_@.'’\-][\p{L}\p{N}]+)*/)
            .map { String($0.output) }
    }

    private static func words(in value: String) -> [String] {
        value.split(whereSeparator: \.isWhitespace).map(String.init)
    }
}
