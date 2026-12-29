import Foundation

/// The TOML subset used by Iconz: one scalar or string array per line, and
/// [labels], [accents], and [iconLimits] tables. Reject unsupported syntax before changing a file.
public enum PreferencesFile {
    public static func decode(_ text: String) throws -> Preferences {
        try Document(text).values
    }

    /// Keep comments, existing order and unchanged spellings, including literal strings.
    public static func encode(_ prefs: Preferences, preserving text: String = "") throws -> String {
        let document = try Document(text)
        let result = document.render(prefs)
        guard try decode(result) == prefs else { throw Problem("Settings cannot be represented as TOML.") }
        return result
    }

    private struct Problem: LocalizedError, CustomStringConvertible {
        let description: String
        var errorDescription: String? { description }
        init(_ message: String) { description = message }
    }

    private enum Field {
        case flag(WritableKeyPath<Preferences, Bool>)
        case integer(WritableKeyPath<Preferences, Int>, ClosedRange<Int>)
        case opacity
        case text(WritableKeyPath<Preferences, String>)
        case list(WritableKeyPath<Preferences, [String]>)

        func read(_ line: inout Line, into p: inout Preferences) throws {
            switch self {
            case .flag(let path):
                guard let value = Bool(String(line.token())) else { throw Problem("Expected true or false.") }
                p[keyPath: path] = value
            case .integer(let path, let range):
                p[keyPath: path] = try line.integer(range)
            case .opacity:
                let word = line.token()
                guard word.wholeMatch(of: /[+-]?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+-]?[0-9]+)?/) != nil,
                      let n = Double(word), (0...1).contains(n) else { throw Problem("Expected opacity from 0 to 1.") }
                p.inactiveOpacity = n
            case .text(let path):
                let value = try line.string()
                switch path {
                case \Preferences.inactiveText where value == "auto":
                    break
                case \Preferences.activeBorder, \Preferences.activeBackground, \Preferences.activeText, \Preferences.inactiveText:
                    try checkColor(value)
                case \Preferences.theme:
                    guard ["Nord", "System", "Catppuccin", "Tokyo Night", "Monochrome", "Custom"].contains(value)
                    else { throw Problem("Unknown theme.") }
                case \Preferences.style:
                    guard Preferences.styles.contains(value) else { throw Problem("Unknown workspace style.") }
                case \Preferences.indicator:
                    guard ["Underline", "Dot", "Background", "Border", "Dim others", "None"].contains(value)
                    else { throw Problem("Unknown app indicator.") }
                case \Preferences.toggleKey:
                    guard ["Option", "Command", "Control", "Shift"].contains(value)
                    else { throw Problem("Expected Option, Command, Control or Shift.") }
                case \Preferences.display:
                    guard ["primary", "all"].contains(value) || UUID(uuidString: value) != nil
                    else { throw Problem("Expected primary, all or a display UUID.") }
                default:
                    guard !value.isEmpty else { throw Problem("Expected a font name.") }
                }
                p[keyPath: path] = value
            case .list(let path):
                try line.expect("[")
                var entries: [String] = []
                var seen = Set<String>()
                while !line.take("]") {
                    let item = try line.string()
                    guard !item.isEmpty, seen.insert(item).inserted else { throw Problem("Empty or duplicate entry.") }
                    entries.append(item)
                    if line.take("]") { break }
                    try line.expect(",")
                }
                p[keyPath: path] = entries
            }
        }

        func write(_ p: Preferences) -> String {
            switch self {
            case .flag(let path): return String(p[keyPath: path])
            case .integer(let path, _): return String(p[keyPath: path])
            case .opacity: return String(p.inactiveOpacity)
            case .text(let path): return quote(p[keyPath: path])
            case .list(let path): return "[" + p[keyPath: path].map(quote).joined(separator: ", ") + "]"
            }
        }
    }

    private static var fields: [String: Field] { [
        "enabled": .flag(\.enabled), "startupHidden": .flag(\.startupHidden),
        "style": .text(\.style), "hideInFullScreen": .flag(\.hideInFullScreen),
        "indicator": .text(\.indicator), "theme": .text(\.theme), "activeBorder": .text(\.activeBorder),
        "activeBorderWidth": .integer(\.activeBorderWidth, 0...6),
        "activeBackground": .text(\.activeBackground), "activeText": .text(\.activeText),
        "inactiveText": .text(\.inactiveText), "font": .text(\.font), "fontSize": .integer(\.fontSize, 8...24),
        "bold": .flag(\.bold), "iconSize": .integer(\.iconSize, 10...32), "iconGap": .integer(\.iconGap, 0...24),
        "labelGap": .integer(\.labelGap, 0...24), "padding": .integer(\.padding, 0...24),
        "pillHeight": .integer(\.pillHeight, 16...40), "radius": .integer(\.radius, 0...20),
        "spacing": .integer(\.spacing, 0...24), "inactiveOpacity": .opacity, "borderWidth": .integer(\.borderWidth, 0...6),
        "maxIcons": .integer(\.maxIcons, 1...16), "maxWidth": .integer(\.maxWidth, 100...2000),
        "showEmpty": .flag(\.showEmpty), "showLabels": .flag(\.showLabels), "showMode": .flag(\.showMode),
        "deduplicate": .flag(\.deduplicate), "hidden": .list(\.hidden), "excludedApps": .list(\.excludedApps),
        "order": .list(\.order), "noIcons": .list(\.noIcons), "toggleKey": .text(\.toggleKey),
        "hoverTitles": .flag(\.hoverTitles), "hoverDelayMS": .integer(\.hoverDelayMS, 150...1500),
        "doubleTapMS": .integer(\.doubleTapMS, 200...900), "clickIcons": .flag(\.clickIcons),
        "reserveSpace": .flag(\.reserveSpace),
        "offset": .integer(\.offset, 0...300), "display": .text(\.display),
        "pollSeconds": .integer(\.pollSeconds, 1...60), "timeoutMS": .integer(\.timeoutMS, 250...10000)
    ] }

    private static func checkColor(_ value: String) throws {
        guard value.wholeMatch(of: /#[0-9a-fA-F]{6}/) != nil else { throw Problem("Expected a color like #88C0D0.") }
    }

    private static func quote(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static let tables = ["labels", "accents", "iconLimits"]

    private struct Document {
        var values = Preferences()
        var sections = [""]
        var lines: [String: [String]] = [:]
        var positions: [String: [String: (index: Int, span: Range<String.Index>)]] = [:]

        init(_ text: String) throws {
            let schema = fields
            var section = ""
            for (i, raw) in text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" }).enumerated() {
                if raw.isEmpty && raw.endIndex == text.endIndex { continue }
                let source = String(raw)
                var line = Line(rest: source[...])
                line.spaces()
                var key = ""
                do {
                    if line.take("[") {
                        let name = try line.key()
                        guard tables.contains(name), !sections.contains(name)
                        else { throw Problem("Unknown or duplicate table [\(name)].") }
                        try line.expect("]")
                        section = name
                        sections.append(name)
                    } else if !line.finished {
                        key = try line.key()
                        guard positions[section]?[key] == nil else { throw Problem("Duplicate key.") }
                        try line.expect("=")
                        line.spaces()
                        let start = line.rest.startIndex
                        switch section {
                        case "" where key == "schemaVersion":
                            guard line.token() == "1" else { throw Problem("Unsupported Iconz settings version.") }
                        case "" where key == "background":
                            // v1.4 painted the entire panel. Consume old colors until the next save.
                            try checkColor(line.string())
                        case "iconLimits": values.iconLimits[key] = try line.integer(1...16)
                        case "labels": values.labels[key] = try line.string()
                        case "accents":
                            let color = try line.string()
                            try checkColor(color)
                            values.accents[key] = color
                        default:
                            guard let field = schema[key] else { throw Problem("Unknown setting.") }
                            try field.read(&line, into: &values)
                        }
                        let index = lines[section]?.count ?? 0
                        positions[section, default: [:]][key] = (index, start..<line.rest.startIndex)
                    }
                    line.spaces()
                    guard line.finished else { throw Problem("Unexpected text after value.") }
                    lines[section, default: []].append(source)
                } catch {
                    let subject = key.isEmpty ? "" : " (\(key))"
                    throw Problem("Line \(i + 1)\(subject): \(error.localizedDescription)")
                }
            }
            if positions[""]?["background"] != nil {
                let oldLabels = ["Nord": "#D8DEE9", "System": "#F2F2F7", "Catppuccin": "#CDD6F4",
                                 "Tokyo Night": "#C0CAF5", "Monochrome": "#BEBEBE"]
                if oldLabels[values.theme] == values.inactiveText { values.inactiveText = "auto" }
            }
        }

        func render(_ prefs: Preferences) -> String {
            let schema = fields
            func rendered(_ p: Preferences, _ section: String) -> [String: String] {
                switch section {
                case "iconLimits": return p.iconLimits.mapValues { String($0) }
                case "labels": return p.labels.mapValues(quote)
                case "accents": return p.accents.mapValues(quote)
                default:
                    var result = schema.mapValues { $0.write(p) }
                    result["schemaVersion"] = "1"
                    return result
                }
            }
            var output = [String]()
            for section in sections + tables.filter({ !sections.contains($0) }) {
                let old = rendered(values, section)
                let new = rendered(prefs, section)
                var rows = lines[section] ?? []
                if !section.isEmpty && rows.isEmpty {
                    if new.isEmpty { continue }
                    rows = ["", "[\(section)]"]
                }
                let locations = positions[section] ?? [:]
                for (key, location) in locations where new[key] != old[key] ||
                    (section.isEmpty && locations["background"] != nil && ["background", "inactiveText"].contains(key)) {
                    if let value = new[key] {
                        rows[location.index].replaceSubrange(location.span, with: value)
                    } else {
                        let suffix = rows[location.index][location.span.upperBound...]
                        rows[location.index] = String(suffix.drop(while: { $0 == " " || $0 == "\t" }))
                    }
                }
                for (key, value) in new.sorted(by: { $0.key < $1.key }) where locations[key] == nil {
                    let name = section.isEmpty ? key : quote(key)
                    rows.append("\(name) = \(value)")
                }
                output += rows
            }
            return output.joined(separator: "\n") + "\n"
        }
    }

    private struct Line {
        var rest: Substring
        var finished: Bool { rest.isEmpty || rest.first == "#" }

        mutating func spaces() { rest = rest.drop(while: { $0 == " " || $0 == "\t" }) }
        mutating func take(_ ch: Character) -> Bool {
            spaces()
            guard rest.first == ch else { return false }
            rest.removeFirst()
            return true
        }
        mutating func expect(_ ch: Character) throws {
            guard take(ch) else { throw Problem("Expected \(ch).") }
        }
        mutating func integer(_ range: ClosedRange<Int>) throws -> Int {
            let word = token()
            guard word.wholeMatch(of: /[+-]?(0|[1-9][0-9]*)/) != nil,
                  let n = Int(word), range.contains(n) else {
                throw Problem("Expected an integer from \(range.lowerBound) to \(range.upperBound).")
            }
            return n
        }
        mutating func token() -> Substring {
            let word = rest.prefix(while: { $0 != " " && $0 != "\t" && $0 != "#" })
            rest.removeFirst(word.count)
            return word
        }
        mutating func key() throws -> String {
            spaces()
            if rest.first == "\"" || rest.first == "'" { return try string() }
            let name = rest.prefix(while: { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
            guard !name.isEmpty else { throw Problem("Expected a key.") }
            rest.removeFirst(name.count)
            return String(name)
        }
        mutating func string() throws -> String {
            spaces()
            guard let delimiter = rest.first, delimiter == "'" || delimiter == "\"" else {
                throw Problem("Expected a quoted string.")
            }
            rest.removeFirst()
            var value = ""
            while let ch = rest.popFirst() {
                if ch == delimiter { return value }
                if ch == "\\", delimiter == "\"" {
                    guard let next = rest.popFirst(), next == "\\" || next == "\"" else {
                        throw Problem("Only escaped backslashes and double quotes are supported.")
                    }
                    value.append(next)
                } else {
                    if let ascii = ch.asciiValue, ascii != 9 && (ascii < 32 || ascii == 127) {
                        throw Problem("Invalid control character.")
                    }
                    value.append(ch)
                }
            }
            throw Problem("Unclosed string.")
        }
    }
}
