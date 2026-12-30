// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

extension MarkupElement {
    static let defaultIndentationUnit = "\t"

    /// The indentation of the end tag, nil when it does not start its line.
    var closingIndentation: String? {
        children.last?.indentation
    }

    /// Whether whitespace here may be content: the element holds other text beside it.
    private var holdsText: Bool {
        children.contains { $0.characters != nil && !$0.isWhitespace }
    }

    /// What one level adds here, given a child's indentation.
    func indentationUnit(from childIndentation: String) -> String {
        guard let closing = closingIndentation, childIndentation != closing, childIndentation.hasPrefix(closing) else {
            return Self.defaultIndentationUnit
        }
        return String(childIndentation.dropFirst(closing.count))
    }

    /// Fits an element built or read elsewhere to its place: one without whitespace between its
    /// elements is indented, and one that has it is shifted to `indentation`.
    mutating func layOut(at indentation: String, unit: String) {
        guard hasElements, !holdsText else { return }

        if !children.contains(where: \.isWhitespace) {
            indentChildren(at: indentation, unit: unit) { $0.layOut(at: $1, unit: unit) }
        } else if let closing = closingIndentation, closing != indentation {
            shift(from: "\n" + closing, to: "\n" + indentation)
        }
    }

    /// This element with its layout replaced. One that holds text keeps its content as it is.
    func reindented(at indentation: String = "", unit: String = defaultIndentationUnit) -> MarkupElement {
        guard !holdsText, children.contains(where: { !$0.isWhitespace }) else { return self }

        var element = self
        element.children.removeAll(where: \.isWhitespace)
        element.indentChildren(at: indentation, unit: unit) { $0 = $0.reindented(at: $1, unit: unit) }
        return element
    }

    /// Puts each child on its own line. `body` is given each child element and its indentation.
    private mutating func indentChildren(at indentation: String, unit: String, _ body: (inout MarkupElement, String) -> Void) {
        let childIndentation = indentation + unit
        var nodes: [MarkupNode] = []
        nodes.reserveCapacity(children.count * 2 + 1)

        for child in children {
            nodes.append(.text("\n" + childIndentation))

            if case var .element(element) = child {
                body(&element, childIndentation)
                nodes.append(.element(element))
            } else {
                nodes.append(child)
            }
        }

        nodes.append(.text("\n" + indentation))
        children = nodes
    }

    private mutating func shift(from old: String, to new: String) {
        guard !holdsText else { return }

        for index in children.indices {
            switch children[index] {
            case let .text(string) where hasElements:
                children[index] = .text(string.replacingOccurrences(of: old, with: new, options: .literal))
            case var .element(element):
                element.shift(from: old, to: new)
                children[index] = .element(element)
            default:
                break
            }
        }
    }
}
