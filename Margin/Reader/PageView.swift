import MarginCore
import SwiftUI

/// Reads the fast-changing state on its own, so a new word doesn't redraw the toolbar and controls.
struct Page: View {
    let model: ReaderModel
    @Environment(Preferences.self) private var prefs
    var body: some View {
        PageView(model: model, style: .init(fontSize: prefs.fontSize, serif: prefs.serif, paper: prefs.paper),
                 marks: model.reading.annotations, sentence: model.sentence, word: model.word, focus: prefs.focus && model.playing)
    }
}

/// The text itself. One UITextView, so selection, Dynamic Type sizes and VoiceOver behave as people expect,
/// and only the few characters that change are restyled as each word is spoken.
struct PageView: UIViewRepresentable {
    let model: ReaderModel
    let style: Style
    let marks: [Annotation]
    let sentence: Int
    let word: TextSpan?
    let focus: Bool

    func makeCoordinator() -> Coordinator { Coordinator(model) }

    func makeUIView(context: Context) -> ReadingTextView {
        let v = ReadingTextView.make()
        context.coordinator.storage = v.textStorage
        v.isEditable = false
        v.alwaysBounceVertical = true
        v.delegate = context.coordinator
        v.accessibilityIdentifier = "page"
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped))
        tap.delegate = context.coordinator
        v.addGestureRecognizer(tap)
        context.coordinator.view = v
        return v
    }

    func updateUIView(_ v: ReadingTextView, context: Context) {
        context.coordinator.apply(style, marks: marks, sentence: sentence, word: word, focus: focus)
    }

    struct Style: Equatable { let fontSize: Double, serif: Bool, paper: Paper }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        let model: ReaderModel
        weak var view: ReadingTextView?
        /// The storage owns the layout manager, so something has to hold on to it.
        var storage: NSTextStorage?
        private var style: Style?
        private var marks: [Annotation] = []
        private var sentence = -1
        private var word: TextSpan?
        private var focus = false
        private var lastTouch = Date.distantPast

        init(_ m: ReaderModel) { model = m }

        func apply(_ style: Style, marks: [Annotation], sentence: Int, word: TextSpan?, focus: Bool) {
            guard let view else { return }
            let storage = view.textStorage
            let rebuilt = style != self.style
            if rebuilt {
                view.backgroundColor = style.paper.background
                storage.setAttributedString(base(style))
                self.style = style
            }
            let moved = sentence != self.sentence
            storage.beginEditing()
            if rebuilt || marks != self.marks || moved {
                let oldSentence = self.sentence
                self.marks = marks
                self.sentence = sentence
                if rebuilt { background(in: TextSpan(location: 0, length: storage.length)) } else {
                    if moved {
                        for i in [oldSentence, sentence] where model.map.sentences.indices.contains(i) { background(in: model.map.sentences[i].span) }
                    } else { background(in: TextSpan(location: 0, length: storage.length)) }
                }
            }
            if rebuilt || focus != self.focus || (moved && focus) {
                self.focus = focus
                let all = NSRange(location: 0, length: storage.length)
                storage.addAttribute(.foregroundColor, value: focus ? UIColor.label.withAlphaComponent(0.4) : UIColor.label, range: all)
                if focus, model.map.sentences.indices.contains(sentence) {
                    storage.addAttribute(.foregroundColor, value: UIColor.label, range: model.map.paragraphSpans[model.map.sentences[sentence].paragraph].nsRange)
                }
            }
            if rebuilt || word != self.word {
                if let old = self.word, old.end <= storage.length { storage.removeAttribute(.underlineStyle, range: old.nsRange) }
                if let word, word.end <= storage.length {
                    storage.addAttributes([.underlineStyle: NSUnderlineStyle.thick.rawValue, .underlineColor: UIColor.tintColor], range: word.nsRange)
                }
                self.word = word
            }
            storage.endEditing()
            if rebuilt { DispatchQueue.main.async { self.follow(animated: false) } }
            else if moved { follow(animated: true) }
        }

        private func base(_ s: Style) -> NSAttributedString {
            func font(_ size: Double, _ weight: UIFont.Weight) -> UIFont {
                let f = UIFont.systemFont(ofSize: size, weight: weight)
                guard s.serif, let d = f.fontDescriptor.withDesign(.serif) else { return f }
                return UIFont(descriptor: d, size: size)
            }
            let body = NSMutableParagraphStyle()
            body.lineHeightMultiple = 1.3
            body.paragraphSpacing = s.fontSize * 0.1
            let out = NSMutableAttributedString(string: model.map.text, attributes: [.font: font(s.fontSize, .regular), .foregroundColor: UIColor.label, .paragraphStyle: body])
            for (p, span) in zip(model.map.paragraphs, model.map.paragraphSpans) where p.isHeading {
                out.addAttribute(.font, value: font(s.fontSize * 1.2, .bold), range: span.nsRange)
            }
            return out
        }

        /// Marks first, then a faint band on the sentence being read where nothing is marked.
        private func background(in span: TextSpan) {
            guard let storage = view?.textStorage else { return }
            storage.removeAttribute(.backgroundColor, range: span.nsRange)
            if model.map.sentences.indices.contains(sentence), model.map.sentences[sentence].span.intersects(span) {
                storage.addAttribute(.backgroundColor, value: UIColor.label.withAlphaComponent(0.07), range: model.map.sentences[sentence].span.nsRange)
            }
            for m in marks where m.span.intersects(span) && m.span.end <= storage.length {
                storage.addAttribute(.backgroundColor, value: m.kind.ink, range: m.span.nsRange)
            }
        }

        /// Keeps the current sentence in the upper middle, unless the person is looking elsewhere.
        private func follow(animated: Bool) {
            guard let view, !view.isDragging, lastTouch.timeIntervalSinceNow < -5, model.map.sentences.indices.contains(sentence), view.bounds.height > 0 else { return }
            let span = model.map.sentences[sentence].span
            let glyphs = view.layoutManager.glyphRange(forCharacterRange: span.nsRange, actualCharacterRange: nil)
            let rect = view.layoutManager.boundingRect(forGlyphRange: glyphs, in: view.textContainer).offsetBy(dx: 0, dy: view.textContainerInset.top)
            let top = view.contentOffset.y + view.adjustedContentInset.top
            let height = view.bounds.height - view.adjustedContentInset.top - view.adjustedContentInset.bottom
            if animated, rect.minY > top + height * 0.12, rect.maxY < top + height * 0.68 { return }
            let limit = max(view.contentSize.height + view.adjustedContentInset.bottom - view.bounds.height, -view.adjustedContentInset.top)
            let y = min(max(rect.minY - height * 0.28 - view.adjustedContentInset.top, -view.adjustedContentInset.top), limit)
            view.setContentOffset(CGPoint(x: 0, y: y), animated: animated && !UIAccessibility.isReduceMotionEnabled)
        }

        // MARK: Touch

        func scrollViewWillBeginDragging(_ s: UIScrollView) { lastTouch = Date() }
        func scrollViewDidEndDecelerating(_ s: UIScrollView) { lastTouch = Date() }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let view else { return }
            if view.selectedRange.length > 0 { return }
            var p = g.location(in: view)
            p.x -= view.textContainerInset.left; p.y -= view.textContainerInset.top
            let i = view.layoutManager.characterIndex(for: p, in: view.textContainer, fractionOfDistanceBetweenInsertionPoints: nil)
            lastTouch = .distantPast
            if let m = model.reading.annotations.last(where: { $0.span.contains(i) }) { model.editing = m.id }
            else if let s = model.map.sentenceIndex(at: i) { model.jump(to: s) }
        }

        func textView(_ v: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard range.length > 0 else { return nil }
            let marks = MarkKind.allCases.map { k in
                UIAction(title: k.label, image: UIImage(systemName: "circle.fill")?.withTintColor(k.ink, renderingMode: .alwaysOriginal)) { [weak self] _ in
                    self?.model.mark(TextSpan(range), kind: k)
                    v.selectedRange = NSRange(location: range.location, length: 0)
                }
            }
            return UIMenu(children: [UIMenu(title: "Highlight", image: UIImage(systemName: "highlighter"), children: marks)] + suggestedActions)
        }
    }
}

/// Keeps lines a comfortable length however wide the window is.
final class ReadingTextView: UITextView {
    static func make() -> ReadingTextView {
        let storage = NSTextStorage(), layout = MarkerLayoutManager()
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.allowsNonContiguousLayout = true
        storage.addLayoutManager(layout)
        layout.addTextContainer(container)
        return ReadingTextView(frame: .zero, textContainer: container)
    }

    override func layoutSubviews() {
        let side = max(24, (bounds.width - 700) / 2)
        if abs(textContainerInset.left - side) > 0.5 { textContainerInset = UIEdgeInsets(top: 28, left: side, bottom: 60, right: side) }
        super.layoutSubviews()
    }
}

/// Draws highlights like a marker pen: snug around the words, not the full line height or width.
private final class MarkerLayoutManager: NSLayoutManager {
    private var origin = CGPoint.zero

    override func drawBackground(forGlyphRange glyphs: NSRange, at origin: CGPoint) {
        self.origin = origin
        super.drawBackground(forGlyphRange: glyphs, at: origin)
    }

    override func fillBackgroundRectArray(_ rects: UnsafePointer<CGRect>, count: Int, forCharacterRange characters: NSRange, color: UIColor) {
        let marked = glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        color.setFill()
        enumerateLineFragments(forGlyphRange: marked) { _, used, container, line, _ in
            let part = NSIntersectionRange(line, marked)
            guard part.length > 0 else { return }
            let words = self.boundingRect(forGlyphRange: part, in: container).intersection(used)
            let font = self.textStorage?.attribute(.font, at: self.characterIndexForGlyph(at: part.location), effectiveRange: nil) as? UIFont
            guard !words.isEmpty, let font else { return }
            let baseline = self.lineFragmentRect(forGlyphAt: part.location, effectiveRange: nil).minY + self.location(forGlyphAt: part.location).y
            let box = CGRect(x: words.minX, y: baseline - font.ascender, width: words.width, height: font.ascender - font.descender)
            UIBezierPath(roundedRect: box.insetBy(dx: -2, dy: -1).offsetBy(dx: self.origin.x, dy: self.origin.y), cornerRadius: 3).fill()
        }
    }
}
