import AppKit
import Carbon
import SwiftUI

enum SnapZone: CaseIterable {
    case left, right, full, topLeft, topRight, bottomLeft, bottomRight, middle

    var title: String {
        switch self {
        case .left: return L("Sol yarı")
        case .right: return L("Sağ yarı")
        case .full: return L("Tam")
        case .topLeft: return L("Sol üst")
        case .topRight: return L("Sağ üst")
        case .bottomLeft: return L("Sol alt")
        case .bottomRight: return L("Sağ alt")
        case .middle: return L("Orta üçte bir")
        }
    }

    /// Cocoa koordinatlarında, ekranın kullanılabilir alanı içinde.
    func frame(in visibleFrame: CGRect) -> CGRect {
        let f = visibleFrame
        let left = CGRect(x: f.minX, y: f.minY, width: f.width / 2, height: f.height)
        let right = left.offsetBy(dx: left.width, dy: 0)
        let quarter = CGRect(x: f.minX, y: f.minY, width: left.width, height: f.height / 2)
        switch self {
        case .left: return left
        case .right: return right
        case .full: return f
        case .topLeft: return quarter.offsetBy(dx: 0, dy: quarter.height)
        case .topRight: return quarter.offsetBy(dx: quarter.width, dy: quarter.height)
        case .bottomLeft: return quarter
        case .bottomRight: return quarter.offsetBy(dx: quarter.width, dy: 0)
        case .middle: return CGRect(x: f.minX + f.width / 3, y: f.minY, width: f.width / 3, height: f.height)
        }
    }
}

enum SnapCoordinates {
    static func axPoint(from point: CGPoint, primary: CGRect) -> CGPoint {
        CGPoint(x: point.x - primary.minX, y: primary.maxY - point.y)
    }

    static func cocoaPoint(from point: CGPoint, primary: CGRect) -> CGPoint {
        CGPoint(x: point.x + primary.minX, y: primary.maxY - point.y)
    }

    static func axFrame(from frame: CGRect, primary: CGRect) -> CGRect {
        CGRect(origin: axPoint(from: CGPoint(x: frame.minX, y: frame.maxY), primary: primary), size: frame.size)
    }

    static func cocoaFrame(from frame: CGRect, primary: CGRect) -> CGRect {
        CGRect(origin: cocoaPoint(from: CGPoint(x: frame.minX, y: frame.maxY), primary: primary), size: frame.size)
    }
}

/// Çizim ve bırakma aynı boşlukları ve hücreleri kullanır.
struct SnapLayout {
    let size: CGSize
    static let inset: CGFloat = 24
    private static let gap: CGFloat = 8
    private static let columns = 4

    func cell(_ index: Int) -> CGRect {
        let gap = Self.gap
        let columns = CGFloat(Self.columns)
        let width = (size.width - gap * (columns - 1)) / columns
        let height = (size.height - gap) / 2
        return CGRect(x: CGFloat(index % Self.columns) * (width + gap),
                      y: CGFloat(index / Self.columns) * (height + gap), width: width, height: height)
    }

    func zone(at point: CGPoint) -> SnapZone? {
        SnapZone.allCases.enumerated().first { cell($0.offset).contains(point) }?.element
    }
}

struct SnapTargets: View {
    let hovered: SnapZone?

    var body: some View {
        GeometryReader { geometry in
            let layout = SnapLayout(size: geometry.size)
            ZStack(alignment: .topLeading) {
                ForEach(Array(SnapZone.allCases.enumerated()), id: \.element) { index, zone in
                    let cell = layout.cell(index)
                    let active = hovered == zone
                    VStack(spacing: 9) {
                        diagram(zone)
                        Text(zone.title).font(.system(size: 14, weight: .semibold))
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(active ? Color.black : Color.white)
                    .frame(width: cell.width, height: cell.height)
                    .background(active ? Color(hex: "#7CC4FF") : .white.opacity(0.09),
                                in: RoundedRectangle(cornerRadius: 14))
                    .offset(x: cell.minX, y: cell.minY)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func diagram(_ zone: SnapZone) -> some View {
        let screen = CGRect(x: 0, y: 0, width: 42, height: 26)
        let tile = SnapCoordinates.axFrame(from: zone.frame(in: screen), primary: screen).insetBy(dx: 2, dy: 2)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).strokeBorder(.primary.opacity(0.6))
            RoundedRectangle(cornerRadius: 2).fill(.primary.opacity(0.75))
                .frame(width: tile.width, height: tile.height)
                .offset(x: tile.minX, y: tile.minY)
        }
        .frame(width: screen.width, height: screen.height)
        .accessibilityHidden(true)
    }
}

enum SnapShortcut: UInt32, CaseIterable, Identifiable {
    case left = 10, right, full, undo

    var id: UInt32 { rawValue }
    static let modifiers = controlKey | optionKey

    var keyCode: Int {
        switch self {
        case .left: kVK_LeftArrow
        case .right: kVK_RightArrow
        case .full: kVK_Return
        case .undo: kVK_Delete
        }
    }

    var keys: String {
        switch self {
        case .left: "⌃⌥←"
        case .right: "⌃⌥→"
        case .full: "⌃⌥↩"
        case .undo: "⌃⌥⌫"
        }
    }

    var zone: SnapZone? {
        switch self {
        case .left: .left
        case .right: .right
        case .full: .full
        case .undo: nil
        }
    }

    var title: String { zone?.title ?? L("Önceki konuma dön") }

    static func registrationFailures(
        _ register: (SnapShortcut) -> OSStatus
    ) -> [SnapShortcut: OSStatus] {
        var failures: [SnapShortcut: OSStatus] = [:]
        for shortcut in allCases {
            let status = register(shortcut)
            if status != noErr { failures[shortcut] = status }
        }
        return failures
    }
}

@MainActor
final class WindowSnap: ObservableObject {
    @Published private(set) var dragging = false
    @Published private(set) var hovered: SnapZone?

    private struct Sample {
        let window: AXUIElement
        let frame: CGRect
        let pointer: CGPoint
    }

    private struct Placement {
        let window: AXUIElement
        let frame: CGRect
    }

    @Published private(set) var shortcutFailures: [SnapShortcut: OSStatus] = [:]
    var onPermissionMissing: () -> Void = {}
    private var permissionRequested = false

    private var dragEnabled = false
    private var mouseStart: CGPoint?
    private var sample: Sample?
    private var dragged: Placement?
    private var history: [Placement] = []
    private var wasOverNotch = false
    private var lastSampleTime: TimeInterval = -.infinity
    private var operation = 0

    func registerShortcuts() {
        shortcutFailures = SnapShortcut.registrationFailures { shortcut in
            HotKeys.register(id: shortcut.id, keyCode: shortcut.keyCode, modifiers: SnapShortcut.modifiers) { [weak self] in
                self?.shortcut(shortcut.zone)
            }
        }
    }

    func setDragEnabled(_ enabled: Bool) {
        guard dragEnabled != enabled else { return }
        dragEnabled = enabled
        if !enabled {
            operation += 1
            resetDrag()
        }
    }

    func mouseDown(at point: CGPoint) {
        guard dragEnabled else { return }
        resetDrag()
        mouseStart = point
    }

    func mouseDragged(to point: CGPoint, notch: CGRect, targets: CGRect) {
        guard dragEnabled, let start = mouseStart else { return }
        if dragging {
            updateTarget(point, in: targets)
            return
        }
        // AX sorguları yalnız çentiğe yaklaşan, gerçek bir sürüklemede yapılır.
        guard let primary = NSScreen.screens.first?.frame else { return }
        let overNotch = notch.contains(point)
        let entered = overNotch && !wasOverNotch
        wasOverNotch = overNotch
        let time = ProcessInfo.processInfo.systemUptime
        guard time - lastSampleTime >= 0.07 || entered else { return }
        lastSampleTime = time
        if dragged == nil {
            guard let window = sample?.window ?? focusedWindow(), let frame = Self.frame(of: window) else {
                sample = nil
                return
            }
            let cursor = SnapCoordinates.axPoint(from: point, primary: primary)
            let grabX = cursor.x - frame.minX
            let grabY = cursor.y - frame.minY
            guard (-8...frame.width + 8).contains(grabX), (-8...64).contains(grabY) else {
                sample = nil
                return
            }
            if let before = sample {
                let dx = cursor.x - before.pointer.x
                let dy = cursor.y - before.pointer.y
                let wx = frame.minX - before.frame.minX
                let wy = frame.minY - before.frame.minY
                if hypot(wx, wy) >= 4, hypot(wx - dx, wy - dy) <= 24, before.frame.size == frame.size {
                    let press = SnapCoordinates.axPoint(from: start, primary: primary)
                    let original = frame.offsetBy(dx: press.x - cursor.x, dy: press.y - cursor.y)
                    dragged = Placement(window: window, frame: original)
                }
            }
            sample = Sample(window: window, frame: frame, pointer: cursor)
        }
        if dragged != nil, overNotch {
            dragging = true
            updateTarget(point, in: targets)
        }
    }

    func mouseUp(at point: CGPoint, targets: CGRect, screen: NSScreen?, canSnap: Bool) {
        defer { resetDrag() }
        guard dragEnabled, canSnap, dragging, let screen, let dragged, let zone = target(point, in: targets),
              let primary = NSScreen.screens.first?.frame else { return }
        let frame = SnapCoordinates.axFrame(from: zone.frame(in: screen.visibleFrame), primary: primary)
        schedulePlacement(dragged, frame: frame)
    }

    private func resetDrag() {
        mouseStart = nil
        sample = nil
        dragged = nil
        wasOverNotch = false
        lastSampleTime = -.infinity
        if dragging { dragging = false }
        if hovered != nil { hovered = nil }
    }

    private func target(_ point: CGPoint, in targets: CGRect) -> SnapZone? {
        SnapLayout(size: targets.size).zone(at: CGPoint(x: point.x - targets.minX, y: targets.maxY - point.y))
    }

    private func updateTarget(_ point: CGPoint, in targets: CGRect) {
        let zone = target(point, in: targets)
        if zone != hovered { hovered = zone }
    }

    func shortcut(_ zone: SnapZone?) {
        guard AXIsProcessTrusted() else {
            onPermissionMissing()
            if !permissionRequested {
                permissionRequested = true
                Levels.askPermission()
            }
            return
        }
        guard let window = focusedWindow() else { return }
        operation += 1
        guard let zone else {
            guard let index = history.lastIndex(where: { CFEqual($0.window, window) }) else { return }
            if Self.place(window, in: history[index].frame)?.moved == true { history.remove(at: index) }
            return
        }
        guard let frame = Self.frame(of: window), let primary = NSScreen.screens.first?.frame else { return }
        let cocoa = SnapCoordinates.cocoaFrame(from: frame, primary: primary)
        let screens = NSScreen.screens
        let screen = screens.max { overlap($0.frame, cocoa) < overlap($1.frame, cocoa) }
        guard let screen = screen.flatMap({ overlap($0.frame, cocoa) > 0 ? $0 : nil }) ?? NSScreen.main else { return }
        let goal = SnapCoordinates.axFrame(from: zone.frame(in: screen.visibleFrame), primary: primary)
        if Self.place(window, in: goal)?.moved == true { remember(Placement(window: window, frame: frame)) }
    }

    private func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }

    private func remember(_ placement: Placement) {
        history.removeAll { CFEqual($0.window, placement.window) }
        history.append(placement)
        if history.count > 32 { history.removeFirst() }
    }

    private func schedulePlacement(_ previous: Placement, frame: CGRect) {
        operation += 1
        let ticket = operation
        // macOS'un kenar döşemesine önce yerleşmesi için zaman ver.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, self.operation == ticket,
                  let applied = Self.place(previous.window, in: frame) else { return }
            if applied.moved { self.remember(previous) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.operation == ticket else { return }
                if let actual = Self.frame(of: previous.window) {
                    let positionMatches = hypot(actual.minX - frame.minX, actual.minY - frame.minY) <= 1
                    let sizeMatches = !applied.resizable || hypot(actual.width - frame.width, actual.height - frame.height) <= 1
                    if positionMatches && sizeMatches { return }
                }
                if Self.place(previous.window, in: frame)?.moved == true && !applied.moved {
                    self.remember(previous)
                }
            }
        }
    }

    private func focusedWindow() -> AXUIElement? {
        guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != getpid() else { return nil }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.2)
        guard let value = Self.attribute(app, kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let window = value as! AXUIElement
        AXUIElementSetMessagingTimeout(window, 0.2)
        return Self.isFullScreen(window) ? nil : window
    }

    private static func isFullScreen(_ window: AXUIElement) -> Bool {
        attribute(window, "AXFullScreen") as? Bool == true
    }

    private static func attribute(_ window: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(window, name as CFString, &value) == .success ? value : nil
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let point = attribute(window, kAXPositionAttribute), CFGetTypeID(point) == AXValueGetTypeID(),
              AXValueGetValue(point as! AXValue, .cgPoint, &origin),
              let dimensions = attribute(window, kAXSizeAttribute), CFGetTypeID(dimensions) == AXValueGetTypeID(),
              AXValueGetValue(dimensions as! AXValue, .cgSize, &size),
              !size.width.isZero, !size.height.isZero else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func place(_ window: AXUIElement, in frame: CGRect) -> (moved: Bool, resizable: Bool)? {
        guard !isFullScreen(window) else { return nil }
        var origin = frame.origin
        var size = frame.size
        guard let point = AXValueCreate(.cgPoint, &origin), let dimensions = AXValueCreate(.cgSize, &size) else { return nil }
        let sizeAttribute = kAXSizeAttribute as CFString
        var settable = DarwinBoolean(false)
        let canResize = AXUIElementIsAttributeSettable(window, sizeAttribute, &settable) == .success && settable.boolValue
        if canResize { AXUIElementSetAttributeValue(window, sizeAttribute, dimensions) }
        let moved = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, point) == .success
        if canResize { AXUIElementSetAttributeValue(window, sizeAttribute, dimensions) }
        return (moved, canResize)
    }
}
