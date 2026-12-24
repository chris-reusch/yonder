import AppKit

/// Settings: how often a break comes, how long it lasts, how long away from
/// the keyboard and mouse counts as a rest, and whether a chime ends a
/// break. The controls are bound to the defaults, so a change applies at
/// once; there's nothing to save.
@MainActor
final class SettingsWindowController: NSWindowController {
    convenience init() {
        let window = SettingsWindow(contentRect: .zero, styleMask: [.titled, .closable],
                                    backing: .buffered, defer: false)
        window.title = "Yonder Settings"
        window.isReleasedWhenClosed = false
        self.init(window: window)
        window.contentView = Self.content()
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
    }

    func show() {
        #if DEBUG
        // With YONDER_DEV_BEHIND: under every window and without taking
        // focus, so a test can take its picture (screencapture -l).
        if ProcessInfo.processInfo.environment["YONDER_DEV_BEHIND"] != nil, let window {
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            window.orderFrontRegardless()
            Log.write("settings: window \(window.windowNumber)")
            return
        }
        #endif
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    private static func content() -> NSView {
        let grid = NSGridView(views: [
            row("Break every", Timings.everyKey, Timings.everyRange, step: 1, unit: "minutes"),
            row("Look away for", Timings.lengthKey, Timings.lengthRange, step: 5, unit: "seconds"),
            row("Start over after", Timings.awayKey, Timings.awayRange, step: 1, unit: "minutes away"),
            [NSTextField(labelWithString: "When a break ends"), chimeBox(), NSGridCell.emptyContentView],
        ])
        grid.mergeCells(inHorizontalRange: NSRange(location: 1, length: 2), verticalRange: NSRange(location: 3, length: 1))
        grid.rowSpacing = 10
        grid.columnSpacing = 8
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline

        let note = NSTextField(wrappingLabelWithString:
            "Time away from the keyboard and mouse rests your eyes too: after that long, "
            + "the next break is a full stretch away. Changes apply at once.")
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = grid.fittingSize.width

        let restore = NSButton(title: "Restore Defaults", target: nil, action: #selector(SettingsWindow.restoreDefaults))
        restore.bezelStyle = .push

        let stack = NSStackView(views: [grid, note, restore])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 16
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 24, bottom: 20, right: 24)
        note.widthAnchor.constraint(equalTo: grid.widthAnchor).isActive = true // lines up with the rows above
        return stack
    }

    private static func chimeBox() -> NSButton {
        let box = NSButton(checkboxWithTitle: "Play a chime", target: nil, action: nil)
        box.setAccessibilityLabel("Play a chime when a break ends")
        box.bind(.value, to: NSUserDefaultsController.shared, withKeyPath: "values.\(Timings.chimeKey)", options: nil)
        return box
    }

    /// A label, a number field and a stepper bound to `key`, and the unit.
    private static func row(_ title: String, _ key: String, _ range: ClosedRange<Int>, step: Double, unit: String) -> [NSView] {
        let defaults = NSUserDefaultsController.shared
        let path = "values.\(key)"

        let formatter = NumberFormatter()
        formatter.numberStyle = .none
        formatter.allowsFloats = false
        formatter.minimum = NSNumber(value: range.lowerBound)
        formatter.maximum = NSNumber(value: range.upperBound)
        let field = NSTextField()
        field.formatter = formatter
        field.alignment = .right
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 52).isActive = true
        field.bind(.value, to: defaults, withKeyPath: path, options: [.validatesImmediately: true])

        let stepper = NSStepper()
        stepper.minValue = Double(range.lowerBound)
        stepper.maxValue = Double(range.upperBound)
        stepper.increment = step
        stepper.valueWraps = false
        stepper.bind(.value, to: defaults, withKeyPath: path, options: nil)

        let pair = NSStackView(views: [field, stepper])
        pair.spacing = 4
        return [NSTextField(labelWithString: title), pair, NSTextField(labelWithString: unit)]
    }
}

/// Closes on Esc or ⌘W (an app that lives in the menu bar has no menu
/// with Close in it).
final class SettingsWindow: NSWindow {
    /// The field being typed in, if any.
    private var edited: NSTextField? {
        guard let editor = firstResponder as? NSTextView, editor.isFieldEditor else { return nil }
        return editor.delegate as? NSTextField
    }

    /// A number that's typed but not confirmed counts when the window closes,
    /// if it's one that can be used. Left in the field, it would be there the
    /// next time, looking as if it did.
    override func close() {
        if let field = edited, let typed = field.currentEditor()?.string {
            if field.formatter?.getObjectValue(nil, for: typed, errorDescription: nil) == true {
                makeFirstResponder(nil)
            } else {
                field.abortEditing()
            }
        }
        super.close()
    }

    /// Esc: drops what's being typed, and closes.
    override func cancelOperation(_ sender: Any?) {
        edited?.abortEditing()
        close()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @objc func restoreDefaults() {
        edited?.abortEditing() // so what's being typed doesn't come back
        for key in Timings.keys {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
