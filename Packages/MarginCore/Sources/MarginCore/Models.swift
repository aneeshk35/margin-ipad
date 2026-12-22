import Foundation

/// A range of UTF-16 units, so it converts directly to the NSRange that speech and text views use.
public struct TextSpan: Codable, Hashable, Sendable {
    public var location: Int
    public var length: Int
    public init(location: Int, length: Int) { self.location = location; self.length = length }
    public init(_ r: NSRange) { self.init(location: r.location, length: r.length) }
    public var end: Int { location + length }
    public var nsRange: NSRange { NSRange(location: location, length: length) }
    public func contains(_ offset: Int) -> Bool { offset >= location && offset < end }
    public func intersects(_ o: TextSpan) -> Bool { location < o.end && o.location < end }
    public func union(_ o: TextSpan) -> TextSpan {
        let start = min(location, o.location)
        return TextSpan(location: start, length: max(end, o.end) - start)
    }
}

public struct Paragraph: Codable, Hashable, Sendable {
    public var text: String
    public var isHeading: Bool
    /// 1-based page in the original file, when there is one. Needed for citing.
    public var page: Int?
    public init(_ text: String, isHeading: Bool = false, page: Int? = nil) {
        self.text = text; self.isHeading = isHeading; self.page = page
    }
}

/// Why a passage was marked. Four is few enough to remember by name when speaking.
public enum MarkKind: String, Codable, CaseIterable, Sendable {
    case key, evidence, question, disagree
    public var label: String {
        switch self {
        case .key: "Main point"
        case .evidence: "Evidence"
        case .question: "Question"
        case .disagree: "Disagree"
        }
    }
}

public struct Annotation: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var span: TextSpan
    public var kind: MarkKind
    public var note: String?
    public var createdAt: Date
    public init(id: UUID = UUID(), span: TextSpan, kind: MarkKind = .key, note: String? = nil, createdAt: Date = Date()) {
        self.id = id; self.span = span; self.kind = kind; self.note = note; self.createdAt = createdAt
    }
}

public enum SourceKind: String, Codable, Sendable { case web, pdf, scan, word, text }

public struct Reading: Codable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var kind: SourceKind
    public var sourceURL: String?
    public var addedAt: Date
    public var paragraphs: [Paragraph]
    public var annotations: [Annotation]
    /// Index of the sentence to resume from.
    public var position: Int
    /// 0...1, stored so the library doesn't have to segment every document.
    public var progress: Double

    public init(id: UUID = UUID(), title: String, kind: SourceKind, sourceURL: String? = nil,
                addedAt: Date = Date(), paragraphs: [Paragraph], annotations: [Annotation] = [],
                position: Int = 0, progress: Double = 0) {
        self.id = id; self.title = title; self.kind = kind; self.sourceURL = sourceURL
        self.addedAt = addedAt; self.paragraphs = paragraphs; self.annotations = annotations
        self.position = position; self.progress = progress
    }
}

public struct Sentence: Hashable, Sendable {
    public let index: Int
    public let span: TextSpan
    public let paragraph: Int
    public let text: String
}
