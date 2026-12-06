import AriKit
import SwiftUI
import UIKit

/// The streamed page in a takeover, the whole viewport as large as the room here lets it be: the
/// server's browser keeps a phone's size, so drawing it edge to edge would hide the page's foot
/// under the bar. Your taps and scrolls go to the page. While you type, a real text field lies
/// where you last tapped, invisible, so the iOS keyboard types into the page's field with
/// Passwords, codes from Messages and paste; with the keyboard up, that spot stays in view. While
/// the picture isn't live, it dims.
struct PageSurface: UIViewRepresentable {
    let stream: BrowserStream
    /// What Kumo asked your hand for, which picks the keyboard.
    let need: BrowserNeedKind?
    /// Whether what you do reaches the page.
    let live: Bool
    /// Whether the keyboard is up.
    var keyboard = false
    /// Whether you're typing into the page; it ends when the keyboard goes.
    @Binding var typing: Bool
    let send: (BrowserInput) -> Void

    func makeUIView(context: Context) -> PageSurfaceView {
        PageSurfaceView()
    }

    func updateUIView(_ view: PageSurfaceView, context: Context) {
        view.send = send
        view.need = need
        view.live = live
        view.keyboardUp = keyboard
        let typing = $typing
        view.typingEnded = { typing.wrappedValue = false }
        // Decoded away from the main thread; drawn here once it's ready.
        let frame = LiveFrame.of(stream)
        frame.offer(stream.picture, count: stream.pictures)
        view.show(picture: frame.image, count: frame.shown)
        view.type(live && self.typing)
        view.dims(stream.isReconnecting)
    }
}

final class PageSurfaceView: UIView, UITextFieldDelegate {
    var send: (BrowserInput) -> Void = { _ in }
    var typingEnded: () -> Void = {}
    var need: BrowserNeedKind?
    var live = false
    var keyboardUp = false {
        didSet { if keyboardUp != oldValue { setNeedsLayout() } }
    }

    private let picture = UIImageView()
    private let field = PageTextField()
    private var shown = -1
    private var mapper = TouchMapper(geometry: PageGeometry(page: .zero, width: 0))
    private var tracked: UITouch?
    private var fling: CADisplayLink?
    private var mirror = FieldMirror()
    /// Whether the field is meant to have the keyboard, so its going is told only when it went by
    /// itself.
    private var wantsTyping = false
    /// Where on the page you last tapped, which is where the field you type into is.
    private var lastTap: CGPoint?
    /// The room's height while the keyboard is down: the page keeps its size when it comes up.
    private var fullHeight: CGFloat = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        backgroundColor = UIColor(Color.ariBackground)
        isMultipleTouchEnabled = false
        picture.contentMode = .scaleToFill
        picture.isUserInteractionEnabled = false
        picture.backgroundColor = .white
        addSubview(picture)
        // Invisible: the page draws its own text and caret in the stream.
        field.textColor = .clear
        field.tintColor = .clear
        field.backgroundColor = .clear
        field.borderStyle = .none
        field.delegate = self
        field.isHidden = true
        field.addTarget(self, action: #selector(changed), for: .editingChanged)
        field.deletedWhenEmpty = { [weak self] in
            guard let self else { return }
            for input in self.mirror.deleteWhenEmpty() { self.send(input) }
        }
        addSubview(field)
        isAccessibilityElement = true
        accessibilityLabel = "The page \(LeadName.current) was on"
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The latest picture of the page, drawn only when it's new.
    func show(picture image: UIImage?, count: Int) {
        guard count != shown, let image else { return }
        shown = count
        picture.image = image
    }

    /// Typing into the page, or not: the field takes the keyboard where you last tapped, with the
    /// keyboard Kumo's need wants.
    func type(_ on: Bool) {
        wantsTyping = on
        if on, !field.isFirstResponder {
            mirror = FieldMirror()
            field.text = ""
            configure(KeyboardSpec(need: need))
            field.isHidden = false
            setNeedsLayout()
            layoutIfNeeded()
            field.becomeFirstResponder()
        } else if !on, field.isFirstResponder || !field.isHidden {
            field.resignFirstResponder()
            field.isHidden = true
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !keyboardUp, bounds.height > 0 { fullHeight = bounds.height }
        let room = CGSize(
            width: bounds.width, height: keyboardUp ? max(fullHeight, bounds.height) : bounds.height
        )
        var geometry = PageGeometry.fitted(PageGeometry.phone, in: room)
        // With the keyboard up, the spot you're typing at comes into view, as Safari scrolls a
        // field into view.
        if keyboardUp, let lastTap {
            geometry.shift = PageGeometry.shift(
                toShow: lastTap.y * geometry.scale, room: bounds.height, height: geometry.height)
        }
        mapper.geometry = geometry
        picture.frame = CGRect(
            x: geometry.left, y: -geometry.shift, width: geometry.width, height: geometry.height)
        // Small, over the spot: a tap anywhere else still reaches the page, and holding it
        // offers Paste.
        let middle = CGPoint(x: PageGeometry.phone.width / 2, y: PageGeometry.phone.height / 2)
        let spot = geometry.screen(lastTap ?? middle)
        field.frame = CGRect(x: spot.x - 60, y: spot.y - 20, width: 120, height: 40)
    }

    /// While the picture isn't live, it dims, so it never passes for the page as it is now.
    func dims(_ reconnecting: Bool) {
        let alpha: CGFloat = reconnecting ? 0.45 : 1
        guard picture.alpha != alpha else { return }
        UIView.animate(withDuration: 0.25) { self.picture.alpha = alpha }
    }

    private func handle(_ inputs: [BrowserInput]) {
        for input in inputs {
            if case .tap(let x, let y) = input {
                lastTap = CGPoint(x: x, y: y)
                // The page's focus may have moved: what you type next starts afresh there.
                mirror = FieldMirror()
                field.text = ""
                setNeedsLayout()
            }
            send(input)
        }
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard live, tracked == nil, let touch = touches.first else { return }
        tracked = touch
        stopFling()
        handle(mapper.began(touch.location(in: self), at: touch.timestamp))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked, touches.contains(tracked) else { return }
        handle(mapper.moved(tracked.location(in: self), at: tracked.timestamp))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked, touches.contains(tracked) else { return }
        handle(mapper.ended(tracked.location(in: self), at: tracked.timestamp))
        self.tracked = nil
        if mapper.fling != nil { startFling() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let tracked, touches.contains(tracked) else { return }
        handle(mapper.cancelled())
        self.tracked = nil
    }

    private func startFling() {
        stopFling()
        let link = CADisplayLink(target: self, selector: #selector(flung(_:)))
        link.add(to: .main, forMode: .common)
        fling = link
    }

    private func stopFling() {
        fling?.invalidate()
        fling = nil
    }

    @objc private func flung(_ link: CADisplayLink) {
        guard let input = mapper.flung(link.targetTimestamp - link.timestamp) else {
            return stopFling()
        }
        send(input)
    }

    // MARK: - Typing

    private func configure(_ spec: KeyboardSpec) {
        field.textContentType =
            switch spec.content {
            case .username: .username
            case .oneTimeCode: .oneTimeCode
            case .none: nil
            }
        field.keyboardType = .default
        field.returnKeyType =
            switch spec.returnKey {
            case .go: .go
            case .done: .done
            }
        field.autocorrectionType = spec.corrects ? .default : .no
        field.spellCheckingType = spec.corrects ? .default : .no
        field.autocapitalizationType = spec.capitalises ? .sentences : .none
        field.smartQuotesType = .no
        field.smartDashesType = .no
    }

    @objc private func changed() {
        for input in mirror.change(to: field.text ?? "") { send(input) }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        send(.key(.enter))
        return false
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        field.isHidden = true
        // Ended from the screen, it's already not wanted. Gone by itself, such as when the window
        // closed, the bar says so at once: an update in between would bring the keyboard back.
        guard wantsTyping else { return }
        wantsTyping = false
        typingEnded()
    }
}

/// The native field you type into: it says when you delete with nothing in it, which deletes on
/// the page.
final class PageTextField: UITextField {
    var deletedWhenEmpty: () -> Void = {}

    override func deleteBackward() {
        if text?.isEmpty ?? true { deletedWhenEmpty() }
        super.deleteBackward()
    }
}
