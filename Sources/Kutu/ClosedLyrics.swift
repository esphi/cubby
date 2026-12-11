import AppKit
import Combine

@MainActor
final class ClosedLyrics: ObservableObject {
    @Published private(set) var line: String?
    private var timer: Timer?
    private var subscriptions = Set<AnyCancellable>()

    func watch(controller: NotchController) {
        let media = controller.media
        let workspace = NSWorkspace.shared.notificationCenter
        let playback = Publishers.CombineLatest3(media.$lyrics, media.$playing, media.$positionDate).map { _ in () }
        let settings = controller.store.$settings.map(\.sozSeridi).removeDuplicates().map { _ in () }
        let text = controller.prompter.$active.map { _ in () }
        let space = workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification).map { _ in () }
        let front = workspace.publisher(for: NSWorkspace.didActivateApplicationNotification).map { _ in () }
        let wake = workspace.publisher(for: NSWorkspace.didWakeNotification).map { _ in () }
        Publishers.MergeMany([playback.eraseToAnyPublisher(), settings.eraseToAnyPublisher(), text.eraseToAnyPublisher(),
                              space.eraseToAnyPublisher(), front.eraseToAnyPublisher(), wake.eraseToAnyPublisher()])
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak controller] in
                if let controller { self?.update(controller) }
            }
            .store(in: &subscriptions)
    }

    private func update(_ controller: NotchController) {
        timer?.invalidate()
        timer = nil
        let media = controller.media
        guard controller.store.settings.sozSeridi, !controller.prompter.active,
              !media.lyrics.isEmpty, !Self.frontWindowIsFullScreen() else {
            if line != nil { line = nil }
            return
        }
        let position = media.position
        let text = media.currentLyric(at: position)
        if text != line { line = text }
        guard media.playing,
              let next = media.lyrics.first(where: { $0.time > position + 0.25 }),
              media.track.map({ $0.duration <= 0 || next.time <= $0.duration }) == true else { return }
        let timer = Timer(timeInterval: max(0.01, next.time - position - 0.25), repeats: false) { [weak self, weak controller] _ in
            MainActor.assumeIsolated {
                if let controller { self?.update(controller) }
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private static func frontWindowIsFullScreen() -> Bool {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return false }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        var window: CFTypeRef?
        var full: CFTypeRef?
        if AXIsProcessTrusted(),
           AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &window) == .success,
           let window, CFGetTypeID(window) == AXUIElementGetTypeID(),
           AXUIElementCopyAttributeValue(window as! AXUIElement, "AXFullScreen" as CFString, &full) == .success,
           let value = full as? Bool {
            return value
        }
        // Erişilebilirlik kapalıysa pencere kimliği ve boyutu yine okunabilir.
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        let displays = NSScreen.screens.compactMap { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value }
        return windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == pid,
                  window[kCGWindowLayer as String] as? Int == 0,
                  let raw = window[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: raw as CFDictionary) else { return false }
            return displays.contains { CGDisplayBounds($0).insetBy(dx: 1, dy: 1).intersection(frame) == CGDisplayBounds($0).insetBy(dx: 1, dy: 1) }
        }
    }
}
