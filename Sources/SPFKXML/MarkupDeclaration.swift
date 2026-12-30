// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

/// The XML declaration, read before the parser runs: a parser given UTF-8 bytes would believe one
/// that names another encoding.
enum MarkupDeclaration {
    private enum Key: String {
        case version, encoding, standalone
    }

    /// Blanks the declaration in `data`, so the parser's line and column still hold, and returns it
    /// naming UTF-8. One that is malformed is left for the parser to refuse.
    static func take(from data: inout Data) -> String? {
        let byteOrderMark = Data([0xEF, 0xBB, 0xBF])
        let start = data.starts(with: byteOrderMark) ? byteOrderMark.count : 0
        let opening = Data("<?xml".utf8)

        guard data.dropFirst(start).starts(with: opening),
              let end = data.range(of: Data("?>".utf8), in: start ..< data.endIndex)
        else { return nil }

        let source = String(decoding: data[start ..< end.upperBound], as: UTF8.self)
        guard let declaration = naming(utf8: source) else { return nil }

        for index in start ..< end.upperBound where data[index] != 0x0A && data[index] != 0x0D {
            data[index] = 0x20
        }

        return declaration
    }

    /// `declaration` with any encoding but UTF-8 replaced by it; nil when it is malformed.
    private static func naming(utf8 declaration: String) -> String? {
        let bodyStart = declaration.index(declaration.startIndex, offsetBy: "<?xml".count)
        let bodyEnd = declaration.index(declaration.endIndex, offsetBy: -"?>".count)
        guard bodyStart < bodyEnd else { return nil }

        var body = declaration[bodyStart ..< bodyEnd]
        var keys: [Key] = []
        var encoding: Range<String.Index>?

        while true {
            let rest = body.drop(while: \.isWhitespace)
            guard !rest.isEmpty else { break }

            guard rest.startIndex != body.startIndex, let equals = rest.firstIndex(of: "="),
                  let key = Key(rawValue: rest[..<equals].trimmingCharacters(in: .whitespacesAndNewlines))
            else { return nil }

            let value = rest[rest.index(after: equals)...].drop(while: \.isWhitespace)

            guard let quote = value.first, quote == "\"" || quote == "'",
                  let close = value.dropFirst().firstIndex(of: quote)
            else { return nil }

            if key == .encoding {
                encoding = value.index(after: value.startIndex) ..< close
            }

            keys.append(key)
            body = value[value.index(after: close)...]
        }

        let isInOrder = [[.version], [.version, .encoding], [.version, .standalone], [.version, .encoding, .standalone]]
            .contains(keys)
        guard isInOrder else { return nil }

        guard let encoding, declaration[encoding].lowercased() != "utf-8" else { return declaration }
        return declaration.replacingCharacters(in: encoding, with: "UTF-8")
    }
}
