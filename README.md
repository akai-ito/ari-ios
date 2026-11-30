# <img src="https://raw.githubusercontent.com/akai-ito/.github/main/profile/mark.svg" width="34" alt=""> Ito for iPhone

**The iPhone app for Ito, a companion you run yourself: Kumo on your Desk, one continuous
conversation, and Life, where your days, places and people come together.**

[![CI](https://github.com/akai-ito/ari-ios/actions/workflows/ci.yml/badge.svg)](https://github.com/akai-ito/ari-ios/actions/workflows/ci.yml)

The app is a thin client for an Ito server, [ito-core](https://github.com/akai-ito/ito-core), which
runs the agent, reads your mail, keeps your memory and works out your places. The app renders what
the server says, so the conversation is the same wherever you pick it up, and it keeps a copy of
what you've loaded so you can read it offline. It has three tabs: **Desk**, **Chat** and **Life**.
The repository and its code still say Ari, the app's earlier name.

<p align="center">
  <img width="200" alt="The Desk at 07:40: Kumo, the moon from last night's dream, and 2 for you"
    src="docs/images/desk.jpg">
  <img width="200" alt="The chat: a reply with Kumo's trail, two side threads and a table"
    src="docs/images/chat.jpg">
  <img width="200" alt="Life, Going on: what's in motion, by kind, as In motion had it"
    src="docs/images/going-on.jpg">
</p>
<p align="center">
  <img width="200" alt="The moon's page: last night's dream, replayed as a weave, line by line"
    src="docs/images/last-night.jpg">
  <img width="200" alt="Life, People: your circles in your order, and what's coming up"
    src="docs/images/people.jpg">
  <img width="200" alt="What I know about you: your portrait, how to help you, your tastes"
    src="docs/images/what-i-know.jpg">
</p>
<p align="center">
  <img width="200" alt="Kumo asleep on the Desk at 04:06, dreaming, with a name drifting up as dots"
    src="docs/images/dreaming.jpg">
  <img width="200" alt="A side thread: Kumo made a gallery guide, a page kept on Life's Made shelf"
    src="docs/images/side-thread.jpg">
  <img width="200" alt="Life, Made: guides, comparisons and menus Kumo made"
    src="docs/images/made.jpg">
</p>
<p align="center"><sub>Every name and detail is fictional: the app's own samples and ito-core's demo
engine, in the iOS Simulator. Days and Places are drawn on Apple Maps, so their screenshots will
come from a phone.</sub></p>

> [!NOTE]
> You build the app yourself in Xcode for now; TestFlight comes later. Still to come: a light mode
> and an iPad layout.

## What's in it

- **The Desk.** Where the app opens. Kumo sits in its current mood, today as a dotted line at the
  foot, and four cues in the scene. "2 for you" shows only while something waits on you (drafts to
  send from Mail, invites, questions) and opens just that list. Over Kumo's shoulder hangs the moon
  from the night's dream until you've seen it, then the sun, low and amber in the evening. By
  Kumo's cushion, a clock of dots shows when Kumo next wakes up for a plan and opens Plans. Kumo
  itself opens what it knows about you; while it has questions for you, a soft count sits on it and
  a tap goes straight to them. These open as full pages with a back button; only quick things come
  up as sheets. Tapping the day opens it as a list, with Kumo's planned blocks and its guesses
  marked as guesses.
- **The dream.** Each night, at the time you set, Kumo goes over the day while it sleeps on the
  Desk: its thoughts drift up as words, and a tap watches the day being woven, captioned with each
  step the dream takes. In the morning the moon opens one page: what the dream planned, tidied,
  noticed and saved for you, with its weave to replay whenever you open it, then what's done, each
  with its why, Undo and "That was wrong", and Dream now at the foot. Plans lists what Kumo will
  wake up for, each repeat once with how it ends ("4 left").
- **Chat.** One conversation, streamed at a reading pace. Between your message and Kumo's answer,
  its trail shows what it did in plain words; tap a step for the specifics. Stop works at once.
  When Kumo needs your go-ahead or an answer, it asks on the trail and waits.
- **Side threads.** A subject of its own goes in a thread beside the main chat, with its own
  conversation on the server, so talking in one never steers another aside. Kumo starts one for a
  one-off, a new subject or long work; replying to any message starts one under it. A resting thread
  is one quiet line in the chat, and Threads by day lists them, open ones first, loading older days
  as you scroll.
- **Replies that show.** Where Markdown can't, Kumo writes an `ari:` block the app draws: a table
  that fits a phone with a verdict chip on each row, its picks with pictures, the number that
  matters, short answers to tap, pictures it found, or a line that opens a thing in motion. What you
  can act on comes as a card: a place with Directions, an event with Add, a Desk card exactly as the
  Desk has it, and a person. A name Kumo keeps is dotted; tap it for a small card about them.
- **Recordings, files and changes to approve.** A recorded conversation, from Voice Memos' share
  sheet or the +, goes up in chunks that iOS carries in the background, resumed after any drop.
  Its card follows the upload and the server's transcription; the transcript opens with a player,
  the line being said lit, and a misheard name fixed everywhere it was heard. Kumo's proposed
  changes are rows to approve one at a time, and a file it made opens at its version, with Use in
  draft.
- **Sharing with Kumo.** The share sheet sends a link, text, photos or files with your thought, and
  Kumo answers in a thread about it; the sheet waits a moment to show where, and the reply.
- **Pages Kumo made.** A rich answer worth keeping, such as a gallery guide, comes as a card that
  opens a page with sections that fold and things to tick off, kept current by Kumo. Share sends it
  as clean text, and every page is in Life's Made.
- **Life.** The third tab, with a search on top where Kumo answers first, then Days, Places,
  People, Going on and Made. Days zooms from today's thread of places, with the ways between as
  your server tells them ("36 min via Haymarket · 8.2 km") and a small map, out to the week and
  the month on a full-screen muted map lit by where your time went, and the year as a globe with
  your trips and chapters as spans; Day · Week · Month · Year stays at the top, arrows step a day
  at a time, and Days moves on to a new day at midnight. A day opens its journal entry, and the
  journal is a tap away. Every map pans and pinches. Places ranks where your time goes, each with
  its own page and every visit; a place you haven't named reads as where it is ("A spot in
  Lisbon"), with the phone's guess from the nearest point of interest to confirm. People lists your
  circles in your order, or as orbits around you, each person with a quiet row of Call, Message,
  FaceTime, Email and Directions and Apple's own Contact card. Going on is what's in motion, as In
  motion had it: six sections in a fixed order, each kind with its own page (a role's pipeline, a
  block's coach view, trips), then projects and goals Kumo keeps as pages, and History. Made keeps
  the pages Kumo made you.
- **What Kumo knows.** Tapping Kumo on the Desk opens what it knows about you in its own words:
  your portrait, how to help you, your tastes and what it learnt lately, each line yours to put
  right. Under it is Getting to know you: the areas Kumo is learning, the few things it would like
  you to explain (answered with a tap, your words or your voice, and confirmed on the card at
  once), places it can't name, asked with Kumo standing on the map, and people it isn't sure match
  a contact. Everything it keeps, shelves
  and journal, is one tap further, and in the phone's search.
- **Talk.** A call with Kumo through CallKit: your voice goes to your server, and Kumo's comes back
  with captions as each line is heard.
- **Kumo's browser.** When Kumo, browsing on your server, reaches a login, a code, a CAPTCHA or a
  payment, the page streams to the phone at the phone's size and you take over; nothing is paid
  without your tap.
- **Places.** Once you allow Always with Precise Location, asked honestly a step at a time, the
  phone keeps a trail for your box: iOS's visits and significant changes all the time, and live
  GPS only while you're moving, or only the stops in Low Power Mode or under 20%. With less
  permission, places stay off and say so. The trail waits on the phone through any offline stretch
  and goes up in batches iOS carries in the background. Your photos' dates and places can seed the
  past, and Settings › Places pauses it or deletes a day, a range or everything.
- **Offline.** Everything you've loaded reads without a connection, marked "Offline · updated
  14:02". Messages wait to send, and what needs the server at once, such as a card's answer, waits
  until it's back.
- **Capabilities and setup.** Mail, calendar and the rest connect through the provider's own page
  where it can ("Connect Outlook") or guided steps where it can't, so keys go to your server and
  never come back. Getting started walks through it in five short steps. Settings sets when Kumo
  dreams; Full access, after Face ID, lets Kumo work outside its sandbox, marked in the chat's
  header while it's on; and Hide Life puts the Life tab away while you show Ito to someone, until
  Face ID or your passcode brings it back.
- **Notifications.** Every message from Kumo notifies, decrypted on the phone: Apple's push service
  only carries ciphertext.

## How it's built

| Path | What it is |
| --- | --- |
| [Ari](Ari) | The app, in SwiftUI for iOS 26: the Desk, Chat, Life, places, Talk and Settings |
| [Mac](Mac) | Kumo for the Mac: what only the Mac has, around the app's own views ([below](#kumo-for-the-mac)) |
| [AriKit](AriKit) | Everything but the screens: the protocol's models, the conversation store, the session and its networking, the outbox, the reading pace |
| [AriNotificationService](AriNotificationService), [AriShare](AriShare), [AriControls](AriControls) | Extensions: decrypting notifications, sharing into Ito, a Control Center control |
| [AriUITests](AriUITests) | UI tests that drive the app against the demo engine |
| [protocol](protocol) | ito-core's client API, copied at the commit in [protocol.pin](protocol.pin) |
| [project.yml](project.yml) | The Xcode project, which XcodeGen generates |

- **One store, fed by the server.** `Conversation` is a value built from the server's events,
  applied in order. The app changes it ahead of the server only for what you do (your message the
  moment you send it, Stop, Try again), and the server then confirms each.
- **Tolerant decoding.** Every event decodes envelope first, so an event type the app doesn't know
  is skipped while its id still moves the cursor, unknown fields are ignored, and unknown values
  fall back as the protocol says, so what a newer server adds doesn't break an older app.
- **A session that stays live.** `Session` resumes the event stream from the last event it
  applied, reconnects with backoff the moment the network returns, and treats 45 seconds without
  even a ping as a lost connection. A reply whose pieces don't line up asks for a fresh snapshot
  rather than showing wrong text.
- **Readable offline.** What you've loaded (the chat and its threads, the Desk, Life's days,
  places, people and what's going on, memory and the pages Kumo made, with their photos) is kept
  on the device and shows at once when Ari opens, with or without a connection, marked "Offline ·
  updated 14:02" while it's the copy.
  When the server is back, its snapshot replaces the copy in place. What the server must answer at
  once, such as a card's answer or Undo, waits while offline; messages queue as ever. The copy is
  readable only once the phone has been unlocked, stays out of backups, and goes when you leave the
  server.
- **Never lose a message.** Each message is saved on the device before it's sent, then sent in
  order, with the same id until the server has it, even across a restart. Stop, Try again, calls
  and the rest each have a lane of their own, so none waits behind a send or a reconnect.
- **Reading at a person's pace.** `Reveal` shows a reply at a steady reading pace, catching up when
  the screen falls behind. `ReplyDocument` parses Markdown with Apple's
  [swift-markdown](https://github.com/swiftlang/swift-markdown) and keeps where each run sits in the
  source, so text never reflows as it arrives.
- **A first connection that names the problem.** `Connector` checks the address (HTTPS, or plain
  HTTP to this device only), that an Ito server answers, that it speaks the app's protocol (and if
  not, which side to update), and then the token. Or it pairs with the one-time code `ito pair`
  shows as a QR code. The token lives in the Keychain and is never printed in full.

## Build and run

You need Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
xcodegen generate   # writes Ari.xcodeproj; run it again whenever project.yml changes
open Ari.xcodeproj
```

The app runs in the Simulator as it is. To try it without an agent or any accounts, run ito-core's
demo engine on your Mac ([five-minute demo](https://github.com/akai-ito/ito-core#try-it-in-five-minutes))
and connect to `http://127.0.0.1:8787` with the token it prints. A message with *trip* in it starts
a sample trip, which shows in Life's Going on, *busy* walks a trail of steps, *mail* puts a draft
on the Desk, *plan* lays out a day, *menu* answers with a table and picks, *guide* makes a page,
*approve* asks before acting, and *long*, *fail* and *silent* try Stop, a failure and a timeout.
The demo engine doesn't dream and has no places or people; the app's own samples, below, show
those.

In debug builds, environment variables drive the app without typing, which is how the screenshots
above were taken: `ARI_SERVER` and `ARI_TOKEN` fill in the connect screen, `ARI_SAY` sends a message
once Chat is open, `ARI_PLACE` opens a tab (`chat` or `life`), `ARI_OPEN_THREAD` opens a side
thread, `ARI_DESK` opens part of the Desk (`needs`, `sky`, `lower`, `plans`, `know`, `knowyou`,
`question`, `weave`, `day`, `problems` or `wrong`), and `ARI_MOTION` opens a thing in motion.
`ARI_STILL` (`morning`, `afternoon`, `evening`, `asleep`, `dreaming`, `dreamt`, `asked` or
`fresh`) runs the Desk and Life on made-up samples with no server, `ARI_CLOCK` (such as `07:40`)
sets the time it shows, and `ARI_LIFE` opens a screen of Life on those samples (such as `day`, `week`, `year`,
`search`, `places`, `people`, `orbits`, `person`, `going` or `made`; the rest are in
[LifeStills.swift](Ari/Life/LifeStills.swift)). `ARI_OFFLINE` takes the network away that many
seconds after launch, to see Ari read from its copy.
[DebugScript.swift](Ari/DebugScript.swift) lists the rest. From `xcrun simctl launch`, prefix each
with `SIMCTL_CHILD_`.

To use your own server from your iPhone, reach it over your tailnet:
`tailscale serve --bg --https=8443 8787` on the server gives an HTTPS address the app accepts. To
run the app on your iPhone, copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig`, which
git ignores, and set your Apple team there. If you sign with your own team, choose your own bundle
identifier there too.

## Kumo for the Mac

Kumo, a small native Mac app for macOS 26 on Apple silicon, is built from this project too: one
window for the chat, with side threads by day in the sidebar and Life at its foot (Journal,
Places, People, Made); **Reflect** (⇧⌘R), a calm page for writing at length in a side thread of
its own; a quick window over any app on **⌥Space**; the Desk in the menu bar; Mac notifications
you can answer in the banner; and a small Settings page. The iPhone keeps Talk, Siri, Share,
Controls, the browser takeover, places capture, onboarding, the Mail desk and the box's settings.

To build and run it on your Mac:

1. `xcodegen generate`, then open `Ari.xcodeproj`.
2. In `Config/Local.xcconfig` (see above), set `DEVELOPMENT_TEAM`. The Mac app's bundle identifier
   is the iPhone's with `.mac` on the end, so a bundle identifier of your own covers both.
3. Choose the **AriMac** scheme and **My Mac**, and Run (⌘R). Or from Terminal:
   `xcodebuild -project Ari.xcodeproj -scheme AriMac -configuration Release -derivedDataPath build`,
   then copy `build/Build/Products/Release/Kumo.app` to `/Applications`.
4. Connect with your box's address and a token or a fresh code from `ito pair`, as on the phone.
   Clicking an `ito://pair` link on the Mac fills both in.

⌘↩ sends and Return makes a new line (Settings can swap them); in the quick window Return sends.
⌘N starts a thread, ⌘1 is Kumo and ⌘2 to ⌘5 open Life. If another app already has ⌥Space,
Settings offers ⌃⌥Space. Kumo keeps its stream open while it runs, in the menu bar or its window,
and notifies from it, so the Mac needs no push set up; closing the window leaves Kumo in the menu
bar.

**How it's shared.** The Mac target compiles the phone's views from `Ari/` in place, less the
iPhone-only folders listed in `project.yml`, so a fix to the chat, a card or a Life page lands on
both. Where the Mac differs, the shared file has a small `#if os(iOS)` guard;
`Mac/Platform/PhoneShims.swift` stands in for the few UIKit names and iPhone-only modifiers the
views use (`UIImage`, `fullScreenCover`, a navigation bar's title mode). `Mac/` holds only what's
the Mac's own: the window and sidebar, Reflect, the quick window and its hot key, the menu bar
Desk, notifications and Settings. Build (Mac) in CI keeps it building: when a phone change breaks
it, guard the iPhone-only part or add a stand-in. A new screen lands on the phone first; the Mac
gains one only for reading or writing that's clearly better on a big screen.

In debug builds, `ARI_STILL` and `ARI_CLOCK` run the Mac on the phone's samples too, `ARI_PANE`
opens `journal`, `places`, `people`, `made`, `reflect`, `desk` or `settings`, `ARI_QUICK` asks the
quick window a question, and `ARI_SERVER`, `ARI_TOKEN`, `ARI_SAY` and `ARI_DRAFT` work as on the
phone.

## Tests

```sh
swift test --package-path AriKit
```

Most tests play ito-core's [golden transcripts](protocol/transcripts), one per scenario, at two
levels:

- **The store.** Each event, send, Stop, Try again and answer in a transcript goes to the store.
  It must end as the transcript's own messages do, read from its JSON, with no message shown
  twice, no text revised and no status outliving its turn.
- **The client.** The transcript's server sits behind the transport, its network drops and
  restarts happen on cue, and a test clock stands in for time. Ari must make exactly the
  transcript's requests, in order, and end with the store's conversation. More tests cover what the
  transcripts don't: a silent connection, Stop while reconnecting or before the turn is announced,
  Retry-After, a rejected token and a restart with messages waiting.

Other tests check that every event and answer decodes, that what Ari doesn't know is tolerated,
and that the models know every event type, required field and value in the pinned spec.

A few tests run against a real server and are skipped unless you point them at one. In an
[ito-core](https://github.com/akai-ito/ito-core) clone, run `node bin/ito.ts serve --engine demo`,
which answers without an agent and prints a token on its first run; then:

```sh
ITO_SERVER=http://127.0.0.1:8787 ITO_TOKEN=<token> swift test --package-path AriKit
```

With `ITO_PAIRING_CODE` set to a fresh code from `node bin/ito.ts pair`, they pair too.

The app's own interactions have UI tests in [AriUITests](AriUITests): sending, Stop, Try again,
answering an ask, links, the trail, the long-press menu, Settings, and the
conversation's scrolling (margins, following, the keyboard). They drive the app as you would,
against the demo engine, so they're opt in: connect Ari to a demo server in the Simulator once,
then run

```sh
xcodebuild test -project Ari.xcodeproj -scheme AriUITests -destination 'platform=iOS Simulator,name=<simulator>'
```

## Things that bit us

Each cost a round of bugs on a real phone. The code says why where it matters; this is the list to
read before changing these parts.

- **Run `xcodegen generate` after pulling.** `Ari.xcodeproj` isn't in git, and a stale one still
  builds, because the app's sources are a synced folder, but without what `project.yml` added since:
  entitlements, Info.plist keys, extensions. The build now stops when `project.yml` is newer.
- **The Simulator hides two classes of bug.** It doesn't enforce Keychain access groups, so the app
  group's Keychain works there even without the entitlement, and it doesn't run notification
  service extensions for `simctl push`. Check those on a phone.
- **Finish iOS's completion handlers on the main thread.** The async forms of
  `UNUserNotificationCenterDelegate` call them from a background task, and UIKit aborts.
- **Don't let the conversation redraw on every frame or keystroke.** The reading pace moves 30
  times a second: only the message being revealed may redraw (`RevealModel`, `Paced`). The
  composer's text field measures itself with TextKit whenever it redraws, so it lives in its own
  equatable view (`ComposerArea`).
- **Scroll to rows as wide as the screen.** Scrolling to a row lines up its edge with the screen's:
  a row starting at a margin slides everything sideways. And a lazy stack guesses the heights of
  rows it hasn't drawn, which made the conversation jump or scroll into blank space, so it's a
  plain stack of the latest rows.
- **Follow the end on new rows only, without animation.** Following every change in height, with an
  animation, fed itself in a long conversation and froze the screen.
- **Don't hand a closure down the environment from a view that redraws every frame.** Each redraw
  makes a new one, so everything reading it redraws too. The pinned line, redrawn under the
  conversation every frame, kept it from following a reply. Make such a value equatable on what
  matters (`MotionOpener`).
- **Give a stack that pushes pages a `NavigationPath`.** A `NavigationStack` whose path is typed to
  one route (`[LifeRoute]`) silently pushes nothing of any other type, so a page's own links (a page
  address, a shelf) did nothing when tapped: Everything I keep opened nothing. The Desk and Life
  hold a `NavigationPath`.

## The protocol

[protocol](protocol) is ito-core's
[protocol directory](https://github.com/akai-ito/ito-core/tree/main/protocol), copied byte for byte
at the commit in [protocol.pin](protocol.pin): the spec, the guarantees and the transcripts, with
the generator and TypeScript types its pages link to. Ari never changes it; the protocol changes in
ito-core first. To move to a newer one:

```sh
.github/scripts/sync-protocol main   # or any commit on ito-core's main branch
```

Then commit `protocol` and `protocol.pin` together. CI fails whenever the copy and the pin disagree.

## Formatting

CI checks the Swift with the swift-format that comes with Xcode, configured in
[.swift-format](.swift-format). To format everything:

```sh
swift format format --in-place --recursive Ari Mac AriKit
```

## Licence

Source-available under your choice of the
[PolyForm Noncommercial](LICENSES/PolyForm-Noncommercial-1.0.0.md) or
[PolyForm Small Business](LICENSES/PolyForm-Small-Business-1.0.0.md) licence; see
[LICENSE.md](LICENSE.md).
