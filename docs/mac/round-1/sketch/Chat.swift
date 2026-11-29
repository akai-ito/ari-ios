import AppKit
import SwiftUI

// MARK: 1 · The main window

struct MainWindowStill: View {
    var body: some View {
        MacWindow {
            Sidebar(selected: .main)
        } main: {
            VStack(spacing: 0) {
                ContentToolbar(kumo: Kumo(size: 36, glow: 1, gaze: CGPoint(x: 0.4, y: 3.6))) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kumo").font(sans(15, .semibold)).foregroundStyle(P.text)
                        Text("Today · waiting for you").font(sans(11.5)).foregroundStyle(P.tertiary)
                    }
                } trail: {
                    Glass {
                        HStack(spacing: 6) {
                            Circle().fill(P.bone).frame(width: 6, height: 6)
                            Text("2 for you").font(sans(12.5, .medium)).foregroundStyle(P.text)
                        }
                    }
                    Glass { HStack(spacing: 6) { sym("pencil.line", 12); Text("Reflect").font(sans(12.5, .medium)).foregroundStyle(P.text) } }
                    Glass { sym("ellipsis", 13) }
                }

                ScrolledToEnd {
                    VStack(alignment: .leading, spacing: 16) {
                        KumoSays(text: "Morning. Northwind at 2, and I tidied up overnight. Your run with Leo moved to 07:30, before the rain.")
                        YouSay(text: "Pull my three stories for the Northwind final onto one page? Two minutes each, said aloud.")
                        Trail(steps: ["Reading your message  ›", "Read northwind.md and Sunday's notes  ›", "Made a page  ›"])
                        KumoSays(text: "Done. All three fit in two minutes; the second runs long, so I've marked where to cut. Lead with the migration one: it's the one you tell best.")
                        MadeCard(kind: .stories, title: "Three stories for the final", meta: "3 stories · 6 min aloud", foot: "Made at 09:12 · on your Made shelf")
                        ThreadLine(name: "Three stories for the final", latest: "Cut the middle of the second one.")
                        YouSay(text: "Sort out the Florence trip with Mira, I'm busy this week.")
                        KumoSays(text: "I've started Florence with Mira: flights held, two nights near the river, and a guide for the gallery on Saturday.")
                        ThreadLine(name: "Gallery guide", latest: "3 rooms in walking order")
                        ThreadLine(name: "Dinner tonight", latest: "That's what I'd get for two.", fresh: true)
                        YouSay(text: "Running late. Can you tell Mira 19:45 instead, and keep the table?")
                        Trail(steps: ["Reading your message  ›", "Checked Kiln's booking  ›"])
                        KumoSays(text: "Kiln can hold the table till 20:00. Shall I send Mira this?")
                        Approval(quote: "Running a little late, see you at 19:45. The table's held. x")
                    }
                    .frame(width: 700)
                    .padding(.bottom, 18)
                }

                VStack(spacing: 10) {
                    InMotion()
                    Composer(draft: "Also for Saturday: Mira wants the gallery first thing and the market after. Can you reshape the guide so we finish near Sant'Ambrogio around twelve, and find lunch close by that isn't a forty-minute queue? She's vegetarian this month, and I'd rather sit down than eat standing up, even if it means booking")
                }
                .frame(width: 740)
                .padding(.bottom, 18)
            }
        }
    }
}

// MARK: 2 · Reflection: a quiet page for writing at length

struct ReflectionStill: View {
    var body: some View {
        ZStack(alignment: .top) {
            P.bg
            // A crumb back to where this lives, and the way out.
            HStack {
                HStack(spacing: 6) {
                    Text("Kumo").font(sans(12)).foregroundStyle(P.tertiary)
                    sym("chevron.right", 9, P.tertiary.opacity(0.7))
                    Text("Northwind, honestly").font(sans(12)).foregroundStyle(P.tertiary)
                }
                Spacer()
                HStack(spacing: 6) {
                    KeyCap(t: "esc")
                    Text("Back to the chat").font(sans(12)).foregroundStyle(P.tertiary)
                }
            }
            .padding(.horizontal, 28).padding(.top, 22)

            VStack(spacing: 6) {
                Kumo(size: 34, glow: 0.42, gaze: CGPoint(x: 0, y: 3.4), eyes: .half)
                Text("Sunday evening").font(serif(13)).foregroundStyle(P.tertiary)
            }
            .padding(.top, 40)

            ScrolledToEnd(fade: 140) {
                VStack(alignment: .leading, spacing: 34) {
                    Entry(who: .you, label: "You · 21:04") {
                        Text("Northwind made the offer this afternoon, and the strange part is that I thought it would feel like relief. It's the thing I worked for all autumn. Instead I came home, sat in the spare room for an hour, and didn't open the email.\n\nI think what scares me is that it's the right job for the person I was in September. Bigger team, the platform work, London twice a week. And the person I am now wants slower mornings, the run with Leo, finishing the shelves. I don't know if that's wisdom or just being tired.")
                            .font(sans(17)).foregroundStyle(P.text).lineSpacing(9)
                    }
                    Entry(who: .kumo, label: "Kumo · 21:11 · took its time") {
                        Text("You've written about Northwind fourteen times since October, and almost every time it was about proving something: the take-home, the panel, being taken seriously. Tonight is the first time you've written about what a Tuesday there would feel like.\n\nI don't think tired and wise are opposites here. Three late nights in a row last week, and you still booked the ceramics class for Mira. You were protecting something even then.\n\nOne question before you answer them: if they offered the same role with London once a month instead of twice a week, would you say yes tonight? If you would, the question isn't Northwind. It's the trains.")
                            .font(serif(19)).foregroundStyle(P.text).lineSpacing(9)
                    }
                    Entry(who: .writing, label: "Writing") {
                        (Text("Honestly, yes. If it were once a month I'd have said yes in the car park. Which means I should just ask them, and I've been avoiding that because asking feels like I'm not grateful enough. Maybe that's the real thing to write about: why asking for what I need always feels like taking something")
                            + Text(" ▏").foregroundColor(P.bone))
                            .font(sans(17)).foregroundStyle(P.text).lineSpacing(9)
                    }
                }
                .frame(width: 640)
                .padding(.bottom, 92)
            }
            .padding(.top, 104)

            // The page's foot: how to send, and how much tonight.
            VStack {
                Spacer()
                HStack {
                    Text("Still your chat with Kumo, in a side thread").font(sans(12)).foregroundStyle(P.tertiary.opacity(0.8))
                    Spacer()
                    Text("1,214 words tonight").font(sans(12)).foregroundStyle(P.tertiary.opacity(0.8))
                    Text("·").foregroundStyle(P.tertiary)
                    HStack(spacing: 5) { KeyCap(t: "⌘↩"); Text("Send to Kumo").font(sans(12)).foregroundStyle(P.tertiary) }
                }
                .padding(.horizontal, 28).padding(.bottom, 22)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 0))
    }
}

enum Who { case you, kumo, writing }

struct Entry<C: View>: View {
    let who: Who
    let label: String
    @ViewBuilder var text: C
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label).font(sans(11.5, .medium)).foregroundStyle(P.tertiary)
            text.fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The thread down the margin, with a knot at each turn: Kumo's pebble at its own.
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .top) {
                DotLine(vertical: true, gap: 7, r: 1, color: P.tertiary.opacity(0.45))
                    .padding(.top, 22)
                    .frame(maxHeight: .infinity)
                    .padding(.bottom, -34)
                switch who {
                case .kumo: Kumo(size: 20, glow: 1, gaze: CGPoint(x: 1, y: 1)).offset(y: -2)
                case .you: Circle().stroke(P.secondary, lineWidth: 1.3).frame(width: 10, height: 10).offset(y: 3)
                case .writing: Circle().fill(P.bone).frame(width: 9, height: 9).offset(y: 3.5)
                }
            }
            .frame(width: 22)
            .offset(x: -50)
        }
    }
}

// MARK: 3 · The quick window, over whatever you're doing

struct QuickStill: View {
    var body: some View {
        Desktop(menu: MenuBar(clock: "Tue 24 Nov  15:10")) {
            EditorWindow()
                .frame(width: 1300, height: 790)
                .offset(y: 70)
            QuickPanel()
                .frame(width: 680)
                .offset(y: 190)
        }
    }
}

struct QuickPanel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Kumo(size: 30, glow: 1, gaze: CGPoint(x: 0.6, y: 3), eyeColor: hex(0x1B1E22))
                Text("Is Thursday free for dinner with Omar?").font(sans(20)).foregroundStyle(P.text)
                Spacer()
                KeyCap(t: "⌥ Space")
            }
            .padding(.horizontal, 18).frame(height: 62)

            Rectangle().fill(P.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 14) {
                Trail(steps: ["Checked your calendar and Omar's page  ›"])
                Text("Thursday's clear after 18:30. You were last at Orrin's with him on the 19th, and the fig thing is back. Shall I hold 19:30 there and ask him?")
                    .font(serif(16.5)).foregroundStyle(P.text).lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    chip("Hold 19:30 at Orrin's", filled: true)
                    chip("Somewhere new")
                    chip("Not now")
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 18)

            Rectangle().fill(P.line.opacity(0.7)).frame(height: 1)
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Circle().stroke(P.tertiary, lineWidth: 1).frame(width: 7, height: 7)
                    Text("In your main chat").font(sans(11.5)).foregroundStyle(P.tertiary)
                }
                Spacer()
                HStack(spacing: 5) { KeyCap(t: "↩"); Text("Ask").font(sans(11.5)).foregroundStyle(P.tertiary) }
                HStack(spacing: 5) { KeyCap(t: "⌘O"); Text("Open in Kumo").font(sans(11.5)).foregroundStyle(P.tertiary) }
                HStack(spacing: 5) { KeyCap(t: "esc"); Text("Close").font(sans(11.5)).foregroundStyle(P.tertiary) }
            }
            .padding(.horizontal, 18).frame(height: 40)
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(hex(0x1B1E22).opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.55), radius: 50, y: 24)
    }
}
