# Margin

An iPad and Mac app that reads articles aloud, follows along on the page, and highlights when you ask it to.

"Margin" is a working name. Check it's free in App Store Connect before you get attached.

## Run it

1. On the Mac, install Xcode 26 or later from the App Store.
2. Get the code: `git clone https://github.com/aneeshk35/margin-ipad.git`
3. Open `Margin.xcodeproj`. Select the **Margin** project, then **Build Settings**, search `APP_ID`, and change `com.example.margin` to your own, such as `com.yourname.margin`.
4. Under **Signing & Capabilities**, choose your team for both **Margin** and **ShareExtension**.
5. Pick where to run it at the top, then press Run:
   - **On the Mac:** choose **My Mac (Mac Catalyst)**. Needs macOS 14 or later.
   - **On an iPad:** plug it in and choose it.

Both apps come from the same code, so a fix in one reaches the other.

## Test these first, on a real iPad

The simulator can't check them, and they decide whether the app feels right.

1. **Speaker, quiet room.** Turn on Talk, press play, and say "highlight this" ten times. Count the right sentence, the wrong sentence and misses.
2. **Same with headphones.**
3. **Let it read for five minutes in silence.** Nothing should get highlighted.
4. **An older iPad** without Apple Intelligence.

If it picks the wrong sentence, adjust `reaction` in `Timeline.swift`. If it reacts to itself, look at `EchoGuard` in `Commands.swift`.

## Things to say

| Say | Does |
|---|---|
| "Highlight this" / "highlight that as evidence" | Marks what you just heard |
| "Highlight the last two sentences" / "this paragraph" | Marks more |
| "Highlight the part about factory bells" | Finds it and marks it |
| "Note that this could be my thesis" | Attaches a note |
| "No, the one before" / "undo" | Fixes a mark |
| "I zoned out" | Restarts the paragraph |
| "Explain that" / "summarize" / "what does … mean" | Helps you follow |
| "Pause", "keep going", "go back", "slower" | Controls reading |

Headphones: press twice to restart the paragraph, three times to highlight.

## Keyboard shortcuts

These also work on an iPad with a keyboard.

| Keys | Does |
|---|---|
| Space or ⌘Return | Play or pause |
| H | Highlight what you just heard |
| ⌘1 to ⌘4 | Main point, evidence, question, disagree |
| ⌥⌘Z | Undo the last mark |
| ⌘R | I zoned out |
| ⌥⌘← / ⌥⌘→ | Back or skip a sentence |
| ⌘[ / ⌘] | Slower or faster |
| ⌘L | Voice commands on or off |
| ⌘N / ⌘O | Add a web article / open a file |

On a Mac you can also drag files and links into the library. Scanning with the camera is iPad only.

## Before the App Store

- [ ] Join the Apple Developer Program (paid yearly)
- [ ] Privacy policy web page. The app collects nothing, but Apple still requires one
- [ ] Privacy label: "Data Not Collected"
- [ ] iPad and Mac screenshots
- [ ] Test with a few real students through TestFlight
- [ ] In the review notes, explain why the app uses the microphone while reading

## Where things are

- `Packages/MarginCore`: commands, choosing the sentence, echo removal, PDF clean-up, Word files. Has tests.
- `Margin`: the app
- `ShareExtension`: "Share > Margin" from Safari and Files
- `docs/RESEARCH.md`: why it works this way
