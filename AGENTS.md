# Working on Ari

Rules for anyone changing this repo, people and coding agents alike. Read the README's
[How it's built](README.md#how-its-built) and [Things that bit us](README.md#things-that-bit-us)
first; this page doesn't repeat them. Where a rule has a check, the check is named.

## Before you push

- Run `xcodegen generate` after pulling or changing `project.yml`: `Ari.xcodeproj` isn't in git.
- `swift test --package-path AriKit` for the store, the session and the readings.
- Build both apps: the **Ari** scheme for the iPhone Simulator and **AriMac** for the Mac. The Mac
  compiles the phone's views from `Ari/` in place, so guard iPhone-only code with `#if os(iOS)` or
  add a stand-in to `Mac/Platform/PhoneShims.swift`.
- After moving the protocol pin, run `tools/wire.py` and commit `Wire/Generated.swift`.
- `swift format lint --strict --recursive Ari AriShare Mac AriKit/Sources AriKit/Tests` (CI's Swift
  format).
- `.github/scripts/check-swift-rules` (CI's Swift rules): the performance rules below that a search
  can catch.
- Never touch `protocol/`: it's ito-core's, copied at `protocol.pin`.

## Git and pull requests

- Conventional Commits with a header of 72 characters or fewer, and a body that says why. The
  commit-msg hook in `.githooks` checks this; never commit with `--no-verify`.
- No AI tool attribution anywhere: no `Co-Authored-By` naming a tool, no "Generated with" line. The
  hook and CI reject it.
- One pull request per piece of work, against `main`. Its title is 66 characters or fewer; its body
  has `## Why`, `## What changes` and `## Calls I made`. Never merge your own.
- The repo is public: no real people, employers or companies. Use the fictional set already here
  (Northwind, Halcyon, Kestrel, Quillfield Dental, Mira, Leo, Omar, Tilly, Clara Voss).
- Don't bump the app or protocol version in a feature change.

## Performance

Each rule here was a measured problem. Ari should cost nothing while you only read it: an idle
screen at about 0% CPU, and nothing heavier than drawing on the main thread.

### The main thread draws; everything else happens off it

- AriKit enables `NonisolatedNonsendingByDefault`: a plain `nonisolated async` function runs on its
  caller's actor, so called from a `@MainActor` model it runs on the main thread. Decoding JSON,
  reading or writing files, decoding images and parsing Markdown go in a `@concurrent` function or a
  detached task, as `EventFeed`, `Thumbnails` and the session's copy writes do. `ItoClient.call`
  decodes every answer and keeps its copy that way, and `ItoClient.kept` reads a copy back that
  way: a route never decodes on its own.
- Nothing is read from the device in a model's `init` or the app's launch path that the first frame
  doesn't draw. A model's kept copy comes in its `restore()`, read off the main thread and never
  over a newer answer; `Sync` puts back the store's copy off the main thread before it reads.
- No `JSONDecoder`, file reads, `Document(parsing:)`, `AttributedString(markdown:)` or regular
  expressions in a view's `body`; work it out once and hand the view the result. (Swift rules)
- Pictures are decoded downsampled and off the main thread (`AttachmentMaker.image`, `Thumbnails`,
  `PagePhotoImages`) and kept in an `NSCache`. `UIImage(data:)` for a picture defers its decoding to
  the first frame that draws it, on the main thread, so a picture from bytes comes from
  `Pictures.decoded`; the browser's stream of them from `LiveFrame`, which decodes only the newest.
  (Swift rules)
- A reply streaming in is read with `ReplyDocument.Reading`, which reads again only from the last
  block more text can change; reading the whole reply on every piece cost more the longer it grew.
  What's worked out from a document, such as its `shapes`, is worked out with it, not in a `body`
  that redraws every reveal frame.
- Make a `DateFormatter` once: `KeptFormatters` keeps one for each shape. Making one costs about
  60 µs and Life's rows made several on every redraw. `FormatStyle` (`.formatted(...)`) is fine.
  (Swift rules)

### Redraw only what changed

- Read from an `@Observable` model only what the view draws. Each of the store's kinds is its own
  property and each thread its own `ThreadLog`, so a view that doesn't draw a thread must not read
  its log.
- State that changes every frame lives in its own small `@Observable` that only its view reads, as
  `RevealModel.Shown` does for the reading pace. Bookkeeping a view doesn't draw is
  `@ObservationIgnored`.
- Work derived from the model and needed on every redraw is cached in a class SwiftUI doesn't
  observe, keyed by what it came from, as `RowsCache` does with the conversation's `revision`.
- A closure goes down the environment only in an `EnvironmentAction` or a struct equatable on what
  matters (`AskKumo`, `DeskItems`, `ReplyActions`, `MotionOpener`): SwiftUI can't compare closures,
  so one made in a `body` is new on every redraw and redraws everything that reads it. A system
  action such as `OpenURLAction` is made once and kept (`RowsCache.opensLinks`). (Swift rules)
- While a map pans, `onMapCameraChange(frequency: .continuous)` writes only to a small model that
  the overlay reads (`MapLook`), never to state the `Map`'s own content reads.

### Animation costs battery for as long as it's on screen

- Every `TimelineView(.animation)` gives a `minimumInterval`: 1 / 30 for ambient motion such as
  Kumo's face or a breathing dot, 1 / 15 or less for slow drift. (Swift rules)
- Pause it whenever nothing visibly moves: under Reduce Motion, on a page that's only read
  (`KumoFace(still: true)`), and once a pose has settled (`PresenceView` drops to five frames a
  second at rest).
- Canvas drawing that doesn't change from frame to frame is worked out once (a `static let` path, as
  `PresenceView.halftone` and `KumoFace.eyes` are), not every frame.
- Ari doesn't opt in to 120 Hz; don't add `CADisableMinimumFrameDurationOnPhone`.

### Lists, network and tasks

- The conversation is a plain `VStack` of at most 120 rows on purpose (see Things that bit us).
  Other long lists are lazy, with ids that come from the model and stay the same across updates.
- A model shows what it kept on the device (`restore()`) while it asks the server, and the copy
  never covers a newer answer. Two views asking for the same thing share one request
  (the store). The change stream pushes changes: don't poll the server; a timer is only
  for the clock, such as midnight.
- As Ito opens, what's on screen asks first and the rest follow one at a time (`Sync.readFirst`,
  then `readTheRest`).
  Something new to fetch at launch is a part there, not another `.task` in `MainView`.
- Work for the system is done for what changed: Spotlight indexes only pages new or changed since
  the last time, and takes out those gone.
- Writes to the device are debounced and leave the main thread (`Sync.keepCopySoon`).
- Prefer `.task` and `.task(id:)`, which end with the view, to `Task {}` in `onAppear`. A `Task`
  that loops captures `self` weakly or is cancelled where its owner closes (`Sync.close()`).

### Measuring

Measure before and after rather than guessing. With a Release build (add `DEBUG` to
`SWIFT_ACTIVE_COMPILATION_CONDITIONS` to keep the `ARI_` variables) in your own cloned Simulator,
`ARI_STILL=morning` (plus `ARI_PLACE=chat` or `life`) opens a screen on the samples; then
`ps -o time= -p <pid>` twice, ten seconds apart, gives its CPU, and `sample <pid> 5` shows where the
main thread spends it. For pure work in AriKit, time it in a test built with `-c release`.

For launch, start Ari stopped (`xcrun simctl launch --wait-for-debugger`), start `sample <pid> 4 1`,
then `kill -CONT <pid>`: the main thread's first seconds, with the offline copy of the server you
connected to last. For a reply streaming in, connect to ito-core's demo engine (README) and send
*long* with `ARI_SAY`. A Simulator build that keeps its connection across launches needs signing:
`CODE_SIGN_IDENTITY=-` instead of `CODE_SIGNING_ALLOWED=NO`.

## Conventions that keep being missed

- A `NavigationStack` that pushes more than one kind of page holds a `NavigationPath`.
- Disabled, not degraded: when something can't work, say so and switch it off visibly; never fall
  back to a worse version of it.
- Finish iOS's completion handlers on the main thread.
- Check Keychain access groups and the notification service extension on a phone: the Simulator
  doesn't enforce or run them.
- New screens land on the phone first; the Mac gains one only for reading or writing that's clearly
  better on a big screen.
- Comments say why, in plain words, as the code around them does. Lines are 100 characters or
  fewer.
- Debug builds take `ARI_` environment variables to open any screen on samples without a server
  (README's Build and run, `DebugScript.swift`, `LifeStills.swift`): use them for screenshots and
  for checking a change, and shrink screenshots before reading them.
- Clean up after yourself: your cloned Simulators, `DerivedData` and any server you started.
