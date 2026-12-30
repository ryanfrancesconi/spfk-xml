// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

/// One node of an element's content. Text is held as read, whitespace between elements included.
public enum MarkupNode: Sendable, Equatable {
    case element(MarkupElement)
    case text(String)
    case cdata(String)
    case comment(String)
    case processingInstruction(target: String, data: String?)
}

extension MarkupNode {
    var isElement: Bool {
        if case .element = self { true } else { false }
    }

    /// The text of a text node or a CDATA section.
    var characters: String? {
        switch self {
        case let .text(string), let .cdata(string): string
        default: nil
        }
    }

    /// Whether this is a text node of XML whitespace alone. A CDATA section never is.
    var isWhitespace: Bool {
        if case let .text(string) = self { string.isXMLWhitespace } else { false }
    }

    /// What follows the last line break of a whitespace node, nil when there is no line break.
    var indentation: String? {
        guard case let .text(string) = self, string.isXMLWhitespace,
              let lineBreak = string.unicodeScalars.lastIndex(of: "\n")
        else { return nil }

        return String(string.unicodeScalars[string.unicodeScalars.index(after: lineBreak)...])
    }
}

extension String {
    var isXMLWhitespace: Bool {
        utf8.allSatisfy { $0 == 0x20 || $0 == 0x0A || $0 == 0x09 || $0 == 0x0D }
    }
}
