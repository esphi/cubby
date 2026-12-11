import AppKit
import Combine
import SwiftUI

@MainActor
final class ClaudePermissionCards: ObservableObject {
    @Published private(set) var pending: [ClaudePermissionSocket.Pending] = []
    @Published private(set) var error: String?
    @Published private(set) var removalFailed = false
    private let socket = ClaudePermissionSocket()
    private var demo: ClaudePermissionSocket.Pending?
    private var clickableAt: TimeInterval = .infinity
    private var prompterWatch: AnyCancellable?
    private weak var controller: NotchController?

    var current: ClaudePermissionRequest? { pending.first?.request }
    func canClick(at time: TimeInterval) -> Bool { time >= clickableAt }
    private var canShow: Bool {
        guard let controller, let panel = controller.panel else { return false }
        return !controller.prompter.active && panel.sharingType != .none
    }

    func start(_ controller: NotchController, demo: Bool) {
        self.controller = controller
        socket.shouldPresent = { [weak self] in
            guard let self else { return false }
            return self.controller?.store.settings.claudeIzin == true && self.canShow
        }
        socket.onChange = { [weak self] in self?.show($0) }
        prompterWatch = controller.prompter.$active.sink { [weak self] active in
            if active { self?.dropPending() }
        }
        if demo {
            if canShow, let sample = ClaudePermissionRequest(Data(#"{"hook_event_name":"PermissionRequest","cwd":"/tmp/Cubby","tool_name":"Bash","tool_input":{"command":"swift test","description":"Cubby testlerini çalıştır"}} "#.utf8)) {
                let pending = ClaudePermissionSocket.Pending(request: sample, pid: 0)
                self.demo = pending
                show([pending])
            }
        } else if controller.store.settings.claudeIzin {
            configure(true, atStartup: true)
        }
    }

    func configure(_ enabled: Bool, atStartup: Bool = false) {
        guard let controller, let executable = Bundle.main.executableURL else { return }
        removalFailed = false
        let url = ClaudePermissionSettings.url
        let defaults = UserDefaults.standard
        let key = "claudeIzinKomutlari"
        var commands = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        let command = ClaudePermissionSettings.command(for: executable.path)

        if !enabled { socket.stop(); dropPending(); controller.store.settings.claudeIzin = false }
        do {
            if enabled, !socket.start() {
                error = L("Cubby izin bağlantısını açamadı.")
                return
            }
            let change: ClaudePermissionSettings.Change = atStartup ? .relocate : (enabled ? .install : .remove)
            try ClaudePermissionSettings.update(url, change: change, command: command, previous: commands[url.path])
            commands[url.path] = enabled ? command : nil
            defaults.set(commands, forKey: key)
            if enabled { controller.store.settings.claudeIzin = true }
            error = nil
        } catch ClaudePermissionSettings.Failure.json {
            if enabled { socket.stop() }
            removalFailed = !enabled
            error = L("Claude ayarları okunamadı. settings.json geçerli bir JSON değil.")
        } catch {
            if enabled { socket.stop() }
            removalFailed = !enabled
            self.error = L("Claude ayarları güvenli biçimde güncellenemedi.")
        }
    }

    func stop() { socket.stop(); dropPending() }

    private func dropPending() {
        socket.dropPending()
        demo = nil
        if !pending.isEmpty { show([]) }
    }

    private func show(_ cards: [ClaudePermissionSocket.Pending]) {
        let first = cards.first?.request.id
        let changed = first != current?.id
        pending = cards
        if changed {
            clickableAt = first == nil ? .infinity : ClaudePermissionWire.deadline(0.7)
            controller?.permissionCardChanged()
        }
    }

    func answer(_ id: UUID, _ decision: ClaudePermissionDecision?) {
        guard canClick(at: ProcessInfo.processInfo.systemUptime), canShow, let first = pending.first, first.request.id == id,
              !first.request.question || decision == nil else { return }
        let terminal = first.request.question ? Self.terminal(ancestorOf: first.pid) : nil
        if demo?.request.id == id {
            demo = nil
            show([])
        } else {
            socket.answer(id, decision)
        }
        if decision == nil {
            terminal?.bringToFront()
            if first.request.question, terminal == nil {
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal").first?.bringToFront()
            }
        }
    }

    private static func terminal(ancestorOf child: pid_t) -> NSRunningApplication? {
        var pid = child
        for _ in 0..<64 {
            guard pid > 1 else { return nil }
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular { return app }
            var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
            var info = kinfo_proc()
            var size = MemoryLayout<kinfo_proc>.size
            guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0,
                  size == MemoryLayout<kinfo_proc>.size, pid != info.kp_eproc.e_ppid else { return nil }
            pid = info.kp_eproc.e_ppid
        }
        return nil
    }
}

struct ClaudePermissionToggle: View {
    @ObservedObject var cards: ClaudePermissionCards
    @ObservedObject var store: Store

    var body: some View {
        Toggle(L("Claude'un izin isteğini çentikten cevapla"), isOn: Binding(
            get: { store.settings.claudeIzin },
            set: { cards.configure($0) }
        ))
        if let error = cards.error {
            Text(error).foregroundStyle(.red).font(.caption)
            if cards.removalFailed {
                Button(L("Hook'u kaldırmayı yeniden dene")) { cards.configure(false) }
            }
        }
    }
}

final class ClaudePermissionHost: NSHostingView<NotchRoot> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        if (window as? NotchPanel)?.permissionCard != nil { return true }
        return super.acceptsFirstMouse(for: event)
    }
}

struct ClaudePermissionCard: View {
    let request: ClaudePermissionRequest
    let count: Int
    let skin: CubbySkin
    let answer: (ClaudePermissionDecision?) -> Void
    @State private var ready = false
    @State private var reviewed = false
    @State private var more = false

    static let width: CGFloat = 576
    static let textHeight: CGFloat = 98

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                if !request.question {
                    CubbyLive(look: .init(mood: .idle, skin: skin), awake: false, animated: false)
                        .frame(width: 57, height: 36)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(3)
                                .background(.black, in: Circle())
                                .offset(x: 4, y: -2)
                        }
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(L(request.question ? "Claude soru soruyor" : "Claude izin istiyor")).font(.headline)
                    if !request.question {
                        Text(verbatim: request.cwd + " · " + request.tool)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                        if let description = request.description {
                            Text(verbatim: description).font(.caption).lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 8)
                if !request.question, count > 1 {
                    Text(verbatim: "1 / \(count)").monospacedDigit().font(.caption).foregroundStyle(.white.opacity(0.6))
                }
            }
            if !request.question {
                let header = [request.cwd, request.tool, request.description].compactMap { $0 }.joined(separator: "\n")
                ClaudePermissionText(text: header + "\n\n" + request.detail) { overflowing, atEnd in
                    more = overflowing
                    if atEnd { reviewed = true }
                }
                .frame(height: Self.textHeight)
                .background(RoundedRectangle(cornerRadius: 10).fill(Tone.well))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                HStack(spacing: 8) {
                    if more && !reviewed { Text(L("Devamı var")).font(.caption).foregroundStyle(.white.opacity(0.6)) }
                    Spacer()
                    Button(L("Terminalde cevapla")) { answer(nil) }
                        .focusable(false)
                    Button(L("Reddet")) { answer(.deny) }
                        .focusable(false)
                    Button(L("Bir kez izin ver")) { if reviewed { answer(.allow) } }
                        .disabled(!reviewed)
                        .focusable(false)
                }
                .disabled(!ready)
            } else {
                Button(L("Terminale git")) { answer(nil) }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .disabled(!ready)
                    .focusable(false)
            }
        }
        .buttonStyle(CubbyButton())
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.top, 7)
        .task {
            do {
                try await Task.sleep(for: .milliseconds(700))
                ready = true
            } catch {}
        }
    }
}

private struct ClaudePermissionText: NSViewRepresentable {
    let text: String
    let measure: (Bool, Bool) -> Void

    func makeNSView(context: Context) -> CodeScroll {
        let view = CodeScroll()
        view.measure = measure
        view.setText(text)
        return view
    }

    func updateNSView(_ view: CodeScroll, context: Context) {
        view.measure = measure
        if view.text != text { view.setText(text) }
    }

    final class CodeScroll: NSScrollView {
        private let storage: NSTextStorage
        private let code: NSTextView
        var measure: ((Bool, Bool) -> Void)?
        var text: String { storage.string }

        override init(frame: NSRect) {
            let storage = NSTextStorage()
            let manager = NSLayoutManager()
            let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
            manager.addTextContainer(container)
            storage.addLayoutManager(manager)
            self.storage = storage
            code = NSTextView(frame: .zero, textContainer: container)
            super.init(frame: frame)
            borderType = .noBorder
            hasVerticalScroller = true
            autohidesScrollers = true
            drawsBackground = false
            code.isEditable = false
            code.isSelectable = false
            code.drawsBackground = false
            code.textContainerInset = NSSize(width: 4, height: 3)
            code.isVerticallyResizable = true
            code.isHorizontallyResizable = false
            code.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            code.autoresizingMask = [.width]
            container.widthTracksTextView = true
            documentView = code
            contentView.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(checkPosition),
                                                   name: NSView.boundsDidChangeNotification, object: contentView)
        }

        convenience init() { self.init(frame: .zero) }
        required init?(coder: NSCoder) { nil }

        func setText(_ text: String) {
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byCharWrapping
            style.baseWritingDirection = .leftToRight
            style.minimumLineHeight = 15
            style.maximumLineHeight = 15
            storage.setAttributedString(NSAttributedString(string: text, attributes: [
                .paragraphStyle: style,
                .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
                .foregroundColor: NSColor.white
            ]))
            needsLayout = true
        }

        override func layout() {
            super.layout()
            if contentSize.width > 0, code.frame.width != contentSize.width {
                code.setFrameSize(NSSize(width: contentSize.width, height: max(code.frame.height, contentSize.height)))
            }
            checkPosition()
        }

        @objc private func checkPosition() {
            guard contentSize.width > 0, contentSize.height > 0,
                  let manager = code.layoutManager, let container = code.textContainer, container.size.width > 0 else { return }
            manager.ensureLayout(for: container)
            let height = max(manager.usedRect(for: container).maxY, manager.extraLineFragmentRect.maxY) + 2 * code.textContainerInset.height
            let visible = documentVisibleRect
            // SwiftUI durumu, yerleşim turunun ardından güncellenir.
            DispatchQueue.main.async { [weak self] in
                self?.measure?(height > visible.height, visible.maxY >= height - 0.5)
            }
        }
    }
}
