import AppKit

if CommandLine.arguments.contains("--claude-izin") {
    let output = ClaudePermissionWire.hookOutput()
    if !output.isEmpty { try? FileHandle.standardOutput.write(contentsOf: output) }
    exit(0)
}

MainActor.assumeIsolated {
    if PreviewRenderer.runCubbyOnly() { exit(0) }
    Migration.run() // Store'dan önce
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    // Menü çubuğu uygulamasının Düzen menüsü yok ve notch paneli uygulamayı öne almıyor;
    // ⌘X/C/V/A/Z, ⇧⌘Z metin kutusuna buradan iletilir, yoksa yapıştırma çalışmaz.
    let duzen = ["x": "cut:", "c": "copy:", "v": "paste:", "a": "selectAll:", "z": "undo:"]
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
        let m = e.modifierFlags.intersection([.command, .shift, .option, .control])
        let k = e.charactersIgnoringModifiers?.lowercased() ?? ""
        let sel = m == .command ? duzen[k] : (m == [.command, .shift] && k == "z" ? "redo:" : nil)
        if let sel, NSApp.sendAction(Selector(sel), to: nil, from: nil) { return nil }
        return e
    }
    app.run()
}
