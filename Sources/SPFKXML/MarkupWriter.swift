// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

/// Writes nodes as XML text. Control characters XML cannot hold are dropped.
struct MarkupWriter {
    private var bytes: [UInt8] = []

    var string: String {
        String(decoding: bytes, as: UTF8.self)
    }

    mutating func write(line: String) {
        bytes.append(contentsOf: line.utf8)
        bytes.append(UInt8(ascii: "\n"))
    }

    mutating func write(_ node: MarkupNode) {
        switch node {
        case let .element(element):
            write(element)

        case let .text(string):
            write(string, escaping: .text)

        case let .cdata(string):
            raw("<![CDATA[")
            write(string.replacingOccurrences(of: "]]>", with: "]]]]><![CDATA[>", options: .literal), escaping: .nothing)
            raw("]]>")

        case let .comment(string):
            raw("<!--")
            write(string.breakingDoubleHyphens, escaping: .nothing)
            raw("-->")

        case let .processingInstruction(target, data):
            raw("<?")
            raw(target)
            if let data, !data.isEmpty {
                raw(" ")
                write(data.replacingOccurrences(of: "?>", with: "? >", options: .literal), escaping: .nothing)
            }
            raw("?>")
        }
    }

    mutating func write(_ element: MarkupElement) {
        raw("<")
        raw(element.name)

        if element.attributes.count == 1, let (name, value) = element.attributes.first {
            writeAttribute(name, value)
        } else if !element.attributes.isEmpty {
            for (name, value) in element.attributes.sorted(by: { $0.key < $1.key }) {
                writeAttribute(name, value)
            }
        }

        guard !element.children.isEmpty else {
            raw("/>")
            return
        }

        raw(">")
        for child in element.children {
            write(child)
        }
        raw("</")
        raw(element.name)
        raw(">")
    }

    private mutating func writeAttribute(_ name: String, _ value: String) {
        raw(" ")
        raw(name)
        raw("=\"")
        write(value, escaping: .attribute)
        raw("\"")
    }

    private mutating func raw(_ string: String) {
        bytes.append(contentsOf: string.utf8)
    }
}

// MARK: - Escaping

extension MarkupWriter {
    private enum Escaping {
        case text, attribute, nothing
    }

    private mutating func write(_ string: String, escaping: Escaping) {
        for byte in string.utf8 {
            // Every character that needs handling sorts at or below ">".
            guard byte <= UInt8(ascii: ">") else {
                bytes.append(byte)
                continue
            }

            switch (byte, escaping) {
            case (UInt8(ascii: "&"), .text), (UInt8(ascii: "&"), .attribute): raw("&amp;")
            case (UInt8(ascii: "<"), .text), (UInt8(ascii: "<"), .attribute): raw("&lt;")
            case (UInt8(ascii: ">"), .text), (UInt8(ascii: ">"), .attribute): raw("&gt;")
            case (0x0D, .text), (0x0D, .attribute): raw("&#13;")
            case (UInt8(ascii: "\""), .attribute): raw("&quot;")
            case (0x09, .attribute): raw("&#9;")
            case (0x0A, .attribute): raw("&#10;")
            case (0x09, _), (0x0A, _), (0x0D, _), (0x20..., _): bytes.append(byte)
            default: break
            }
        }
    }
}

extension String {
    /// A comment may not hold `--` or end in `-`.
    fileprivate var breakingDoubleHyphens: String {
        guard contains("--") || hasSuffix("-") else { return self }

        var broken = ""
        for character in self {
            if character == "-", broken.last == "-" { broken.append(" ") }
            broken.append(character)
        }
        return broken.last == "-" ? broken + " " : broken
    }
}
