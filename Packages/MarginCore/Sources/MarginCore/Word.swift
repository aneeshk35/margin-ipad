#if canImport(Compression)
import Compression
#endif
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Just enough ZIP and WordprocessingML to read a .docx without a dependency.
public enum WordReader {
    public enum Failure: Error { case notWord }

    public static func paragraphs(from data: Data) throws -> [Paragraph] {
        guard let xml = entry("word/document.xml", in: [UInt8](data)) else { throw Failure.notWord }
        let handler = Handler()
        let parser = XMLParser(data: xml)
        parser.delegate = handler
        guard parser.parse() else { throw Failure.notWord }
        return handler.out
    }

    static func entry(_ name: String, in b: [UInt8]) -> Data? {
        func u16(_ i: Int) -> Int { i >= 0 && i + 1 < b.count ? Int(b[i]) | Int(b[i + 1]) << 8 : 0 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        guard b.count > 22 else { return nil }
        var e = b.count - 22
        while e >= 0, u32(e) != 0x0605_4b50 { e -= 1 }
        guard e >= 0 else { return nil }
        var p = u32(e + 16)
        for _ in 0..<u16(e + 10) {
            guard u32(p) == 0x0201_4b50, p + 46 + u16(p + 28) <= b.count else { return nil }
            let nameLength = u16(p + 28)
            if String(decoding: b[(p + 46)..<(p + 46 + nameLength)], as: UTF8.self) == name {
                let method = u16(p + 10), packed = u32(p + 20), size = u32(p + 24), local = u32(p + 42)
                let start = local + 30 + u16(local + 26) + u16(local + 28)
                // The size comes from the file, so cap it before allocating.
                guard start + packed <= b.count, size > 0, size < 100_000_000 else { return nil }
                let body = Array(b[start..<(start + packed)])
                if method == 0 { return Data(body) }
                guard method == 8 else { return nil }
                #if canImport(Compression)
                var out = [UInt8](repeating: 0, count: size)
                let n = compression_decode_buffer(&out, size, body, body.count, nil, COMPRESSION_ZLIB)
                return n == size ? Data(out) : nil
                #else
                return nil
                #endif
            }
            p += 46 + nameLength + u16(p + 30) + u16(p + 32)
        }
        return nil
    }

    private final class Handler: NSObject, XMLParserDelegate {
        var out: [Paragraph] = []
        private var text = "", inText = false, heading = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            switch name {
            case "w:p": text = ""; heading = false
            case "w:t": inText = true
            case "w:tab", "w:br": text += " "
            case "w:pStyle":
                let v = (attributes["w:val"] ?? "").lowercased()
                heading = v.hasPrefix("heading") || v == "title"
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { if inText { text += s } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "w:t" { inText = false }
            if name == "w:p" {
                let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { out.append(Paragraph(t, isHeading: heading)) }
                text = ""
            }
        }
    }
}
