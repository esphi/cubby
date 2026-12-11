import AppKit
import ApplicationServices
import CoreAudio
import AudioToolbox

/// Ses ve parlaklık tuşlarını yakalar, seviyeyi notch'ta gösterir (macOS'un kendi göstergesi yerine).
/// Erişilebilirlik izni ister. Ayarlayamadığı her şeyde (HDMI sesi, harici ekran) tuş macOS'a geçer.
@MainActor
final class Levels: ObservableObject {
    enum Kind { case volume, brightness }
    struct Level: Equatable { var kind: Kind; var value: Double; var muted = false }

    @Published private(set) var shown: Level?
    @Published private(set) var trusted = AXIsProcessTrusted()
    /// Panel açıkken ya da metin akarken gösterecek yer yok: tuşa karışma.
    var canShow: () -> Bool = { true }

    private var enabled = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var hide: DispatchWorkItem?
    private var observer: NSObjectProtocol?

    init() {
        // İzin verilince/alınınca macOS bu haberi yayar; değer bir an sonra güncellenir.
        observer = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { MainActor.assumeIsolated { self?.refresh() } }
        }
    }

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        refresh()
    }

    /// İzin penceresini açar (bir kez kullanıcı isteyince).
    static func askPermission() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private func refresh() {
        let ok = AXIsProcessTrusted()
        if ok != trusted { trusted = ok }
        if enabled && ok { install() } else { remove() }
    }

    private func install() {
        guard tap == nil else { return }
        let mask = CGEventMask(1 << 14) // NX_SYSDEFINED: ortam tuşları
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, info in
            guard let info else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<Levels>.fromOpaque(info).takeUnretainedValue()
            let swallow = MainActor.assumeIsolated { me.handle(type, event) }
            return swallow ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func remove() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            return false
        }
        guard type.rawValue == 14, let e = NSEvent(cgEvent: event), e.subtype.rawValue == 8 else { return false }
        let key = (e.data1 & 0xFFFF0000) >> 16, down = (e.data1 & 0xFF00) >> 8 == 0x0A
        let option = e.modifierFlags.contains(.option), shift = e.modifierFlags.contains(.shift)
        // Yalnız ⌥: macOS'ta ilgili Sistem Ayarı'nı açar, ona bırak.
        guard [0, 1, 2, 3, 7].contains(key), option == shift, canShow() else { return false }
        let step = option && shift ? 1.0 / 64 : 1.0 / 16
        switch key {
        case 0, 1:
            guard let v = Self.volume() else { return false }
            guard down else { return true }
            let new = Self.stepped(v, by: key == 0 ? step : -step)
            guard Self.setVolume(new) else { return false }
            Self.setMuted(new == 0)
            show(Level(kind: .volume, value: new, muted: new == 0))
        case 7:
            guard let v = Self.volume(), let m = Self.muted() else { return false }
            guard down else { return true }
            Self.setMuted(!m)
            show(Level(kind: .volume, value: v, muted: !m))
        default:
            guard let b = Brightness.get() else { return false }
            guard down else { return true }
            let new = Self.stepped(b, by: key == 2 ? step : -step)
            guard Brightness.set(new) else { return false }
            show(Level(kind: .brightness, value: new))
        }
        return true
    }

    /// Bir sonraki basamağa oturur: %43'ten yukarı basınca %43,75, sonra %50.
    nonisolated static func stepped(_ v: Double, by step: Double) -> Double {
        let n = v / abs(step)
        let next = step > 0 ? (n + 0.01).rounded(.down) + 1 : (n - 0.01).rounded(.up) - 1
        return min(1, max(0, next * abs(step)))
    }

    func show(_ l: Level) {
        shown = l
        hide?.cancel()
        let w = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.shown = nil } }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: w)
    }

    // MARK: Ses (CoreAudio)

    nonisolated private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    }

    nonisolated private static func output() -> AudioDeviceID? {
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        return AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr && id != 0 ? id : nil
    }

    nonisolated static func volume() -> Double? {
        guard let d = output() else { return nil }
        var v = Float32(0), size = UInt32(MemoryLayout<Float32>.size), a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &v) == noErr ? Double(v) : nil
    }

    nonisolated static func setVolume(_ v: Double) -> Bool {
        guard let d = output() else { return false }
        var f = Float32(v), a = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        return AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &f) == noErr
    }

    nonisolated static func muted() -> Bool? {
        guard let d = output() else { return nil }
        var m = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size), a = address(kAudioDevicePropertyMute)
        return AudioObjectGetPropertyData(d, &a, 0, nil, &size, &m) == noErr ? m != 0 : nil
    }

    nonisolated static func setMuted(_ on: Bool) {
        guard let d = output() else { return }
        var m: UInt32 = on ? 1 : 0, a = address(kAudioDevicePropertyMute)
        AudioObjectSetPropertyData(d, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
    }
}

/// Dahili ekranın parlaklığı. Apple'ın herkese açık bir API'si yok; DisplayServices bulunamazsa özellik susar, tuş macOS'a geçer.
enum Brightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    nonisolated(unsafe) private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let getter: Get? = lib.flatMap { dlsym($0, "DisplayServicesGetBrightness") }.map { unsafeBitCast($0, to: Get.self) }
    private static let setter: Set? = lib.flatMap { dlsym($0, "DisplayServicesSetBrightness") }.map { unsafeBitCast($0, to: Set.self) }

    private static var display: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), n: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 && CGDisplayIsActive($0) != 0 }
    }

    static func get() -> Double? {
        guard let display, let getter else { return nil }
        var v: Float = 0
        return getter(display, &v) == 0 ? Double(v) : nil
    }

    static func set(_ v: Double) -> Bool {
        guard let display, let setter else { return false }
        return setter(display, Float(v)) == 0
    }
}
