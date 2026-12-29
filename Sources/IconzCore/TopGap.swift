import Foundation

/// Rewrites one root scalar without reformatting the user's AeroSpace file.
/// The marker records both inputs, so restoration never guesses a former value.
public enum TopGap {
    private enum Failure: LocalizedError {
        case unsupported, changed, range

        var errorDescription: String? {
            switch self {
            case .unsupported:
                "Automatic spacing needs one root gaps.outer.top = <integer> rule. Custom monitor rules are left alone."
            case .changed:
                "The Iconz top gap was edited. Check gaps.outer.top and its Iconz marker before changing spacing."
            case .range:
                "The top gap and reserved height must be non-negative and fit in an integer."
            }
        }
    }

    private static let marker = "# Iconz top-gap"

    public static func adjusted(_ text: String, reserve: Int) throws -> String {
        guard reserve >= 0 else { throw Failure.range }
        guard reserve > 0 || text.contains(marker) else { return text }

        var scanner = Scanner()
        var section = ""
        var candidates: [Substring] = []
        var nested = false
        var marked = 0
        for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" }) {
            let startsStatement = scanner.quote == nil && scanner.depth == 0
            let comment = scanner.scan(line)
            let code = line[..<comment.startIndex].trimmingCharacters(in: .whitespaces)
            if !code.isEmpty && comment.hasPrefix(marker) { marked += 1 }
            guard startsStatement else { continue }
            if code.hasPrefix("[") {
                section = path(code.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))) + "."
            } else if let equal = code.firstIndex(of: "=") {
                let key = section + path(String(code[..<equal]))
                if ["gaps", "gaps.outer", "gaps.outer.top"].contains(key) {
                    if section.isEmpty { candidates.append(line) } else { nested = true }
                }
            }
        }

        if reserve == 0 && marked == 0 { return text }
        guard !nested, candidates.count == 1, let line = candidates.first,
              let prefix = line.prefixMatch(of: /[ \t]*gaps[ \t]*\.[ \t]*outer[ \t]*\.[ \t]*top[ \t]*=[ \t]*/) else {
            throw marked == 0 ? Failure.unsupported : Failure.changed
        }
        let value = line[prefix.range.upperBound...]
        let base: Int
        let end: String.Index
        if marked == 0 {
            guard let scalar = value.wholeMatch(of: #/(0|[1-9][0-9]*)[ \t]*(?:#.*)?/#),
                  let n = Int(scalar.1) else { throw Failure.unsupported }
            base = n
            end = scalar.1.endIndex
        } else {
            guard marked == 1,
                  let tag = value.firstMatch(of: #/ # Iconz top-gap base=([0-9]+) reserve=([0-9]+)/#),
                  let n = Int(tag.1), let previous = Int(tag.2), previous > 0,
                  n <= Int.max - previous,
                  value[..<tag.range.upperBound] == rule(n, previous),
                  value[tag.range.upperBound...].wholeMatch(of: #/[ \t]*(?:#.*)?/#) != nil else {
                throw Failure.changed
            }
            base = n
            end = tag.range.upperBound
        }
        guard base <= Int.max - reserve else { throw Failure.range }
        return text.replacingCharacters(in: value.startIndex..<end, with: rule(base, reserve))
    }

    private static func rule(_ base: Int, _ reserve: Int) -> String {
        guard reserve > 0 else { return String(base) }
        return "[{ monitor.main = \(base) }, \(base + reserve)] \(marker) base=\(base) reserve=\(reserve)"
    }

    /// Recognize alternate spellings to reject ambiguous or nested definitions.
    private static func path(_ key: String) -> String {
        key.split(separator: ".", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"'"))
        }.joined(separator: ".")
    }

    /// Track only TOML lexical boundaries. In particular, strings in shell
    /// commands can contain comments, table headers and whole example configs.
    private struct Scanner {
        var quote: Character?
        var depth = 0

        mutating func scan(_ line: Substring) -> Substring {
            var rest = line
            while let ch = rest.first {
                if let quote {
                    if quote == "\"", ch == "\\" {
                        rest = rest.dropFirst(2)
                    } else if ch == quote {
                        let run = rest.prefix(while: { $0 == quote })
                        rest = rest.dropFirst(run.count)
                        if run.count >= 3 { self.quote = nil }
                    } else {
                        rest.removeFirst()
                    }
                } else if ch == "#" {
                    return rest
                } else if ch == "\"" || ch == "'" {
                    rest.removeFirst()
                    if rest.starts(with: [ch, ch]) {
                        quote = ch
                        rest.removeFirst(2)
                    } else {
                        while let part = rest.popFirst() {
                            if part == ch { break }
                            if ch == "\"", part == "\\" { rest = rest.dropFirst() }
                        }
                    }
                } else {
                    if ch == "[" || ch == "{" { depth += 1 }
                    if ch == "]" || ch == "}" { depth -= 1 }
                    rest.removeFirst()
                }
            }
            return rest
        }
    }
}
