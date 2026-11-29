import AppKit
import SwiftUI

// Renders the round's stills: `render <out-dir> [only-prefix]`.
// Build: swiftc -parse-as-library -swift-version 5 *.swift -o render

@main
struct Render {
    @MainActor static func main() {
        let args = CommandLine.arguments
        let out = URL(fileURLWithPath: args.count > 1 ? args[1] : ".")
        let only = args.count > 2 ? args[2] : ""
        let main = CGSize(width: 1440, height: 900)
        func go<V: View>(_ name: String, _ size: CGSize, _ pal: Pal = .dark, _ view: () -> V) {
            guard only.isEmpty || name.hasPrefix(only) else { return }
            Pal.c = pal
            let v = view().frame(width: size.width, height: size.height)
                .environment(\.colorScheme, pal.dark ? .dark : .light)
            let r = ImageRenderer(content: v)
            r.scale = 2
            guard let cg = r.cgImage,
                let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
            else { print("failed", name); return }
            try! png.write(to: out.appendingPathComponent(name + ".png"))
            print("wrote", name)
        }
        go("01-main-window", main) { MainWindowStill() }
        go("02a-reflection", main) { ReflectionStill() }
        go("02b-reflection-light", main, .light) { ReflectionStill() }
        go("03-quick-window", main) { QuickStill() }
        go("04a-journal", main) { JournalStill() }
        go("04b-year-globe", main) { GlobeStill() }
        go("04c-person", main) { PersonStill() }
        go("04d-made-page", main) { MadeStill() }
        go("05a-notifications", main) { NotificationsStill() }
        go("05b-desk-menu-bar", main) { DeskStill() }
        go("05c-settings", CGSize(width: 720, height: 570)) { SettingsStill() }
    }
}
