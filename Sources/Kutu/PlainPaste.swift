import AppKit
import Carbon

/// Kopyalanan yazıyı biçimsiz yapıştırır (renk, yazı tipi, bağlantı gider).
enum PlainPaste {
    enum Outcome { case pasted, onlyStripped, noText }

    static func run() -> Outcome {
        let pb = NSPasteboard.general
        guard let text = pb.string(forType: .string), !text.isEmpty else { return .noText }
        pb.clearContents()
        pb.setString(text, forType: .string)
        // Öndeki uygulamaya ⌘V göndermek Erişilebilirlik izni ister; yoksa yazı panoda düz hâlde hazır.
        return sendPaste() ? .pasted : .onlyStripped
    }

    static func sendPaste(to pid: pid_t? = nil) -> Bool {
        let key = CGKeyCode(kVK_ANSI_V)
        guard AXIsProcessTrusted(), let src = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = .maskCommand
            if let pid { event.postToPid(pid) } else { event.post(tap: .cghidEventTap) }
        }
        return true
    }
}
