// Copyright Ryan Francesconi. All Rights Reserved.

import Foundation
import SPFKTesting
import Testing

@testable import SPFKXML

/// Reading a document and writing it back.
@Suite
struct MarkupDocumentTests {
    /// One of everything that is kept, with no attribute out of name order.
    private let everything = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!-- before -->
    <?style href="a.css"?>
    <root a="1" b="x &amp; &quot;y&quot;&#10;z">
      <!-- Tom & Jerry -->
      <plain>5 &lt; 6 &amp;&#13; é 🎧</plain>

        <wide> padded </wide>
      <data><![CDATA[a < b & c]]></data>
      <?target some data?>
      <mixed>one <b>two</b> three<!-- four --> five</mixed>
      <empty/>
    </root>
    <!-- after -->
    """

    @Test func aDocumentIsWrittenAsItWasRead() throws {
        let serialized = try MarkupDocument(xml: everything).serialized

        #expect(serialized == everything)
        #expect(try XMLTree(serialized) == XMLTree(everything))
    }

    @Test func nodesOutsideTheRootAreKeptInPlace() throws {
        let document = try MarkupDocument(xml: everything)

        #expect(document.prolog == [.comment(" before "), .processingInstruction(target: "style", data: #"href="a.css""#)])
        #expect(document.epilog == [.comment(" after ")])
    }

    // MARK: - Declaration

    @Test func aDocumentWithoutADeclarationGetsNone() throws {
        #expect(try MarkupDocument(xml: "<a>\n<b/></a>").serialized == "<a>\n<b/></a>")
    }

    @Test func aDocumentCreatedHereIsDeclaredAndIndentedWithTabs() {
        var document = MarkupDocument(root: MarkupElement(name: "A"))
        document.root.updateOrAdd("B") { $0.append(MarkupElement(name: "C", text: "1")) }

        #expect(document.serialized == """
        <?xml version="1.0" encoding="utf-8" standalone="no"?>
        <A>
        \t<B>
        \t\t<C>1</C>
        \t</B>
        </A>
        """)
    }

    /// The text is already decoded, so the encoding its declaration names no longer applies.
    @Test(arguments: ["UTF-16", "ISO-8859-1", "us-ascii"])
    func aDeclarationNamingAnotherEncodingIsReadAndWrittenAsUTF8(encoding: String) throws {
        let document = try MarkupDocument(xml: "<?xml version='1.0' encoding='\(encoding)' standalone='yes'?><a>é</a>")

        #expect(document.root.text == "é")
        #expect(document.serialized == "<?xml version='1.0' encoding='UTF-8' standalone='yes'?>\n<a>é</a>")
    }

    @Test func aByteOrderMarkBeforeTheDeclarationIsSkipped() throws {
        let document = try MarkupDocument(xml: "\u{FEFF}<?xml version=\"1.0\" encoding=\"UTF-16\"?><a>é</a>")

        #expect(document.root.text == "é")
        #expect(document.declaration == "<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
    }

    // MARK: - Failures

    @Test(arguments: [
        "", " ", "<a>", "<a></b>", "<a/><b/>", "<a>\u{1}</a>", "<a>b & c</a>", "<a>&nbsp;</a>", "<a/>\0\0",
        " <?xml version=\"1.0\"?><a/>", "<?xml encoding=\"UTF-8\"?><a/>", "<?xml version=\"1.0\" other=\"1\"?><a/>",
    ])
    func malformedTextIsRefusedWithTheParsersError(xml: String) throws {
        let error = try #require(throws: (any Error).self) { try MarkupDocument(xml: xml) }
        #expect((error as NSError).domain == XMLParser.errorDomain)
    }

    /// The declaration is taken off before the parser runs, which must not move the position: the one
    /// just past the undeclared entity.
    @Test(arguments: [
        ("<?xml version=\"1.0\"?><a>&bad;</a>", 1, 30),
        ("<?xml version=\"1.0\"\n?>\n<a>\n &bad;</a>", 4, 7),
    ])
    func anErrorKeepsItsLineAndColumn(xml: String, line: Int, column: Int) throws {
        let error = try #require(throws: (any Error).self) { try MarkupDocument(xml: xml) } as NSError

        #expect(error.userInfo["NSXMLParserErrorLineNumber"] as? Int == line)
        #expect(error.userInfo["NSXMLParserErrorColumn"] as? Int == column)
    }

    // MARK: - Stray ampersands

    @Test func aStrayAmpersandIsReadAsTextOnlyWhenAsked() throws {
        let xml = "<a><b>R&B &amp; &#38; x</b><!-- c & d --><c><![CDATA[e & f]]></c></a>"
        #expect(throws: (any Error).self) { try MarkupDocument(xml: xml) }

        let root = try MarkupDocument(xml: xml, escapesStrayAmpersands: true).root

        #expect(root.first("b")?.text == "R&B & & x")
        #expect(root.children[1] == .comment(" c & d "))
        #expect(root.first("c")?.children == [.cdata("e & f")])
    }

    @Test func aDocumentStillMalformedOnceEscapedThrowsTheFirstError() throws {
        let xml = "<a>\n<b>R&B</b>\n\n</c>"
        let plain = try #require(throws: (any Error).self) { try MarkupDocument(xml: xml) } as NSError
        let escaping = try #require(throws: (any Error).self) {
            try MarkupDocument(xml: xml, escapesStrayAmpersands: true)
        } as NSError

        #expect(escaping == plain)
    }

    // MARK: - Escaping

    @Test func textEscapesOnlyWhatAParserWouldChange() {
        let element = MarkupElement(name: "a", text: "& < > ' \" \t \n \r \u{0}\u{8}\u{1F}.")
        #expect(element.serialized == "<a>&amp; &lt; &gt; ' \" \t \n &#13; .</a>")
    }

    @Test func attributesAreSortedAndEscapeLineBreaksAndTabs() {
        let element = MarkupElement(name: "a", attributes: ["z": "1", "b": "& < > ' \" \t \n \r \u{1}."])
        #expect(element.serialized == "<a b=\"&amp; &lt; &gt; ' &quot; &#9; &#10; &#13; .\" z=\"1\"/>")
    }

    /// Content that would end its own node early still reads back as a document.
    @Test func contentHoldingItsOwnEndMarkerStaysInsideItsNode() throws {
        let element = MarkupElement(name: "a", children: [
            .cdata("x]]>y"), .comment("--b--"), .processingInstruction(target: "t", data: "c?>d"),
        ])
        let read = try MarkupDocument(xml: element.serialized).root

        #expect(read.text == "x]]>y")
        #expect(!read.hasElements)
        #expect(read.children.contains(.processingInstruction(target: "t", data: "c? >d")))
    }

    // MARK: - Pretty printing

    @Test func prettyPrintedIndentsAndKeepsContent() throws {
        let xml = "<a><!-- c --><b><c>  x </c>\n\n   <d> </d></b>  <m>one <i>two</i>\n three</m><e><![CDATA[ f ]]></e></a><?p q?>"
        let pretty = try MarkupDocument(xml: xml).prettyPrinted

        #expect(pretty == """
        <a>
        \t<!-- c -->
        \t<b>
        \t\t<c>  x </c>
        \t\t<d> </d>
        \t</b>
        \t<m>one <i>two</i>
         three</m>
        \t<e><![CDATA[ f ]]></e>
        </a>
        <?p q?>
        """)
        #expect(try MarkupDocument(xml: pretty).prettyPrinted == pretty)
    }
}
