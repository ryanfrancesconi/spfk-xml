// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

/// An XML document as a value, keeping what a re-serialization usually loses: comments, CDATA
/// sections, processing instructions and the whitespace between elements.
///
/// Attribute order, `<e></e>` against `<e/>`, a DOCTYPE and whitespace outside the root are not kept.
public struct MarkupDocument: Sendable, Equatable {
    /// What a document created here starts with.
    public static let defaultDeclaration = #"<?xml version="1.0" encoding="utf-8" standalone="no"?>"#

    /// The XML declaration, `<?xml …?>`. One naming another encoding is held as naming UTF-8.
    public var declaration: String?

    /// Comments and processing instructions before the root.
    public var prolog: [MarkupNode]

    public var root: MarkupElement

    /// Comments and processing instructions after the root.
    public var epilog: [MarkupNode]

    /// False when there was no layout to read: ``serialized`` then indents with tabs.
    private let hasOwnLayout: Bool

    public init(root: MarkupElement) {
        declaration = Self.defaultDeclaration
        prolog = []
        self.root = root
        epilog = []
        hasOwnLayout = false
    }

    /// Throws `XMLParser`'s error, with its line and column in `userInfo`, when `xml` is not well-formed.
    ///
    /// - Parameter escapesStrayAmpersands: reads a `&` that begins no reference as text, in a document
    ///   that does not parse otherwise.
    public init(xml: String, escapesStrayAmpersands: Bool = false) throws {
        do {
            try self.init(parsing: xml)
        } catch {
            guard escapesStrayAmpersands, let escaped = xml.escapingStrayAmpersands,
                  let document = try? Self(parsing: escaped)
            else { throw error }

            self = document
        }
    }

    private init(parsing xml: String) throws {
        var data = Data(xml.utf8)
        declaration = MarkupDeclaration.take(from: &data)

        let parsed = try MarkupParser.parse(data)
        prolog = parsed.prolog
        root = parsed.root
        epilog = parsed.epilog
        hasOwnLayout = parsed.root.children.contains { !$0.isWhitespace }
    }
}

// MARK: - Writing

extension MarkupDocument {
    /// The document with its own whitespace, or indented with tabs when it was created here.
    public var serialized: String {
        guard !hasOwnLayout else { return write(root) }

        var root = root
        root.layOut(at: "", unit: MarkupElement.defaultIndentationUnit)
        return write(root)
    }

    /// The document re-indented with tabs, for display.
    public var prettyPrinted: String {
        write(root.reindented())
    }

    private func write(_ root: MarkupElement) -> String {
        var writer = MarkupWriter()

        if let declaration {
            writer.write(line: declaration)
        }

        for node in prolog {
            writer.write(node)
            writer.write(line: "")
        }

        writer.write(root)

        for node in epilog {
            writer.write(line: "")
            writer.write(node)
        }

        return writer.string
    }
}

extension MarkupElement {
    /// The element alone, with its own whitespace and no declaration.
    public var serialized: String {
        var writer = MarkupWriter()
        writer.write(self)
        return writer.string
    }
}

// MARK: - Stray ampersands

extension String {
    /// Nil when there is nothing to escape. CDATA sections, comments and processing instructions hold
    /// a `&` as it is.
    fileprivate var escapingStrayAmpersands: String? {
        let literal = #"<!\[CDATA\[[\s\S]*?\]\]>|<!--[\s\S]*?-->|<\?[\s\S]*?\?>"#
        let stray = #"&(?![A-Za-z_][A-Za-z0-9._-]*;|#[0-9]+;|#x[0-9A-Fa-f]+;)"#

        guard let expression = try? NSRegularExpression(pattern: "\(literal)|(\(stray))") else { return nil }

        let source = self as NSString
        let matches = expression.matches(in: self, range: NSRange(location: 0, length: source.length))
            .map { $0.range(at: 1) }
            .filter { $0.location != NSNotFound }

        guard !matches.isEmpty else { return nil }

        var escaped = ""
        var position = 0

        for match in matches {
            escaped += source.substring(with: NSRange(location: position, length: match.location - position))
            escaped += "&amp;"
            position = match.location + match.length
        }

        return escaped + source.substring(from: position)
    }
}
