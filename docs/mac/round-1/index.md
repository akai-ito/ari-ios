# Kumo for the Mac, round 1

These are design sketches, not the app. They're SwiftUI views drawn to PNG with ImageRenderer on this Mac, using the phone's colours, its serif and sans, and Kumo's halftone pebble copied from `Presence.swift`. Main windows are 1440 × 900 pt, saved at @2x. `small/` has 1200 px JPEG copies. Everyone and everything in them is made up. The source is on ari-ios `design/mac-app` in `docs/mac/round-1/sketch/`. To render, run `swiftc -parse-as-library -swift-version 5 *.swift -o render && ./render <out-dir>`.

## The stills

- `01-main-window.png`: the main window, Tuesday afternoon.
  - The sidebar holds Kumo (the main chat) pinned at the top, then side threads by day (Today, Yesterday, Sunday, Last week), with Life at the foot.
  - The conversation is the phone's: trails, a made-page card, thread lines, and an approval waiting for Divy.
  - The composer is made for writing at length. A long draft is in progress, Return makes a new line, ⌘↩ sends, and ⇧⌘R opens Reflect. In motion (Florence) sits above it.
  - Kumo sits in the toolbar's centre and shows its mood, here waiting for you. "2 for you" opens the Desk.
- `02a-reflection.png`: Reflect, a quiet full-screen page on Sunday evening.
  - There are no bubbles. Divy's turns are in SF Pro and Kumo's in the serif, and the dotted thread runs down the margin with Kumo's pebble at its turns.
  - Kumo stays dim and listening at the top while Divy writes. Its reply is marked "took its time" and ends in one question.
  - The draft is written in place, at the foot of the page. A crumb shows where the page lives ("Kumo › Northwind, honestly"), esc goes back, ⌘↩ sends, and there's a word count.
- `02b-reflection-light.png`: the same page in Light, which is optional (warm paper, Kumo in ink dots).
- `03-quick-window.png`: the quick window over Xcode, opened with ⌥Space. It's a Spotlight-like floating panel where Kumo answers in a few lines with choice chips. The answer lands in the main chat; ⌘O opens it in the window and esc closes it.
- `04a-journal.png`: Life › Journal, in three columns: the sidebar, then the days (each with its little dotted day), then the entry. The entry has the day's thread with its knots, Kumo's journal in the serif, Moments, and links back to the threads of that day.
- `04b-year-globe.png`: Life › Places › Year, a dotted globe with the year's flights as dotted arcs, Edinburgh glowing warm. Beside it: Kumo's line about the year, the trips, and where the days went.
- `04c-person.png`: Life › People › Omar. It has the circles list, then his page, laid out wide: actions, Kumo's line with "Ask Omar", What I know, Together lately, the places you share, and what's coming up.
- `04d-made-page.png`: Life › Made › "Your guide to the gallery", read as a page. The made shelf is in the middle column, and the toolbar opens the thread the page came from.
- `05a-notifications.png`: Mac banners from Kumo. One has a draft waiting (Open the draft, Later: nothing is sent without Divy's tap); the other answers with an inline reply field.
- `05b-desk-menu-bar.png`: the Desk, compact, in Kumo's menu bar window at 07:10. It shows the moon, Kumo's line, For you, Last night, today's dotted thread, Ask Kumo (⌥Space) and Open Kumo. The menu bar pebble gets a dot when something needs you.
- `05c-settings.png`: Settings, one page.
  - Appearance (Dark, Light, Match the Mac), the quick-window shortcut, Send with, Reflect full screen, Kumo in the menu bar, Notify me, Open at login.
  - The box's status is shown read-only.

## Calls I made

- **The Mac is for writing first.** In the window and in Reflect, Return makes a new line and ⌘↩ sends (you can change it in Settings). In the quick window, Return sends, because it holds one-line questions.
- **Reflect isn't a new feature.** It's a side thread shown as a page. It sits in the sidebar like any thread, and esc gives you the normal chat view of it. A reflection starts its own side thread, so 1,200 words don't swamp the main chat.
- **Quick questions go to the main chat**, so there's one conversation and one memory. The panel shows the answer and the choices, and ⌘O opens the full chat.
- **The Desk is the menu bar window**, not a screen in the main window, and "2 for you" in the toolbar opens the same window. "All of last night ›" opens the phone's Last night page as a sheet.
- **Life is four sidebar rows: Journal, Places, People, Made.** Places includes Day, Week, Month and Year. These stay on the phone only: Going on, the order sheet, Contacts, What I know, Getting to know you, and Places capture (the Mac only reads places).
- **There's no Mail screen.** Drafts reach the Mac as approval cards in the chat, which work the same as on the phone; the Mail desk stays on the phone.
- **Settings is one page with only the Mac's own settings.** Dreaming, full access, capabilities and backup are set on the phone, so they aren't duplicated here.
- **Notifications:** every message from Kumo notifies unless Kumo's window is in front. Banners have actions and an inline reply.
- **Maps are drawn in dots here** because MapKit tiles don't load on this Mac. The build would use the phone's map views.
- **Shortcuts:**
  - ⌥Space: quick window, from any app (you can change it).
  - ⇧⌘R: Reflect. esc leaves it.
  - ⌘N: new thread. ⌘F: search.
  - ⌘1: Kumo. ⌘2 to ⌘5: Journal, Places, People, Made.
  - ⌘↩: send. ⌘O: open a quick answer in the window. ⌘,: Settings.
- **The look:** the phone's gentle dark, used inside standard macOS 26 chrome: an inset glass sidebar, glass toolbar controls, the system traffic lights, menu bar and banners. Kumo is the only thing with a face, and nothing is a dashboard.

## Questions for Divy

1. **⌘↩ to send in the main window, or ↩?** I recommend ⌘↩, because this is the laptop you write on.
2. **Should a reflection get its own side thread, or go into the main chat?** I recommend its own thread, so the main chat stays quick.
3. **Is ⌥Space free on your Mac?** Raycast and others often take it. ⌃⌥Space is the fallback.

## Keeping it small: what's shared and what's Mac-only

- **Already shared: AriKit.** Its package already declares macOS 26. It has the protocol, networking, the store, the conversation, and the Life, People, Places and Made models, plus Markdown.
- **Share the views by moving them into one cross-platform UI library**, for example a second product in AriKit's package, used by both apps:
  - These have no UIKit, so they move as they are: Look (242 lines), Presence and Props (661), Made pages (837), Memory.
  - Conversation needs `#if os(iOS)` guards in the 5 of its 21 files that touch UIKit. It covers message rendering, trails, shaped replies, approval cards, thread lines and made cards.
  - Life (1 of 10 files touches UIKit) covers the journal, person page and Days.
  - So the Mac draws chat and Life with the phone's own views, and a fix made once lands on both.
- **Mac-only, roughly 1.5k to 2.5k lines:**
  - the window scene (NavigationSplitView: sidebar, list and detail) and the sidebar
  - Reflect's page layout
  - the quick panel (an NSPanel plus a global hot key)
  - the MenuBarExtra Desk
  - the Settings scene
  - menu commands and shortcuts
  - notification registration on macOS
- **Not on the Mac:** Talk, Siri, the Share extension, Controls, the browser takeover, location capture, the Mail desk, the box's settings, and onboarding. The Mac would pair from the phone, which isn't drawn here.
- **Rule of thumb:** a new screen lands on the phone first. The Mac only gains a view when it's for reading or writing and is clearly better on a big screen.
