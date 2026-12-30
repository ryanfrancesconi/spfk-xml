// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import Testing

@testable import SPFKXML

/// Reading an element and editing it in place.
@Suite
struct MarkupElementTests {
    private func root(_ xml: String) throws -> MarkupElement {
        try MarkupDocument(xml: xml).root
    }

    /// The path of the first element with each name, one level per name.
    private func path(_ names: String..., in root: MarkupElement) throws -> IndexPath {
        var element = root
        var path = IndexPath()

        for name in names {
            let index = try #require(element.indices(named: name).first)
            path.append(index)
            element = element[[index]]
        }
        return path
    }

    // MARK: - Text

    @Test func textJoinsTextAndCDATAAroundOtherNodes() throws {
        #expect(try root("<a>one<!-- x --><![CDATA[ <two>]]><b>no</b> three</a>").text == "one <two> three")
        #expect(try root("<a></a>").text == nil)
        #expect(try root("<a> </a>").text == " ")
        #expect(try root("<a>\n x \n</a>").trimmedText == "x")
        #expect(try root("<a> </a>").trimmedText == "")
    }

    @Test func settingTextKeepsCommentsAndElements() throws {
        var element = try root("<a><!-- x -->one<b/><![CDATA[two]]></a>")
        element.text = "new"
        #expect(element.serialized == "<a><!-- x -->new<b/></a>")

        element.text = nil
        #expect(element.serialized == "<a><!-- x --><b/></a>")
    }

    /// A caller applies every field it holds, changed or not.
    @Test func settingTheSameTextKeepsACDATASection() throws {
        var element = try root("<a><![CDATA[one]]></a>")
        element.text = "one"
        #expect(element.children == [.cdata("one")])
    }

    // MARK: - Canonical form

    @Test func canonicalFormIgnoresLayoutCommentsAndCDATA() throws {
        let plain = try root("<a x=\"1\"><b>one &lt;two</b><c/></a>")
        let dressed = try root("<a x=\"1\">\n\t<!-- n --><b>one <!-- m --><![CDATA[<two]]></b>\n\t<?p q?><c> </c>\n</a>")

        #expect(dressed.canonical == plain.canonical)
        #expect(try root("<a x=\"1\"><b>one &lt;two </b><c/></a>").canonical != plain.canonical)
        #expect(try root("<a x=\"2\"><b>one &lt;two</b><c/></a>").canonical != plain.canonical)
    }

    // MARK: - Adding

    /// Four spaces, a comment, a blank line and a CDATA section: none of it is what we would write.
    private let indented = """
    <a>
        <!-- first -->
        <b><![CDATA[1]]></b>

        <c>
            <d>2</d>
        </c>
        <e/>
        <!-- last -->
    </a>
    """

    @Test func anEditLeavesTheRestOfTheDocumentAsItWas() throws {
        var element = try root(indented)
        element.updateFirst("c") { $0.updateFirst("d") { $0.text = "3" } }
        #expect(element.serialized == indented.replacingOccurrences(of: ">2<", with: ">3<"))
    }

    @Test func anAddedElementIsIndentedAsItsSibling() throws {
        var element = try root(indented)
        element.updateOrAdd("f") { $0.append(MarkupElement(name: "g", text: "4")) }

        #expect(element.serialized == indented.replacingOccurrences(of: "<!-- last -->", with: """
        <!-- last -->
            <f>
                <g>4</g>
            </f>
        """))
    }

    @Test func theFirstElementOfAnEmptyOneIsIndentedByItsPlace() throws {
        for empty in ["<e/>", "<e>\n    </e>"] {
            var element = try root(indented.replacingOccurrences(of: "<e/>", with: empty))
            let e = try path("e", in: element)
            element.update(at: e) { $0.append(MarkupElement(name: "g", text: "4")) }

            #expect(element.serialized == indented.replacingOccurrences(of: "<e/>", with: """
            <e>
                    <g>4</g>
                </e>
            """))
        }
    }

    @Test func aCompactDocumentStaysCompact() throws {
        var element = try root("<a><b/><c>1</c></a>")
        element.updateOrAdd("d") { $0.append(MarkupElement(name: "e")) }
        element.updateFirst("b") { $0.append(MarkupElement(name: "f")) }

        #expect(element.serialized == "<a><b><f/></b><c>1</c><d><e/></d></a>")
    }

    /// An element read at one depth and added at another moves with its own content.
    @Test func anElementFromAnotherDocumentIsShiftedToItsPlace() throws {
        let lifted = try root("<x>\n\t<y>\n\t\t<z>1\n\t2</z>\n\t</y>\n</x>")
        var element = try root("<a>\n  <b/>\n</a>")
        element.append(lifted)

        #expect(element.serialized == "<a>\n  <b/>\n  <x>\n  \t<y>\n  \t\t<z>1\n\t2</z>\n  \t</y>\n  </x>\n</a>")
    }

    @Test func anElementLiftedOutAndPutBackGainsNoWhitespace() throws {
        var element = try root(indented)
        let c = try path("c", in: element)
        let lifted = try root(element[c].serialized)

        element[c] = lifted
        #expect(element.serialized == indented)

        element.updateFirst("c") { $0 = lifted }
        #expect(element.serialized == indented)
    }

    // MARK: - Removing

    @Test func aRemovedElementTakesItsLeadingWhitespace() throws {
        var element = try root("<a>\n\t<b/>\n\n\t<c/>\n\t<b/>\n\t<d/>\n</a>")
        element.removeAll(named: "b")
        #expect(element.serialized == "<a>\n\n\t<c/>\n\t<d/>\n</a>")

        element.removeAll(named: "c")
        element.removeAll(named: "d")
        #expect(element.serialized == "<a/>")
        #expect(element.text == nil)
    }

    @Test func removingFromMixedTextKeepsTheText() throws {
        var element = try root("<a>one <b/> two</a>")
        element.removeAll(named: "b")
        #expect(element.children == [.text("one  two")])
    }

    /// Paths are resolved first and applied together: siblings, a repeat, and one inside another.
    @Test func removalsDoNotMoveEachOthersPaths() throws {
        let xml = "<a>\n\t<b/>\n\t<c>\n\t\t<d/>\n\t\t<e/>\n\t</c>\n\t<f/>\n\t<g/>\n</a>"
        var element = try root(xml)
        let paths = try [
            path("b", in: element), path("c", in: element), path("f", in: element),
            path("c", "d", in: element), path("b", in: element),
        ]

        element.remove(at: paths)
        #expect(element.serialized == "<a>\n\t<g/>\n</a>")
    }

    @Test func anAdditionLeavesResolvedPathsValid() throws {
        var element = try root(indented)
        let d = try path("c", "d", in: element)
        let b = try path("b", in: element)

        element.updateFirst("c") { $0.append(MarkupElement(name: "new")) }
        element.append(MarkupElement(name: "new"))

        #expect(element[d].text == "2")
        #expect(element[b].text == "1")

        element.remove(at: [b, d])
        #expect(element.first("b") == nil)
        #expect(element.first("c")?.elements.map(\.name) == ["new"])
    }
}
