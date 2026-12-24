import AppKit
import QuartzCore

/// The break itself: every display gets a cover (what's on screen, blurred
/// and dimmed) with a countdown, for `length` seconds. Skip, or Esc, ends it
/// early. The covers are non-activating panels, so Yonder never takes over
/// from your app: the keyboard is held while the break runs (typing pauses
/// with your eyes) and goes back to the same window when it ends.
@MainActor
final class BreakOverlay {
    let length: TimeInterval
    /// A chime sounds when the break has run its course.
    let chime: Bool
    /// Called once when the break ends: true if it ran its full length.
    var onEnd: ((Bool) -> Void)?

    private var panels: [BreakPanel] = []
    private var ticker: Timer?
    private var startedAt: TimeInterval = 0
    private var ended = false

    #if DEBUG
    /// YONDER_DEV_BEHIND: the covers go under every window, take no keys and
    /// make no sound, so a test run doesn't get in anyone's way. They can
    /// still be captured with `screencapture -l <window id>`.
    private static let behind = ProcessInfo.processInfo.environment["YONDER_DEV_BEHIND"] != nil
    #else
    private static let behind = false
    #endif

    init(length: TimeInterval, chime: Bool) {
        self.length = length
        self.chime = chime
    }

    func show() {
        startedAt = ProcessInfo.processInfo.systemUptime
        for screen in NSScreen.screens {
            let panel = BreakPanel(screen: screen, length: length, chime: chime, behind: Self.behind)
            panel.onSkip = { [weak self] in self?.end(completed: false) }
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            panels.append(panel)
            Log.write("cover: window \(panel.windowNumber), \(Int(screen.frame.width))×\(Int(screen.frame.height))")
        }
        if !Self.behind {
            // The cover under the mouse takes the keyboard.
            let mouse = NSEvent.mouseLocation
            (panels.first { $0.frame.contains(mouse) } ?? panels.first)?.makeKey()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.4
            for panel in panels { panel.animator().alphaValue = 1 }
        }
        let ticker = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(ticker, forMode: .common)
        self.ticker = ticker
        tick()
    }

    private func tick() {
        let left = length - (ProcessInfo.processInfo.systemUptime - startedAt)
        guard left > 0 else {
            end(completed: true)
            return
        }
        for panel in panels { panel.secondsLeft = Int(left.rounded(.up)) }
    }

    /// Ends the break. `completed`: it ran its course, and the chime (if
    /// it's on) says you can look back. False when it was skipped or cut
    /// short.
    func end(completed: Bool) {
        guard !ended else { return }
        ended = true
        ticker?.invalidate()
        if completed && chime {
            Log.write("chime")
            if !Self.behind { NSSound(named: "Glass")?.play() }
        }
        // Clicks go through at once, while the covers fade out.
        for panel in panels { panel.ignoresMouseEvents = true }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.5
            for panel in panels { panel.animator().alphaValue = 0 }
        }, completionHandler: {
            MainActor.assumeIsolated { self.close() }
        })
        // In case the fade never reports back: a cover must never stay up.
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in
            MainActor.assumeIsolated { self.close() }
        }
        onEnd?(completed)
    }

    private func close() {
        for panel in panels { panel.orderOut(nil) }
        panels = []
    }
}

/// One display's cover: a borderless, non-activating panel above everything
/// (the menu bar, the Dock, full-screen apps), on every Space.
final class BreakPanel: NSPanel {
    var onSkip: (() -> Void)?
    var secondsLeft = 0 {
        didSet { if secondsLeft != oldValue { breakView.seconds = secondsLeft } }
    }
    private let breakView: BreakView

    init(screen: NSScreen, length: TimeInterval, chime: Bool, behind: Bool) {
        breakView = BreakView(frame: NSRect(origin: .zero, size: screen.frame.size), length: length, chime: chime)
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        setFrame(screen.frame, display: false)
        level = behind ? NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1) : .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        animationBehavior = .none
        contentView = breakView
        breakView.onSkip = { [weak self] in self?.onSkip?() }
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Esc skips; every other key is held back, without a beep.
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onSkip?() }
    }

    override func cancelOperation(_ sender: Any?) {
        onSkip?()
    }
}

/// What a cover shows: the screen behind it, blurred and dimmed, and in the
/// middle a countdown ring, "Look away", and Skip.
final class BreakView: NSView {
    var onSkip: (() -> Void)?
    /// Shown as 45, or 1:30 from a minute up.
    var seconds = 0 {
        didSet {
            countLabel.stringValue = seconds < 60 ? "\(seconds)" : String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
    }

    private let countLabel = NSTextField(labelWithString: "")
    private let ring = CAShapeLayer()

    init(frame: NSRect, length: TimeInterval, chime: Bool) {
        super.init(frame: frame)
        appearance = NSAppearance(named: .darkAqua)
        addSubview(Self.backdrop(frame: bounds))
        let dim = NSView(frame: bounds)
        dim.wantsLayer = true
        dim.layer?.backgroundColor = NSColor(white: 0, alpha: 0.3).cgColor
        dim.autoresizingMask = [.width, .height]
        addSubview(dim)

        // The countdown: a ring that runs down, with the seconds inside.
        let side: CGFloat = 168, lineWidth: CGFloat = 8
        let dial = NSView()
        dial.wantsLayer = true
        let path = CGMutablePath()
        path.addArc(center: CGPoint(x: side / 2, y: side / 2), radius: side / 2 - lineWidth,
                    startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi, clockwise: true)
        let track = CAShapeLayer()
        for (layer, alpha) in [(track, 0.16), (ring, 0.92)] {
            layer.frame = CGRect(x: 0, y: 0, width: side, height: side)
            layer.path = path
            layer.fillColor = nil
            layer.strokeColor = NSColor(white: 1, alpha: alpha).cgColor
            layer.lineWidth = lineWidth
            layer.lineCap = .round
            dial.layer?.addSublayer(layer)
        }
        let countdown = CABasicAnimation(keyPath: "strokeEnd")
        countdown.fromValue = 1
        countdown.toValue = 0
        countdown.duration = length
        countdown.timingFunction = CAMediaTimingFunction(name: .linear)
        ring.strokeEnd = 0
        ring.add(countdown, forKey: "countdown")

        countLabel.font = Self.rounded(NSFont.monospacedDigitSystemFont(ofSize: 54, weight: .medium))
        countLabel.textColor = .white
        countLabel.alignment = .center
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        dial.addSubview(countLabel)

        let title = NSTextField(labelWithString: "Look away")
        title.font = Self.rounded(NSFont.systemFont(ofSize: 42, weight: .semibold))
        title.textColor = .white
        let subtitle = NSTextField(labelWithString: "Rest your eyes on something far away until "
            + (chime ? "you hear the chime." : "your screen comes back."))
        subtitle.font = NSFont.systemFont(ofSize: 17)
        subtitle.textColor = NSColor(white: 1, alpha: 0.75)
        subtitle.alignment = .center

        let skip = FirstClickButton(title: "Skip", target: self, action: #selector(skipPressed))
        skip.bezelStyle = .push
        skip.controlSize = .large
        skip.keyEquivalent = "\u{1b}"
        // With keyboard navigation on (System Settings ▸ Keyboard), it would
        // get the keyboard, and the next space you type would press it.
        skip.refusesFirstResponder = true

        let stack = NSStackView(views: [dial, title, subtitle, skip])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 14
        stack.setCustomSpacing(34, after: dial)
        stack.setCustomSpacing(36, after: subtitle)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -48),
            dial.widthAnchor.constraint(equalToConstant: side),
            dial.heightAnchor.constraint(equalToConstant: side),
            countLabel.centerXAnchor.constraint(equalTo: dial.centerXAnchor),
            countLabel.centerYAnchor.constraint(equalTo: dial.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    @objc private func skipPressed() {
        onSkip?()
    }

    private static func rounded(_ font: NSFont) -> NSFont {
        font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: font.pointSize) } ?? font
    }

    /// What's behind the cover, blurred. Debug builds can show a made-up
    /// backdrop instead (YONDER_DEV_SAMPLE), for pictures that show nobody's
    /// screen.
    private static func backdrop(frame: NSRect) -> NSView {
        #if DEBUG
        if ProcessInfo.processInfo.environment["YONDER_DEV_SAMPLE"] != nil {
            let sample = NSView(frame: frame)
            sample.wantsLayer = true
            let gradient = CAGradientLayer()
            gradient.colors = [NSColor(red: 0.16, green: 0.24, blue: 0.42, alpha: 1).cgColor,
                               NSColor(red: 0.30, green: 0.52, blue: 0.62, alpha: 1).cgColor,
                               NSColor(red: 0.86, green: 0.66, blue: 0.56, alpha: 1).cgColor]
            gradient.startPoint = CGPoint(x: 0, y: 0)
            gradient.endPoint = CGPoint(x: 1, y: 1)
            sample.layer = gradient
            sample.autoresizingMask = [.width, .height]
            return sample
        }
        #endif
        let blur = NSVisualEffectView(frame: frame)
        blur.material = .fullScreenUI
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.autoresizingMask = [.width, .height]
        return blur
    }
}

/// A button that works on the first click, even on a cover that isn't the
/// key window (another display's).
private final class FirstClickButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
