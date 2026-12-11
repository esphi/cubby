import Foundation
import IOKit.ps

/// Pil: şarja takılınca kısa gösterim, %10 altında uyarı.
@MainActor
final class Power: ObservableObject {
    @Published private(set) var percent = 100
    @Published private(set) var charging = false
    @Published private(set) var pluggedIn = false
    @Published private(set) var hasBattery = false
    /// Şarja yeni takıldı (birkaç saniye gösterilir).
    @Published private(set) var justPlugged = false

    private var source: CFRunLoopSource?
    private var hideWork: DispatchWorkItem?

    var low: Bool { hasBattery && !pluggedIn && percent <= 10 }

    init() {
        read(initial: true)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let me = Unmanaged<Power>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { me.read(initial: false) }
            }
        }, ctx)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
            source = src
        }
    }

    private func read(initial: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            hasBattery = true
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let p = max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : 0
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let wasPlugged = pluggedIn
            if p != percent { percent = p }
            if plugged != pluggedIn { pluggedIn = plugged }
            let ch = d[kIOPSIsChargingKey] as? Bool ?? false
            if ch != charging { charging = ch }
            if !initial, plugged, !wasPlugged { flashPlugged() }
            return
        }
    }

    private func flashPlugged() {
        justPlugged = true
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.justPlugged = false }
        }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: w)
    }
}
