// Copyright Ryan Francesconi. All Rights Reserved. Revision History at https://github.com/ryanfrancesconi/spfk-xml

import Foundation

extension MarkupElement {
    /// Adds a child element after the last child, indented as the element before it is.
    public mutating func append(_ element: MarkupElement) {
        guard let last = children.lastIndex(where: { !$0.isWhitespace }) else {
            children = [.element(element)]
            return
        }

        let sibling = children.lastIndex(where: \.isElement) ?? last
        var added: [MarkupNode] = [.element(element)]

        if sibling > 0, case let .text(space) = children[sibling - 1], space.isXMLWhitespace {
            if let indentation = children[sibling - 1].indentation {
                var element = element
                element.layOut(at: indentation, unit: indentationUnit(from: indentation))
                added = [.text("\n" + indentation), .element(element)]
            } else {
                added.insert(.text(space), at: 0)
            }
        }

        children.insert(contentsOf: added, at: last + 1)
    }

    /// Edits the first child element with this name; false when there is none.
    @discardableResult
    public mutating func updateFirst(_ name: String, _ body: (inout MarkupElement) throws -> Void) rethrows -> Bool {
        let index = children.firstIndex {
            if case let .element(element) = $0 { element.name == name } else { false }
        }

        guard let index else { return false }
        try updateChild(at: index, body)
        return true
    }

    /// Edits the first child element with this name, appending one when there is none.
    public mutating func updateOrAdd(_ name: String, _ body: (inout MarkupElement) throws -> Void) rethrows {
        guard try !updateFirst(name, body) else { return }

        var element = MarkupElement(name: name)
        try body(&element)
        append(element)
    }

    /// Removes every child element with this name, each with the whitespace before it.
    public mutating func removeAll(named name: String) {
        for index in indices(named: name).reversed() {
            removeChild(at: index)
        }
    }
}

// MARK: - Index paths

extension MarkupElement {
    /// The element at a path of positions in ``children``, one per level; an empty path is this
    /// element. A path that names no element is a programming error, as an array index is.
    ///
    /// ``append(_:)`` leaves every path to an existing element valid. A removal does not: remove last,
    /// through ``remove(at:)``. Assigning places the element exactly as given; ``update(at:_:)``
    /// indents what it adds.
    public subscript(path: IndexPath) -> MarkupElement {
        get {
            path.reduce(self) { $0.element(at: $1) }
        }
        set {
            guard let index = path.first else {
                self = newValue
                return
            }

            modifyChild(at: index) { $0[path.dropFirst()] = newValue }
        }
    }

    public mutating func update(at path: IndexPath, _ body: (inout MarkupElement) throws -> Void) rethrows {
        guard let index = path.first else {
            try body(&self)
            return
        }

        try updateChild(at: index) { try $0.update(at: path.dropFirst(), body) }
    }

    /// Removes the elements at `paths`, each with the whitespace before it. Every path is one resolved
    /// before the call: they are applied in reverse document order, and one may contain another.
    public mutating func remove(at paths: [IndexPath]) {
        for path in Set(paths).sorted(by: >) {
            guard let index = path.last else { preconditionFailure("An element can't remove itself") }
            update(at: path.dropLast()) { $0.removeChild(at: index) }
        }
    }
}

// MARK: - Children

extension MarkupElement {
    private func element(at index: Int) -> MarkupElement {
        guard case let .element(element) = children[index] else {
            preconditionFailure("No element at \(index) in \(name)")
        }
        return element
    }

    /// The child is moved out while `body` runs, so editing it does not copy its content.
    private mutating func modifyChild(at index: Int, _ body: (inout MarkupElement) throws -> Void) rethrows {
        var element = element(at: index)
        children[index] = .text("")
        defer { children[index] = .element(element) }
        try body(&element)
    }

    /// Edits a child and indents it if the edit gave it its first elements or other content.
    private mutating func updateChild(at index: Int, _ body: (inout MarkupElement) throws -> Void) rethrows {
        let indentation = index > 0 ? children[index - 1].indentation : nil
        let unit = indentation.map(indentationUnit(from:))

        try modifyChild(at: index) { element in
            let hadElements = element.hasElements
            let closing = element.closingIndentation

            try body(&element)

            if let indentation, let unit, !hadElements || element.closingIndentation != closing {
                element.layOut(at: indentation, unit: unit)
            }
        }
    }

    private mutating func removeChild(at index: Int) {
        guard children[index].isElement else {
            preconditionFailure("No element at \(index) in \(name)")
        }

        children.remove(at: index)

        if index > 0, children[index - 1].isWhitespace {
            children.remove(at: index - 1)
        } else if index > 0, index < children.endIndex,
                  case let .text(before) = children[index - 1], case let .text(after) = children[index]
        {
            children.replaceSubrange(index - 1 ... index, with: [.text(before + after)])
        }

        if children.allSatisfy(\.isWhitespace) {
            children = []
        }
    }
}
