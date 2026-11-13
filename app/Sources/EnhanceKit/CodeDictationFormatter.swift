import Foundation

/// A conservative spoken-code grammar. Commands are explicit; ordinary words
/// are not rewritten as prose. Quoted strings and `literal` escapes bypass the
/// grammar so an operator name can also be an identifier or string value.
struct CodeDictationFormatter {
    static let recognitionContext = "Spoken source code commands: const; let; camel case; snake case; pascal case; double quote; single quote; open parenthesis; close parenthesis; semicolon; literal."
    private enum Kind { case tight, spaced, open, close, newline, indent, dedent }
    private struct Command {
        let words: [String]
        let output: String
        let kind: Kind
    }

    private static let commands: [Command] = {
        let groups: [(String, Kind, [String])] = [
            ("===", .spaced, ["strictly equals", "triple equals", "strict equality"]),
            ("!==", .spaced, ["strictly not equals", "strict inequality"]),
            ("==", .spaced, ["double equals", "equals equals", "is equal to"]),
            ("!=", .spaced, ["not equal to", "not equals", "bang equals"]),
            (">=", .spaced, ["greater than or equal to", "greater than or equal"]),
            ("<=", .spaced, ["less than or equal to", "less than or equal"]),
            ("=>", .spaced, ["fat arrow", "arrow function"]),
            ("->", .spaced, ["right arrow", "thin arrow"]),
            ("+=", .spaced, ["plus equals"]), ("-=", .spaced, ["minus equals"]),
            ("*=", .spaced, ["times equals"]), ("/=", .spaced, ["divide equals"]),
            ("++", .close, ["plus plus", "increment"]), ("--", .close, ["minus minus", "decrement"]),
            ("&&", .spaced, ["logical and", "double ampersand"]),
            ("||", .spaced, ["logical or", "double pipe"]),
            ("??", .spaced, ["null coalescing", "double question mark"]),
            ("?.", .tight, ["optional chaining", "question mark dot"]),
            ("=", .spaced, ["equals", "equal sign"]),
            ("+", .spaced, ["plus", "plus sign"]), ("-", .spaced, ["minus", "minus sign"]),
            ("*", .spaced, ["times", "asterisk", "multiply by"]),
            ("/", .spaced, ["divided by", "forward slash"]),
            ("%", .spaced, ["modulo", "percent sign"]),
            (">", .spaced, ["greater than"]), ("<", .spaced, ["less than"]),
            ("!", .open, ["exclamation mark", "bang"]),
            ("(", .open, ["open parenthesis", "open parentheses", "open paren"]),
            (")", .close, ["close parenthesis", "close parentheses", "close paren"]),
            ("[", .open, ["open square bracket", "open bracket"]),
            ("]", .close, ["close square bracket", "close bracket"]),
            ("<", .open, ["open angle bracket"]), (">", .close, ["close angle bracket"]),
            ("{", .spaced, ["open curly brace", "open brace"]),
            ("}", .close, ["close curly brace", "close brace"]),
            (".", .tight, ["dot", "period symbol"]),
            ("_", .tight, ["underscore"]),
            (";", .close, ["semicolon", "semi colon"]),
            (",", .close, ["comma"]), (":", .close, ["colon"]),
            ("?", .spaced, ["question mark"]),
            ("@", .open, ["at sign", "at symbol"]),
            ("#", .open, ["hash sign", "hash symbol"]),
            ("\n", .newline, ["new line", "newline"]),
            ("", .indent, ["indent"]), ("", .dedent, ["dedent", "unindent"]),
        ]
        return groups.flatMap { output, kind, phrases in
            phrases.map { Command(words: $0.components(separatedBy: " "), output: output, kind: kind) }
        }.sorted { $0.words.count > $1.words.count }
    }()

    func format(_ source: String, vocabulary: [String] = []) -> String {
        // Recognizers can emit a mixture of spoken commands and actual symbols.
        // Keep quoted tokens atomic, but separate operators even without spaces.
        let pattern = #/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'|`(?:[^`\\]|\\.)*`|(?i:\bx-ray\b)|===|!==|==|!=|>=|<=|=>|->|\+=|-=|\*=|\/=|\+\+|--|&&|\|\||\?\?|\?\.|[=+\-*\/%!<>&|()\[\]{};]|[^\s=+\-*\/%!<>&|()\[\]{};]+/#
        let tokenMatches = source.matches(of: pattern)
        var tokens = tokenMatches.map { String($0.output) }
        var ranges = tokenMatches.map(\.range)
        func normalized(_ token: String) -> String {
            token.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?" )).lowercased()
        }
        var words = tokens.map(normalized)
        func matches(_ phrase: [String], at index: Int) -> Bool {
            guard index + phrase.count <= words.count,
                  Array(words[index..<index + phrase.count]) == phrase else { return false }
            // Do not form a command across argument or line boundaries in code
            // the recognizer already wrote, e.g. fetch(plus,\n equals).
            for position in index..<(index + phrase.count - 1) {
                if let last = tokens[position].last, ",;".contains(last) { return false }
                let lower = ranges[position].upperBound
                let upper = ranges[position + 1].lowerBound
                if lower < upper, source[lower..<upper].contains(where: \.isNewline) { return false }
            }
            return true
        }
        func command(at index: Int) -> Command? {
            guard index < tokens.count else { return nil }
            if let symbol = Self.commands.first(where: { !$0.output.isEmpty && $0.output == tokens[index] }) {
                return Command(words: [tokens[index]], output: symbol.output, kind: symbol.kind)
            }
            return Self.commands.first { matches($0.words, at: index) }
        }
        let quoteCommands: [([String], String)] = [
            (["lowercase", "quote"], "\""), (["uppercase", "quote"], "\""),
            (["open", "double", "quotes"], "\""), (["double", "quotes"], "\""),
            (["open", "single", "quotes"], "'"), (["single", "quotes"], "'"),
            (["open", "double", "quote"], "\""), (["double", "quote"], "\""),
            (["open", "single", "quote"], "'"), (["single", "quote"], "'"),
            (["doublequote"], "\""), (["singlequote"], "'"),
            (["backtick"], "`"), (["quote"], "\"")
        ]
        let styles = ["camel", "snake", "pascal", "kebab"]
        func identifierStyle(at index: Int) -> (style: String, length: Int)? {
            for style in styles {
                if matches([style, "case"], at: index) { return (style, 2) }
                if matches([style + "case"], at: index) { return (style, 1) }
            }
            return nil
        }
        let hasCommands = words.indices.contains { index in
            command(at: index) != nil || words[index] == "literal" || words[index] == "spell"
                || quoteCommands.contains { matches($0.0, at: index) }
                || identifierStyle(at: index) != nil
        }
        let hasSpokenStructure = words.indices.contains { index in
            (command(at: index)?.words.count ?? 0) > 1
                || ["semicolon", "newline", "indent", "dedent", "literal", "spell"].contains(words[index])
                || quoteCommands.contains { matches($0.0, at: index) }
                || identifierStyle(at: index) != nil
                || ["camelcase", "snakecase", "pascalcase", "kebabcase"].contains(where: { words[index].hasPrefix($0) })
        }
        if source.contains(where: { "=;{}()[]".contains($0) }), !hasSpokenStructure {
            return source.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Already-written code must keep its existing whitespace and symbols.
        if !hasCommands { return source.trimmingCharacters(in: .whitespacesAndNewlines) }

        var output = ""
        var indentation = 0
        var index = 0
        var attachNext = false
        let numberFormatter = NumberFormatter()
        numberFormatter.locale = Locale(identifier: "en_US")
        numberFormatter.numberStyle = .spellOut
        let numberWords = Set("zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty thirty forty fifty sixty seventy eighty ninety hundred thousand million billion point".split(separator: " ").map(String.init))
        let phoneticNames = "alpha bravo charlie delta echo foxtrot golf hotel india juliett kilo lima mike november oscar papa quebec romeo sierra tango uniform victor whiskey xray yankee zulu"
            .split(separator: " ").map { String($0) }
        let letters = "abcdefghijklmnopqrstuvwxyz".map { String($0) }
        var spellingAlphabet = Dictionary(uniqueKeysWithValues: zip(phoneticNames, letters))
        spellingAlphabet.merge(["alfa": "a", "juliet": "j", "x-ray": "x"]) { first, _ in first }
        let digitWords = Dictionary(uniqueKeysWithValues: zip(
            "zero one two three four five six seven eight nine".split(separator: " ").map(String.init),
            (0...9).map(String.init)
        ))
        func trimSpaces() { while output.last == " " { output.removeLast() } }
        func trimTokenSpaces() {
            let line = output.split(separator: "\n", omittingEmptySubsequences: false).last ?? ""
            if !line.allSatisfy(\.isWhitespace) { trimSpaces() }
        }
        func appendWord(_ value: String) {
            if !output.isEmpty, !attachNext, let last = output.last,
               !" \n([.@#!".contains(last) { output += " " }
            output += value
            attachNext = false
        }
        func rawWord(_ position: Int) -> String {
            tokens[position].trimmingCharacters(in: CharacterSet(charactersIn: ".,"))
        }
        let keywords: Set<String> = ["const", "let", "var", "func", "function", "return", "if", "else",
            "for", "while", "class", "struct", "def", "import", "from", "async", "await"]
        while index < tokens.count {
            // Expand recognizer-written CamelCase commands only while parsing
            // commands, never inside quoted content, literal escapes or names.
            if ["camelcase", "snakecase", "pascalcase", "kebabcase", "doublequote", "singlequote"]
                .contains(where: { words[index].hasPrefix($0) }) {
                let expanded = tokens[index].replacingOccurrences(
                    of: #"(?<=[a-z0-9])(?=[A-Z])|(?<=[A-Z])(?=[A-Z][a-z])"#,
                    with: " ", options: .regularExpression).components(separatedBy: " ")
                tokens.replaceSubrange(index...index, with: expanded)
                words.replaceSubrange(index...index, with: expanded.map(normalized))
                ranges.replaceSubrange(index...index, with: Array(repeating: ranges[index], count: expanded.count))
            }
            if words[index] == "literal", index + 1 < tokens.count {
                index += 1
                let length = 1
                appendWord((index..<index + length).map(rawWord).joined(separator: " "))
                index += length
                continue
            }
            if words[index] == "spell" {
                index += 1
                var identifier = ""
                var uppercase = false
                while index < tokens.count, !matches(["end", "spelling"], at: index) {
                    let word = words[index]
                    if word == "capital" { uppercase = true; index += 1; continue }
                    let symbol = ["underscore": "_", "dash": "-", "dot": "."][word]
                    let letter = symbol ?? spellingAlphabet[word] ?? digitWords[word] ?? (word.count == 1 ? word : nil)
                    guard let letter else { break }
                    identifier += uppercase ? letter.uppercased() : letter
                    uppercase = false
                    index += 1
                }
                appendWord(identifier.isEmpty ? "spell" : identifier)
                if matches(["end", "spelling"], at: index) { index += 2 }
                continue
            }
            if let (opening, delimiter) = quoteCommands.first(where: { matches($0.0, at: index) }) {
                index += opening.count
                let start = index
                // "open double quote" is closed by "double quote" as well as
                // "close double quote". Case-control commands use the same close.
                let closings: [[String]] = [["end", "quote"], ["close", "quote"], opening]
                    + quoteCommands.filter { $0.1 == delimiter && !$0.0.contains("lowercase") && !$0.0.contains("uppercase") }
                        .flatMap { phrase, _ in [phrase, ["close"] + Array(phrase.suffix(2))] }
                func closing(at position: Int) -> [String]? {
                    closings.sorted { $0.count > $1.count }.first { matches($0, at: position) }
                }
                while index < tokens.count,
                      closing(at: index) == nil { index += 1 }
                let spokenContent = start < index
                    ? String(source[ranges[start].lowerBound..<ranges[index - 1].upperBound]) : ""
                var content = spokenContent
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: delimiter, with: "\\" + delimiter)
                if opening.first == "lowercase" { content = content.lowercased() }
                if opening.first == "uppercase" { content = content.uppercased() }
                appendWord(delimiter + content + delimiter)
                if let ending = closing(at: index) { index += ending.count }
                continue
            }
            if let naming = identifierStyle(at: index) {
                let style = naming.style
                index += naming.length
                let start = index
                while index < tokens.count, command(at: index) == nil,
                      !matches(["end", "name"], at: index) { index += 1 }
                let parts = words[start..<index]
                let identifier: String
                switch style {
                case "snake": identifier = parts.joined(separator: "_")
                case "kebab": identifier = parts.joined(separator: "-")
                case "pascal": identifier = parts.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
                default: identifier = (parts.first ?? "") + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
                }
                let compact = parts.joined()
                let preferred = vocabulary.first { term in
                    guard term.filter({ $0.isLetter || $0.isNumber }).lowercased() == compact else { return false }
                    switch style {
                    case "snake": return term.contains("_")
                    case "kebab": return term.contains("-")
                    case "pascal": return term.first?.isUppercase == true && !term.contains("_")
                    default: return term.first?.isLowercase == true && !term.contains("_") && !term.contains("-")
                    }
                }
                appendWord(preferred ?? identifier)
                if matches(["end", "name"], at: index) { index += 2 }
                continue
            }
            if let command = command(at: index) {
                switch command.kind {
                case .newline:
                    trimSpaces()
                    output += "\n" + String(repeating: " ", count: indentation * 4)
                    attachNext = false
                case .indent, .dedent:
                    indentation = max(0, indentation + (command.kind == .indent ? 1 : -1))
                    if output.split(separator: "\n", omittingEmptySubsequences: false).last?.allSatisfy(\.isWhitespace) == true {
                        trimSpaces()
                        output += String(repeating: " ", count: indentation * 4)
                    }
                case .spaced:
                    trimTokenSpaces()
                    if !output.isEmpty, output.last != "\n", output.last != " " { output += " " }
                    output += command.output + " "
                    attachNext = false
                case .tight:
                    trimSpaces()
                    output += command.output
                    attachNext = true
                case .open:
                    trimTokenSpaces()
                    if command.output == "(", ["if", "while", "for", "switch", "catch"].contains(output.split(separator: " ").last.map(String.init) ?? "") { output += " " }
                    output += command.output
                    attachNext = true
                case .close:
                    trimTokenSpaces()
                    output += command.output
                    attachNext = false
                }
                index += command.words.count
                continue
            }
            if ["um", "uh", "erm"].contains(words[index]) { index += 1; continue }
            if numberWords.contains(words[index]) {
                var end = index + 1
                while end < words.count, numberWords.contains(words[end]) { end += 1 }
                if let number = numberFormatter.number(from: words[index..<end].joined(separator: " ")) {
                    appendWord(number.stringValue)
                    index = end
                    continue
                }
            }
            let raw = rawWord(index)
            let term = vocabulary.first { $0.caseInsensitiveCompare(raw) == .orderedSame }
            var value = keywords.contains(words[index]) ? words[index] : raw
            if let next = command(at: index + 1), next.output == "=", let first = value.first {
                value = first.lowercased() + value.dropFirst()
            }
            appendWord(term ?? value)
            index += 1
        }
        trimSpaces()
        return output
    }
}
