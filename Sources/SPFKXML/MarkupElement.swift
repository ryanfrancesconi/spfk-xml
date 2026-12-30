// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

/// An XML element as a value. Edits that add or remove a child element keep the layout around it.
public struct MarkupElement: Sendable, Equatable {
    /// The qualified name as written, prefix included.
    public var name: String
    public var attributes: [String: String]

    /// Every node in document order, whitespace and comments included. ``elements`` is the child
    /// elements alone.
    public var children: [MarkupNode]

    public init(name: String, attributes: [String: String] = [:], children: [MarkupNode] = []) {
        self.name = name
        self.attributes = attributes
        self.children = children
    }

    public init(name: String, attributes: [String: String] = [:], text: String?) {
        self.init(name: name, attributes: attributes)
        self.text = text
    }
}

// MARK: - Reading

extension MarkupElement {
    /// The element's own text and CDATA, joined and untrimmed; nil when there is none.
    ///
    /// Setting a different value replaces those nodes with one text node and keeps comments and child
    /// elements. Setting the value it already has changes nothing, so a CDATA section stays one.
    public var text: String? {
        get {
            var joined = ""
            for child in children {
                if let characters = child.characters { joined += characters }
            }
            return joined.isEmpty ? nil : joined
        }
        set {
            let newText = newValue?.isEmpty == true ? nil : newValue
            guard newText != text else { return }

            let index = children.firstIndex { $0.characters != nil } ?? children.endIndex
            children.removeAll { $0.characters != nil }

            if let newText {
                children.insert(.text(newText), at: index)
            }
        }
    }

    /// ``text`` without whitespace at its ends: empty, not nil, when it is whitespace alone.
    public var trimmedText: String? {
        text?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var elements: [MarkupElement] {
        children.compactMap {
            if case let .element(element) = $0 { element } else { nil }
        }
    }

    public var hasElements: Bool {
        children.contains(where: \.isElement)
    }

    /// The first child element with this name.
    public func first(_ name: String) -> MarkupElement? {
        for case let .element(element) in children where element.name == name {
            return element
        }
        return nil
    }

    public func elements(named name: String) -> [MarkupElement] {
        elements.filter { $0.name == name }
    }

    /// The positions in ``children`` of the child elements with this name.
    public func indices(named name: String) -> [Int] {
        children.indices.filter {
            if case let .element(element) = children[$0] { element.name == name } else { false }
        }
    }

    /// Elements with this name at any depth below this one, each before its own descendants.
    public func descendants(named name: String) -> [MarkupElement] {
        elements.flatMap { ($0.name == name ? [$0] : []) + $0.descendants(named: name) }
    }

    /// The element's content without its form, for comparing documents: comments, processing
    /// instructions and whitespace-only text dropped, CDATA as text.
    public var canonical: MarkupElement {
        var nodes: [MarkupNode] = []
        var run = ""

        func endRun() {
            if !run.isXMLWhitespace { nodes.append(.text(run)) }
            run = ""
        }

        for child in children {
            switch child {
            case let .element(element):
                endRun()
                nodes.append(.element(element.canonical))
            case let .text(string), let .cdata(string):
                run += string
            case .comment, .processingInstruction:
                break
            }
        }

        endRun()
        return MarkupElement(name: name, attributes: attributes, children: nodes)
    }
}
