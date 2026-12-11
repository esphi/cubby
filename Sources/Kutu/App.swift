import AppKit
import Carbon
import Combine
import Sparkle
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?

    private(set) var controller: NotchController!
    private var statusItem: NSStatusItem!
    private var onboarding: OnboardingSession?
    private var menuActions: [MenuAction] = []
    private var langWatch: AnyCancellable?
    private var muteWatch: AnyCancellable?
    private weak var muteMenuItem: NSMenuItem?
    private var terminationSignals: [DispatchSourceSignal] = []
    /// GitHub sürümlerindeki appcast.xml'den güncelleme denetler (Info.plist: SUFeedURL, SUPublicEDKey).
    private var updater: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        controller = NotchController()
        terminationSignals = [SIGTERM, SIGINT].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            source.resume()
            return source
        }
        if PreviewRenderer.runIfRequested(controller) { return }
        // Yalnız paketlenmiş uygulamada: `swift run` ile çalışırken çerçeve ve imza yok.
        if Bundle.main.bundleURL.pathExtension == "app" {
            updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
        if MusicDemo.match { controller.matches.previewLive() }
        controller.show()
        if !CommandLine.arguments.contains("--onizle") {
            controller.claudePermissions.start(controller, demo: CommandLine.arguments.contains("--test-izin"))
        }
        setupStatusItem()
        setupHotKeys()
        controller.windowSnap.registerShortcuts()
        let args = CommandLine.arguments
        if let step = OnboardingFlow.requestedStep(in: args) {
            showIntro(startAt: step)
        } else if !UserDefaults.standard.bool(forKey: "kurulumBitti") {
            showIntro()
        }
        // Geliştirme: `--test-sec <resim>` seçim panelini, `--test-seviye` ses çubuğunu açar.
        if let i = args.firstIndex(of: "--test-sec"), i + 1 < args.count { controller.picker.load(URL(fileURLWithPath: args[i + 1])) }
        // `--test-ac <sekme>`: paneli fareye dokunmadan 6 sn açar.
        if let i = args.firstIndex(of: "--test-ac"), i + 1 < args.count, let t = PanelTab(rawValue: args[i + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.controller.tab = t; self.controller.setPinned(true); if args.contains("--test-ayar") { self.controller.openSettings() } }
            DispatchQueue.main.asyncAfter(deadline: .now() + 9) { self.controller.setPinned(false) }
        }
        if args.contains("--test-cam") {
            let old = controller.store.settings.tema
            controller.store.settings.tema = "cam"
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { self.controller.store.settings.tema = old }
        }
        if args.contains("--test-uyanik") { controller.awake.start(minutes: nil) }
        if args.contains("--test-seviye") {
            for i in 0..<8 { DispatchQueue.main.asyncAfter(deadline: .now() + 3 + Double(i)) { self.controller.levels.show(.init(kind: i < 4 ? .volume : .brightness, value: 0.62)) } }
        }
        // Uykudan dönünce ya da ekran değişince yerine otur.
        let wnc = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            wnc.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.controller.screenChanged() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.musicRhythm.shutdown()
        controller?.claudePermissions.stop()
        controller.privacy.restoreOwnedMutes()
        controller.privacy.stop()
        Store.shared.saveNow()
        controller.screenTime.finish()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Cubby")
        buildMenu()
        muteWatch = controller.privacy.$micMuted.removeDuplicates().sink { [weak self] muted in
            self?.muteMenuItem?.title = muted ? L("Mikrofonu aç") : L("Mikrofonu kapat")
        }
        // Dil değişince menü ve pencere başlıkları yeniden kurulsun.
        langWatch = Store.shared.$settings
            .map(\.arayuzDili)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.buildMenu()
                    }
                }
            }
    }

    private func buildMenu() {
        menuActions.removeAll()
        let menu = NSMenu()
        menu.addItem(item(L("Paneli aç"), key: "") { [weak self] in self?.controller.setPinned(true) })
        menu.addItem(item(L("Pano geçmişi"), key: "") { [weak self] in self?.controller.openPanel(.pano) })
        menu.addItem(item(L("Hızlı yakala"), key: "") { [weak self] in self?.controller.quickCapture() })
        menu.addItem(item(L("Ekrandan yazı al"), key: "") { [weak self] in self?.controller.picker.start() })
        menu.addItem(item(L("Metni başlat / duraklat"), key: "") { [weak self] in self?.controller.togglePrompter() })
        menu.addItem(item(L("Teleprompter'ı kapat"), key: "") { [weak self] in self?.controller.stopPrompter() })
        let mute = item(controller.privacy.muteTitle, key: "") { [weak self] in self?.controller.privacy.toggleMute() }
        muteMenuItem = mute
        menu.addItem(mute)
        menu.addItem(.separator())
        menu.addItem(item(L("Ayarlar…"), key: ",") { [weak self] in self?.showSettings() })
        menu.addItem(item(L("Tanıtımı göster"), key: "") { [weak self] in self?.showIntro() })
        menu.addItem(item(L("Güncellemeleri denetle…"), key: "") { [weak self] in self?.updater?.checkForUpdates(nil) })
        menu.addItem(.separator())
        menu.addItem(item(L("Cubby'den çık"), key: "q") { NSApp.terminate(nil) })
        statusItem.menu = menu
    }

    private func item(_ title: String, key: String, _ action: @escaping () -> Void) -> NSMenuItem {
        let a = MenuAction(action)
        menuActions.append(a)
        let i = NSMenuItem(title: title, action: #selector(MenuAction.run), keyEquivalent: key)
        i.target = a
        return i
    }

    private func setupHotKeys() {
        // ⌃⌥: Finder ve tarayıcı kısayollarıyla (⌥⌘V taşı, ⌥⌘P yol çubuğu) çakışmaz.
        let mods = controlKey | optionKey
        HotKeys.register(id: 1, keyCode: kVK_ANSI_P, modifiers: mods) { [weak self] in self?.controller.togglePrompter() }
        HotKeys.register(id: 2, keyCode: kVK_ANSI_Period, modifiers: mods) { [weak self] in self?.controller.stopPrompter() }
        // Türkçe Q klavyede "." ABD'deki "/" tuşunun yerinde; ikisi de durdursun.
        // shortcut: yalnız ABD ve Türkçe Q düzenini kapsar, başka düzende "." başka tuştaysa UCKeyTranslate ile bulunmalı.
        HotKeys.register(id: 10, keyCode: kVK_ANSI_Slash, modifiers: mods) { [weak self] in self?.controller.stopPrompter() }
        HotKeys.register(id: 3, keyCode: kVK_UpArrow, modifiers: mods) { [weak self] in self?.controller.prompter.nudge(-1) }
        HotKeys.register(id: 4, keyCode: kVK_DownArrow, modifiers: mods) { [weak self] in self?.controller.prompter.nudge(1) }
        HotKeys.register(id: 5, keyCode: kVK_ANSI_V, modifiers: mods) { [weak self] in self?.controller.openClipboard() }
        HotKeys.register(id: 6, keyCode: kVK_ANSI_N, modifiers: mods) { [weak self] in self?.controller.quickCapture() }
        HotKeys.register(id: 7, keyCode: kVK_ANSI_S, modifiers: mods) { [weak self] in self?.controller.picker.start() }
        HotKeys.register(id: 8, keyCode: kVK_ANSI_V, modifiers: mods | shiftKey) { [weak self] in self?.controller.plainPaste() }
        HotKeys.register(id: 9, keyCode: kVK_ANSI_M, modifiers: mods) { [weak self] in self?.controller.privacy.toggleMute() }
    }

    func showIntro(startAt: OnboardingFlow.Step? = nil) {
        if let onboarding {
            onboarding.bringForward()
            return
        }
        let session = OnboardingSession(controller: controller, startAt: startAt) { [weak self] in
            self?.onboarding = nil
        }
        onboarding = session
        session.start()
    }

    func showSettings() { controller.openSettings() }
}

final class MenuAction: NSObject {
    private let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run() { action() }
}
