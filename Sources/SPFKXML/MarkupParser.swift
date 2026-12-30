// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

/// Builds the nodes of one document from `XMLParser`'s callbacks.
final class MarkupParser: NSObject {
    private var prolog: [MarkupNode] = []
    private var root: MarkupElement?
    private var epilog: [MarkupNode] = []

    /// The elements open at this point, outermost first.
    private var open: [MarkupElement] = []

    /// Text since the last node: the parser reports one run in several pieces.
    private var text = ""

    /// Carries the line, column and message, which the parser's own `parserError` can lack.
    private var error: (any Error)?

    static func parse(_ data: Data) throws -> (prolog: [MarkupNode], root: MarkupElement, epilog: [MarkupNode]) {
        let builder = MarkupParser()
        let parser = XMLParser(data: data)
        parser.delegate = builder

        guard parser.parse(), let root = builder.root else {
            throw builder.error ?? parser.parserError
                ?? NSError(domain: XMLParser.errorDomain, code: XMLParser.ErrorCode.emptyDocumentError.rawValue)
        }

        return (builder.prolog, root, builder.epilog)
    }

    private func append(_ node: MarkupNode) {
        flushText()

        if !open.isEmpty {
            open[open.count - 1].children.append(node)
        } else if root == nil {
            prolog.append(node)
        } else {
            epilog.append(node)
        }
    }

    private func flushText() {
        guard !text.isEmpty else { return }

        if !open.isEmpty {
            open[open.count - 1].children.append(.text(text))
        }

        text = ""
    }
}

extension MarkupParser: XMLParserDelegate {
    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
    ) {
        flushText()
        open.append(MarkupElement(name: elementName.native, attributes: attributeDict))
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        flushText()
        guard let element = open.popLast() else { return }

        if open.isEmpty {
            root = element
        } else {
            open[open.count - 1].children.append(.element(element))
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        append(.cdata(String(decoding: CDATABlock, as: UTF8.self)))
    }

    func parser(_ parser: XMLParser, foundComment comment: String) {
        append(.comment(comment.native))
    }

    func parser(_ parser: XMLParser, foundProcessingInstructionWithTarget target: String, data: String?) {
        append(.processingInstruction(target: target.native, data: data?.native))
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: any Error) {
        error = parseError
    }
}

extension String {
    /// A copy in Swift's own storage; one bridged from Foundation is slow to read and write.
    fileprivate var native: String {
        var copy = self
        copy.makeContiguousUTF8()
        return copy
    }
}
