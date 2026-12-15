# Whoosh

A compact macOS menu bar reader for text supplied by people and agents.

Click the wind menu bar icon, paste text, and press Return. Shift+Return inserts a newline. Speech streams through Edge TTS using your saved voice. Accepted text is cleared immediately, so reopening starts with an empty input. An unsubmitted draft survives dismissal and visits to Settings. The borderless capsule panel closes after submission. Reopen it for separate Pause/Resume and Stop buttons, or submit replacement text. Escape dismisses the input. Right-click the icon to open the settings row. Settings shows the app version in small text immediately before the Quit button.

Input uses a 440 × 34 pt borderless capsule panel anchored directly beneath the menu bar icon. Settings expands horizontally to 674 × 34 pt for Language, Voice, and New request handling, with Back, Keyboard shortcuts and Quit icon buttons. Multilingual is pinned at the top of the language menu, followed by a native separator. Voices whose service identifier contains Multilingual live in that category. Other languages include their region and are sorted alphabetically by displayed name, with voices filtered by exact locale. The play button to the right of Voice previews the current voice using the language’s native name. In Multilingual, the sample uses the selected voice’s catalog locale rather than assuming a supported-language list. Long selected names truncate within fixed-width controls. Menus and tooltips retain the full names. New request handling defaults to Interrupt, which stops current speech and discards older queued requests before starting the latest. Queue preserves submission order and each request’s text and voice. It starts the next synthesis after the previous audio has drained. Changing this option applies to future submissions. Stop cancels current speech and clears the queue. Previews follow the same policy. Each language remembers its chosen voice. The catalog loads only when Settings opens, is cached locally, and can be retried after a network error. The default is Mandarin Chinese with Xiaoxiao at normal speed.

## Shortcuts and speech status

- Control+Option+Shift+Command+W (⌃⌥⇧⌘W) opens Whoosh and focuses the input, including when Settings is visible.
- Control+Option+Shift+Command+S (⌃⌥⇧⌘S) stops current speech and clears pending requests.
- Control+Option+Shift+Command+P (⌃⌥⇧⌘P) pauses playing speech or resumes paused speech, preserving pending requests. It has no effect while idle or generating.
- Return submits. Shift+Return inserts a newline.

Settings → Keyboard shortcuts opens a separate single-row editor. Click Open, Stop or Pause/Resume and send the desired key combination to record it. Escape cancels recording. The reset icon restores all three defaults. Shortcuts are temporarily suspended during recording and automatically restored on cancellation or dismissal. Saved bindings survive relaunches. Duplicate bindings and conflicts with registered system-wide hotkeys are rejected, with previous bindings retained. Conflict details appear in the shortcut editor’s warning icon. Registration cannot identify every unregistered per-app menu shortcut, so defaults use all four modifiers to reduce overlap.

The shortcuts use macOS hot-key registration and require no Accessibility control permission. The app also handles the same combinations locally while its nonactivating input panel has focus.

The menu bar icon shows an hourglass during generation, a waveform during playback, a pause icon when paused, and a warning triangle on failure. Input shows an animated progress indicator while generating and an orange retry button on failure. Tooltips and accessible values provide the current status, error detail and queue count. No additional row or error dialog is used. Each new active request clears the previous result. Late results from interrupted requests cannot replace current status. A queued request’s failure does not block later requests.

## Requirements

- macOS 13 or later and Xcode with Swift 5.9 or later. This checkout was built with Xcode 27.3 on Apple Silicon.
- SwiftEdgeTTS 1.4.0 is fetched automatically from GitHub by Swift Package Manager. No sibling checkout is required.
- Internet access to Microsoft's Edge read-aloud service.

The remote dependency is pinned to version 1.4.0 in Package.swift and its exact commit is recorded in Package.resolved. Its internal CLI player is adapted in Whoosh under its original MIT terms. All synthesis, request splitting, and protocol handling remain in SwiftEdgeTTS.

Opening the text input prepares an empty audio output queue and a single Edge TTS connection in parallel. Preparation expires after 15 seconds; continued typing renews it after expiry. No draft text is sent. Submitting consumes the prepared resources once; if preparation fails or expires, playback uses the normal startup path. Stop discards unused preparation. The service connection sends configuration only until submission, and an idle prepared audio queue is silent. Audio hardware can remain active during this bounded preparation window.

Without existing preparation, submission and each queued handoff also start output preparation and the connection in parallel. Playback preserves the complete audio, including leading silence; the silence-trimming experiment was canceled and is not enabled.

## Build and run

```sh
swift build
swift test
# Optional tests use the actual output device and online service.
WHOOSH_PLAYBACK_TESTS=1 WHOOSH_LIVE_TESTS=1 swift test
# Optional native registration test. Quit Whoosh first to release its default hotkeys.
WHOOSH_DEFAULT_SHORTCUT_TEST=1 swift test --filter DefaultShortcutTests
# Optional three-sample submit-to-first-output measurement.
WHOOSH_LATENCY_TESTS=1 swift test --filter LatencyTests
./scripts/build-app.sh release universal
open .build/Whoosh.app
```

Open `Package.swift` in Xcode for editing and debugging. The reproducible packaging script creates a standalone menu bar `.app`; Universal builds support Apple Silicon and Intel. Developer builds use an ad-hoc signature by default. Set SIGNING_IDENTITY for Developer ID signing. There is no generated Xcode project, signing account, installer, or remote repository requirement. The app has no Dock icon. It launches quietly into the menu bar. Click its icon to open the input. The panel follows the icon’s screen coordinates after initial layout, including when the status item moves.

The direct-download build does not enable App Sandbox. Developer ID signing and notarization instructions are in [distribution](docs/DISTRIBUTION.md). It requests no microphone, screen recording, or Accessibility control permission. Only external automation software needs its own Accessibility permission.

## Accessibility

Whoosh follows the system light or dark appearance automatically, including live changes while the panel is open. The capsule background and separator refresh their resolved layer colors; input text and the insertion caret use semantic system colors. Native Settings and shortcut controls inherit the same appearance. There is no separate theme setting. The panel background is 90% opaque. Hovering the menu bar icon shows “Whoosh”; the version is read from the app bundle and displayed only in Settings.

Native text input supports plain-text paste, multiple paragraphs, Unicode, input methods, and AXValue. Return submits unless the input method is composing. The input receives focus when opened. Its viewport snaps to exactly one complete line fragment, while preserving all paragraphs in the underlying text. Speak/Stop and Settings are native buttons with accessible names. Language and Voice are native pickers. System colors and fonts follow appearance and contrast preferences. The icon's AXValue reports Idle, Generating speech, Speaking, Paused, or an error, with pending queue count when present.

| Element | Stable identifier |
| --- | --- |
| Menu bar item | `whoosh.statusItem` |
| Text input | `whoosh.textInput` |
| Speak | `whoosh.speak` |
| Pause / Resume | `whoosh.pause` / `whoosh.resume` |
| Stop | `whoosh.stop` |
| Preview voice | `whoosh.preview` |
| Settings | `whoosh.settings` |
| App version | `whoosh.version` |
| Language | `whoosh.language` |
| Voice | `whoosh.voice` |
| New request handling | `whoosh.requestPolicy` |
| Keyboard shortcut settings | `whoosh.shortcuts` |
| Open / Stop shortcut recorder | `whoosh.shortcut.open` / `whoosh.shortcut.stop` |
| Pause/Resume shortcut recorder | `whoosh.shortcut.pause` |
| Restore shortcut defaults | `whoosh.shortcut.reset` |
| Generating speech | `whoosh.generating` |
| Retry failed speech | `whoosh.retrySpeech` |

For SkyDive or another agent, open Whoosh with ⌃⌥⇧⌘W (or the configured shortcut), paste the desired spoken text, then press Return. Whoosh does not control or integrate with screen content. Drafts, pending requests and the latest failed speech remain only in memory. There is no persisted text history or clipboard monitoring.

The project includes offline AppKit and catalog tests, optional real audio/network tests, and a Universal packaging check. See [distribution and verification](docs/DISTRIBUTION.md) for signing, notarization and Intel test commands. Historical local experiments are not required to build this project.

## Privacy and troubleshooting

Submitted text is sent to Microsoft's online service. Audio is decoded incrementally in memory, with no temporary recording or history. The app does not log submitted text or collect analytics. Voice selections and the voice catalog are stored in UserDefaults.

If speech fails, check internet access and the selected voice in Settings. A failed request remains in memory for explicit retry without repopulating or overwriting a new draft. Retry uses a new draft if one has been entered, otherwise it retries the last failed request. Error details appear through the retry button’s tooltip and accessible name. No error dialog opens. A partially played request is never replayed automatically. The online service can change or reject requests. Whoosh uses the current output device, mute state, and volume without changing them.

## Artwork and licensing

The app and template menu bar icons share three asymmetric wind trails: a rising gust, a long sweep and a smaller falling eddy. Their editable vector geometry lives in `Sources/WhooshCore/WindMark.swift`. The packaging script uses `scripts/draw-icon.swift` to regenerate the exact-size iconset and ICNS, keeping the application and menu bar artwork in sync. The monochrome menu bar template follows light and dark appearance.

Whoosh's original code is MIT licensed. See [LICENSE](LICENSE) and [third-party notices](THIRD_PARTY_NOTICES.md). SwiftEdgeTTS includes an LGPL-3.0 protocol component. Binary releases need the matching complete source archive and relinking instructions described in [distribution](docs/DISTRIBUTION.md). Source licensing does not establish permission to use Microsoft’s online service.
