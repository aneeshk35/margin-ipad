import MarginCore

/// Original text, so the first minute works without importing anything.
enum Sample {
    static func reading(annotated: Bool) -> Reading {
        var r = Reading(title: "When Work Began to Run on Clocks", kind: .text, paragraphs: [
            Paragraph("Try it on this page. Tap play, and while it reads, say “highlight this” or “note that…”.", isHeading: false),
            Paragraph("Before the bell", isHeading: true),
            Paragraph("For most of history, work ended when the task did. A farmer stopped when the hay was in, and a weaver stopped when the cloth was finished. Hours mattered less than weather, daylight and hunger."),
            Paragraph("Factories could not run that way. One steam engine drove dozens of machines, so everyone had to be there when it started. A single late worker could leave a whole row of looms standing still."),
            Paragraph("Buying time", isHeading: true),
            Paragraph("Owners answered with bells, locked gates and fines. What they were buying had changed. They no longer paid for finished cloth; they paid for hours, and an hour spent talking looked to them like something stolen."),
            Paragraph("Workers noticed. Some accused managers of setting the factory clock forward in the morning and back at night. Few could prove it, because carrying a watch to work could get a person dismissed."),
            Paragraph("Over a few generations the argument moved. Workers stopped fighting the clock and began fighting over its hours, asking for ten, and then for eight. By then the clock itself had won."),
        ])
        if annotated {
            let m = TextMap(paragraphs: r.paragraphs)
            r.annotations = [
                Annotation(span: m.sentences[3].span, kind: .key),
                Annotation(span: m.sentences[11].span, kind: .evidence, note: "Good support for my second paragraph"),
                Annotation(span: m.sentences[14].span, kind: .question),
            ]
            r.position = 9
            r.progress = 0.5
        }
        return r
    }
}
