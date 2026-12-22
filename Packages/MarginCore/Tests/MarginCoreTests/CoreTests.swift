import XCTest
@testable import MarginCore

final class CoreTests: XCTestCase {
    let map = TextMap(paragraphs: [
        Paragraph("Work Before Clocks", isHeading: true, page: 1),
        Paragraph("Farm work followed the sun. Factories needed everyone at once. Smith et al. showed that bells came first.", page: 1),
        Paragraph("Owners fined workers who arrived late. Some workers smashed the clocks.", page: 2),
    ])

    func testSentencesKeepOffsetsAndAbbreviations() {
        XCTAssertEqual(map.sentences.count, 6)
        XCTAssertEqual(map.sentences[3].text, "Smith et al. showed that bells came first.")
        for s in map.sentences { XCTAssertEqual(map.string(in: s.span), s.text) }
        XCTAssertEqual(map.sentenceIndex(at: map.sentences[4].span.location + 3), 4)
        XCTAssertEqual(map.page(at: map.sentences[5].span.location), 2)
    }

    func testCommands() {
        let cases: [(String, VoiceCommand?)] = [
            ("Hey, highlight this.", .highlight(.current, .key)),
            ("highlight that as evidence", .highlight(.current, .evidence)),
            ("Can you highlight the last two sentences", .highlight(.previous(2), .key)),
            ("highlight this paragraph", .highlight(.paragraph, .key)),
            ("hey highlight the part about factory bells", .highlight(.about("factory bells"), .key)),
            ("that's important", .highlight(.current, .key)),
            ("this is confusing", .highlight(.current, .question)),
            ("Note that this could be my thesis", .note("this could be my thesis")),
            ("undo", .removeLast), ("no, the one before", .moveLastBack),
            ("make that evidence", .recolorLast(.evidence)),
            ("I zoned out", .zonedOut), ("go back two sentences", .back(2)), ("skip", .forward(1)),
            ("keep going", .play), ("stop", .pause), ("slow down", .slower),
            ("what does mercantilism mean", .define("mercantilism")),
            ("what does that mean", .explain), ("summarize", .summarize),
            ("hey who was the author arguing against", .ask("who was the author arguing against")),
            ("mumble highlight this", .highlight(.current, .key)),
            // Ordinary talk in the room must do nothing.
            ("did you save me some pizza", nil), ("stop by the store later", nil),
            ("read the room", nil), ("mark is coming over", nil), ("", nil), ("hey", nil),
        ]
        for (said, want) in cases { XCTAssertEqual(CommandParser.parse(said), want, said) }
    }

    func testEchoIsIgnoredButCommandsSurvive() {
        let said = "In this chapter we highlight this problem of factory discipline and its costs."
        XCTAssertNil(CommandParser.parse(EchoGuard.strip("we highlight this problem of factory", recentlySpoken: said)))
        XCTAssertNil(CommandParser.parse(EchoGuard.strip("highlight this", recentlySpoken: said)))
        XCTAssertEqual(CommandParser.parse(EchoGuard.strip("of factory discipline hey highlight that", recentlySpoken: said)), .highlight(.current, .key))
    }

    func testHighlightTargetsWhatWasHeard() {
        var t = ReadingTimeline()
        t.began(sentence: 4, at: 10); t.began(sentence: 5, at: 15)
        XCTAssertEqual(t.target(at: 14), 4)
        XCTAssertEqual(t.target(at: 15.5), 4, "a new sentence only just began")
        XCTAssertEqual(t.target(at: 17), 5)
        t.began(sentence: 20, at: 18)
        XCTAssertEqual(t.target(at: 18.2), 20, "never reaches back across a jump")
    }

    func testCitationsAreSkippedAndMapBack() {
        let src = "Bells ruled the day (Thompson, 1967, p. 60) and night [4, 5]. War began (1914)."
        let s = SpokenText(src)
        XCTAssertEqual(s.text, "Bells ruled the day and night. War began (1914).")
        let r = (s.text as NSString).range(of: "night")
        XCTAssertEqual((src as NSString).substring(with: s.sourceRange(for: r)!), "night")
        XCTAssertEqual(SpokenText(src, skipCitations: false).text, src)
    }

    func testFindPassage() {
        XCTAssertEqual(PassageFinder.find("smashing clocks", in: map, near: 1), 5)
        XCTAssertEqual(PassageFinder.find("the sun", in: map, near: 5), 1)
        XCTAssertNil(PassageFinder.find("quantum physics", in: map, near: 1))
        XCTAssertEqual(PassageFinder.keySentences(in: map.sentences, count: 2).count, 2)
    }

    func testPageCleanup() {
        func page(_ n: Int, _ body: String) -> String { "Journal of Labor History\n\(body)\n\(n)" }
        let out = PageCleaner.paragraphs(fromPages: [
            page(1, "The factory changed how people under-\nstood time, because every single worker\nhad to arrive together and"),
            page(2, "leave together at the end of the long day.\nThis was new to almost everyone there."),
            page(3, "Nobody liked it very much at all, they said."),
        ])
        let all = out.map(\.text).joined(separator: " ")
        XCTAssertFalse(all.contains("Journal"))
        XCTAssertTrue(all.contains("understood time"))
        XCTAssertTrue(all.contains("arrive together and leave together"))
        XCTAssertEqual(out.last?.page, 3)
    }

    func testWordFile() throws {
        let xml = "<w:document xmlns:w=\"x\"><w:body><w:p><w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr><w:r><w:t>Title</w:t></w:r></w:p><w:p><w:r><w:t>Tom &amp; </w:t></w:r><w:r><w:t>Jerry.</w:t></w:r></w:p></w:body></w:document>"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("word"), withIntermediateDirectories: true)
        try (xml + String(repeating: " ", count: 500)).write(to: dir.appendingPathComponent("word/document.xml"), atomically: true, encoding: .utf8)
        #if os(macOS)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.currentDirectoryURL = dir
        zip.arguments = ["-q", "-r", "a.docx", "word"]
        try zip.run(); zip.waitUntilExit()
        let out = try WordReader.paragraphs(from: Data(contentsOf: dir.appendingPathComponent("a.docx")))
        XCTAssertEqual(out, [Paragraph("Title", isHeading: true), Paragraph("Tom & Jerry.")])
        #endif
        XCTAssertThrowsError(try WordReader.paragraphs(from: Data("not a zip file, just some text".utf8)))
    }

    /// An uncompressed .docx, so this runs on any platform.
    func testStoredWordFile() throws {
        let data = Data(base64Encoded: "UEsDBBQAAAAAABFbll0rhCYSBAAAAAQAAAATAAAAW0NvbnRlbnRfVHlwZXNdLnhtbDx4Lz5QSwMEFAAAAAAAEVuWXdygEDW8AAAAvAAAABEAAAB3b3JkL2RvY3VtZW50LnhtbDx3OmRvY3VtZW50IHhtbG5zOnc9IngiPjx3OnA+PHc6cFByPjx3OnBTdHlsZSB3OnZhbD0iVGl0bGUiLz48L3c6cFByPjx3OnI+PHc6dD5DbG9ja3M8L3c6dD48L3c6cj48L3c6cD48dzpwPjx3OnI+PHc6dD5CZWxscyA8L3c6dD48L3c6cj48dzpyPjx3OnQ+Y2FtZSBmaXJzdC48L3c6dD48L3c6cj48L3c6cD48L3c6ZG9jdW1lbnQ+UEsBAhQAFAAAAAAAEVuWXSuEJhIEAAAABAAAABMAAAAAAAAAAAAAAIABAAAAAFtDb250ZW50X1R5cGVzXS54bWxQSwECFAAUAAAAAAARW5Zd3KAQNbwAAAC8AAAAEQAAAAAAAAAAAAAAgAE1AAAAd29yZC9kb2N1bWVudC54bWxQSwUGAAAAAAIAAgCAAAAAIAEAAAAA")!
        XCTAssertEqual(try WordReader.paragraphs(from: data), [Paragraph("Clocks", isHeading: true), Paragraph("Bells came first.")])
        XCTAssertThrowsError(try WordReader.paragraphs(from: data.dropLast(60)))
    }

    func testSettleGivesNotesRoom() {
        XCTAssertGreaterThan(CommandParser.settleDelay(for: "note that this"), CommandParser.settleDelay(for: "highlight this"))
    }

    func testExport() {
        var r = Reading(title: "Clocks", kind: .pdf, paragraphs: map.paragraphs)
        r.annotations = [Annotation(span: map.sentences[4].span, kind: .evidence, note: "use in intro")]
        let md = NotesExport.markdown(for: r, map: map)
        XCTAssertTrue(md.contains("## Evidence\n\n> Owners fined workers who arrived late. (p. 2)\n\nMy note: use in intro"), md)
    }
}
