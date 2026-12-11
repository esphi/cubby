import AppKit
import Carbon
import Combine

@MainActor
final class ClipboardKeyboard {
    enum Command { case move(Int), paste(index: Int?, plain: Bool) }

    let commands = PassthroughSubject<Command, Never>()
    private var target: Target?
    private var activation: AnyCancellable?
    private var switched = false
    private var generation = 0

    private struct Target {
        let app: NSRunningApplication
        let field: AXUIElement?
        let secure: Bool
    }

    func begin() {
        cancel()
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else { return }
        let field = Self.focusedField(in: app.processIdentifier)
        target = Target(app: app, field: field, secure: IsSecureEventInputEnabled() || Self.isSecure(field))
        activation = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] notification in
                guard let pid = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier,
                      pid != app.processIdentifier, pid != getpid() else { return }
                self?.switched = true
            }
    }

    func cancel() {
        generation += 1
        activation = nil
        target = nil
        switched = false
    }

    func restoreAndPaste(changeCount: Int?, panel: NSPanel?, feedback: @escaping (String) -> Void) {
        guard let target else { return }
        let generation = self.generation
        let pid = target.app.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if front == getpid(), !switched { target.app.activate() }
        Task { @MainActor [weak self] in
            for _ in 0..<20 {
                guard let self, self.generation == generation else { return }
                let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
                if self.switched || target.app.isTerminated || (front != pid && front != getpid() && front != nil) { break }
                if front == pid, panel?.isKeyWindow != true {
                    defer { self.cancel() }
                    guard let changeCount else { return }
                    guard !target.secure, !IsSecureEventInputEnabled(),
                          NSPasteboard.general.changeCount == changeCount else { return }
                    guard AXIsProcessTrusted() else {
                        feedback(L("Kopyalandı, ⌘V ile yapıştır"))
                        return
                    }
                    guard let original = target.field, let current = Self.focusedField(in: pid),
                          CFEqual(original, current), !Self.isSecure(current),
                          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                          !IsSecureEventInputEnabled(), NSPasteboard.general.changeCount == changeCount else { return }
                    if !PlainPaste.sendPaste(to: pid) { feedback(L("Kopyalandı, ⌘V ile yapıştır")) }
                    return
                }
                try? await Task.sleep(for: .milliseconds(25))
            }
            if self?.generation == generation { self?.cancel() }
        }
    }

    private static func focusedField(in pid: pid_t) -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func isSecure(_ field: AXUIElement?) -> Bool {
        guard let field else { return false }
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &role)
        return role as? String == kAXSecureTextFieldSubrole
    }
}

extension NotchController {
    func openClipboard() {
        guard !prompter.active, claudePermissions.current == nil, panel != nil else { return }
        if clipboardKeyboardOpen {
            closeClipboard()
            return
        }
        clipboardKeyboard.begin()
        clipboard.checkNow()
        openPanel(.pano, toggle: false)
        clipboardKeyboardOpen = true
    }

    func closeClipboard(changeCount: Int? = nil) {
        dismissClipboardPanel()
        clipboardKeyboard.restoreAndPaste(changeCount: changeCount, panel: panel) { [weak self] text in
            self?.flash(text, seconds: 5, whileHovering: true)
        }
    }

    func clipboardKey(_ event: NSEvent) -> Bool {
        guard clipboardKeyboardOpen, tab == .pano, expanded else { return false }
        if (panel.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
        if event.keyCode == 53 {
            closeClipboard()
            return true
        }
        guard !overlayOpen else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers == .command, let key = event.charactersIgnoringModifiers,
           let number = Int(key), (1...9).contains(number) {
            clipboardKeyboard.commands.send(.paste(index: number - 1, plain: false))
            return true
        }
        switch (event.keyCode, modifiers) {
        case (126, []): clipboardKeyboard.commands.send(.move(-1))
        case (125, []): clipboardKeyboard.commands.send(.move(1))
        case (36, []), (76, []), (36, .shift), (76, .shift):
            clipboardKeyboard.commands.send(.paste(index: nil, plain: modifiers == .shift))
        default: return false
        }
        return true
    }
}
