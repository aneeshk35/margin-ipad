# What readers need, and what Margin does about it

Research done 22 December 2026 from published studies, app documentation, reviews and Apple's developer docs. I didn't interview anyone. Items marked † come from search summaries of the source, not a full read.

## The main finding

Reading while listening helps mostly when **something else sets the pace**.

- Across 30 studies (1,945 people), adding audio to text gave a small overall benefit (g = 0.18). When the pace was set for the reader it was 0.41. When readers set their own pace it was about zero (0.06). [Clinton-Lisell 2023](https://files.eric.ed.gov/fulltext/EJ1403866.pdf)
- In a study of 70 students (20 with dyslexia), text-to-speech reduced mind wandering and improved comprehension in both groups. It's one small study. [Bonifacci et al. 2021](https://doi.org/10.1111/jcal.12624)
- Audio *without* the text is worse. Minds wandered 51% of the time when listening to a blank screen, against 36% when reading silently. [Varao Sousa et al. 2013](https://pmc.ncbi.nlm.nih.gov/articles/PMC3842750/)
- For students with reading disabilities the benefit is moderate (d = 0.35). [Wood et al. 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5494021)†

**So:** the voice keeps moving, the page follows it word by word, and the text always stays on screen. Marking something never stops the reading.

## What people do when they annotate

| Finding | What Margin does |
|---|---|
| Highlighting your own text helps memory (0.36) but not reliably comprehension (0.20). [Ponce et al. 2022](https://link.springer.com/10.1007/s10648-021-09654-1)† | A highlight can say *why*: main point, evidence, question or disagree. Notes are one phrase away. |
| *What* gets highlighted matters more than the act. [Mason et al.](https://research.unipd.it/handle/11577/3502852)† | Marks default to one sentence, not whole blocks. |
| People annotate much less on screens than on paper. [Inie et al. 2021](https://doaj.org/article/e6ad5a6fbca74f928d53cf8ed2606a01)† | Three ways with almost no effort: say it, tap once, or press a headphone button. |
| Students say easier software would improve digital note-taking. [ERIC survey](https://files.eric.ed.gov/fulltext/ED546903.pdf)† | No modes, folders or tags. |

## The market

| App | Good at | Gap |
|---|---|---|
| **Apple Accessibility Reader** (free, built in) | Reads text from most apps, highlights words | I found no mention of saving highlights or notes |
| **Speechify** (about $139 a year†) | Voices, skipping citations | Reviews complain about price and surprise renewals† |
| **Readwise Reader** | Triple-press headphones to highlight | Speech [doesn't work offline](https://docs.readwise.io/reader/docs/faqs/text-to-speech)† and I found no spoken commands |
| **ElevenReader, NaturalReader, Voice Dream** | Natural voices, imports | I couldn't confirm voice-controlled annotation in any |

**Apple's reader is the real competitor.** It's free and already does the reading aloud. Margin has to win on talking back to the page and leaving with notes you can use. I found no app that does this by voice, but that isn't proof none exists.

## The two hard parts

**1. "Highlight this" always arrives late.** By the time you finish saying it, the voice is on the next sentence. Margin records when each sentence began and when you started speaking, then marks the one you had just heard. If it still guesses wrong, say "no, the one before".

**2. The microphone hears the app reading.** Apple's echo cancellation is on for speakers. Margin also knows what it just said, so it removes those words before looking for a command. With headphones the problem disappears.

## The language model: nothing to download

You asked for the model to be on the iPad without using much storage or memory. These were the options:

| Option | App storage | Works on |
|---|---|---|
| **Apple's built-in model (chosen)** | 0 MB | M1 or later, and iPad mini (A17 Pro and later), with Apple Intelligence on |
| Bundling a very small model (Qwen3 0.6B) | [429 MB or more](https://huggingface.co/ggml-org/Qwen3-0.6B-GGUF)† | Risky on older iPads: a larger model [hit memory limits](https://developer.apple.com/forums/thread/816847)† on a 4 GB device |

Apple's model takes up to 8 GB of the iPad's storage (14 GB on some newer ones), but that belongs to iPadOS and is shared by every app. [Apple support](https://support.apple.com/en-us/121115)

Because this has to work for everyone, the model is an extra and not a requirement:

| Feature | Any iPad on iPadOS 17+ | With Apple's model |
|---|---|---|
| Read aloud, voice highlighting, notes, undo, export | Yes* | Yes |
| "Highlight the part about …" | Yes | Yes |
| "Summarize" | Picks the key sentences | Writes a summary |
| "Explain that" | Repeats it slowly | Explains in plain words |
| "Hey, why does the author …?" | No | Yes |

\* Voice needs on-device speech recognition for your language. Without it, the Highlight button still works.

## Limits to know about

- **It can't read over other apps.** iPadOS doesn't let one app see another's screen. You share the article to Margin instead.
- **PDFs appear as clean text, not the original page.** Page numbers are kept for citing. Figures, tables and equations are not shown.
- **Private Google Docs** need "Send a copy > Word" from the Google Docs app, because Google blocks sign-in inside other apps.
- **Commands are English only** for now.
