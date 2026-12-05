import AppKit
import SwiftUI

// The Mac draws with the phone's own views, compiled from Ari/ in place. These stand in for the few
// UIKit names and iPhone-only modifiers those views use, so the phone's code needs no guard for
// them: on the Mac each is drawn with AppKit, or does nothing where the Mac has no such thing (a
// navigation bar's title mode, the keyboard's capitals). Anything the Mac does differently in
// earnest is guarded where it's used, with `#if os(iOS)`.

typealias UIImage = NSImage
typealias UIFont = NSFont
typealias UIColor = NSColor

extension Image {
    init(uiImage: NSImage) {
        self.init(nsImage: uiImage)
    }
}

extension NSFont {
    /// The distance from one line to the next, as UIKit names it.
    var lineHeight: CGFloat { ceil(ascender - descender + leading) }
}

/// What the phone's navigation bar does with a title: the Mac's windows have no such bar.
enum NavigationBarTitleMode {
    case automatic, inline, large
}

/// The keyboard's capitals: the Mac's keyboard has none to set.
enum TextCapitals {
    case never, words, sentences, characters
}

extension View {
    func navigationBarTitleDisplayMode(_ mode: NavigationBarTitleMode) -> some View { self }

    func textInputAutocapitalization(_ capitals: TextCapitals?) -> some View { self }

    /// A roomy sheet: the Mac covers nothing full screen.
    func fullScreenCover<Item: Identifiable, Content: View>(
        item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        sheet(item: item, onDismiss: onDismiss) { content($0).modifier(CoverSize()) }
    }

    /// A roomy sheet: the Mac covers nothing full screen.
    func fullScreenCover<Content: View>(
        isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { content().modifier(CoverSize()) }
    }
}

/// What the phone shows full screen, at a size for reading on the Mac.
private struct CoverSize: ViewModifier {
    func body(content: Content) -> some View {
        content.frame(minWidth: 620, idealWidth: 760, minHeight: 560, idealHeight: 820)
    }
}

extension ToolbarPlacement {
    /// The window's toolbar, where the phone has its navigation bar.
    static var navigationBar: ToolbarPlacement { .windowToolbar }
}

extension NavigationTransition where Self == AutomaticNavigationTransition {
    /// The phone zooms a page out of what you tapped; the Mac shows it as it shows any page.
    static func zoom(sourceID: some Hashable, in namespace: Namespace.ID) -> Self { .automatic }
}
