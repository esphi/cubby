import AppKit
import Carbon
import SwiftUI
import Testing
@testable import Kutu

@Test func snapShortcutsRegisterAndReportEachFailureWithDraggingOff() {
    #expect(!Settings().pencereHizala)
    var registered: [SnapShortcut] = []
    let failures = SnapShortcut.registrationFailures { shortcut in
        registered.append(shortcut)
        return shortcut == .right ? OSStatus(eventHotKeyExistsErr) : noErr
    }
    #expect(registered.map(\.keyCode) == [kVK_LeftArrow, kVK_RightArrow, kVK_Return, kVK_Delete])
    #expect(registered.map(\.keys) == ["⌃⌥←", "⌃⌥→", "⌃⌥↩", "⌃⌥⌫"])
    #expect(registered.map(\.zone) == [.left, .right, .full, nil])
    #expect(SnapShortcut.modifiers == controlKey | optionKey)
    #expect(Set(registered.map(\.id)).count == 4)
    #expect(failures == [.right: OSStatus(eventHotKeyExistsErr)])
    #expect(SnapShortcut.registrationFailures { _ in noErr }.isEmpty)
}

@Test func closedNotchIsSymmetricUntilLongLeftLabels() {
    #expect(ClosedNotchSides(leftNeed: 74, rightNeed: 55).right == 74)
    #expect(ClosedNotchSides(leftNeed: 24, rightNeed: 55).left == 55)
    #expect(ClosedNotchSides(leftNeed: 96, rightNeed: 55).shift == 0)
    let wide = ClosedNotchSides(leftNeed: 130, rightNeed: 55)
    #expect(wide.left == 130)
    #expect(wide.right == 96)
    #expect(wide.shift == -17)
    #expect(ClosedNotchSides(leftNeed: 160, rightNeed: 55).right == wide.right)

    let screen = CGRect(x: -1200, y: 60, width: 1200, height: 800)
    let camera: CGFloat = 200
    let width = camera + wide.left + wide.right + 16
    let rect = ClosedNotchSides.frame(size: CGSize(width: width, height: 56), shift: wide.shift, screen: screen)
    #expect(rect.minX + 8 + wide.left + camera / 2 == screen.midX)
    #expect(rect.maxX == screen.midX + camera / 2 + 8 + wide.right)
    #expect(rect.maxY == screen.maxY)
    let notice = ClosedNotchSides(leftNeed: 74, rightNeed: 55, minimum: 224)
    #expect(notice.left + notice.right == 224)
    #expect(notice.right == 96)
}

@Test func muteNoticesHaveShortDistinctLifetimes() {
    #expect(MuteNotice.attemptedInput.duration == 4)
    #expect(MuteNotice.muted.duration < MuteNotice.attemptedInput.duration)
    #expect(MuteNotice.unmuted.duration == MuteNotice.muted.duration)
    #expect(MuteNotice.muted.title != MuteNotice.attemptedInput.title)
}

@Test(arguments: [CGFloat(1), CGFloat(2)])
func notchAndMusicEdgeShareTheirCubicOutline(displayScale: CGFloat) {
    let shape = NotchShape(top: 8, bottom: 10, displayScale: displayScale)
    let halfPixel = 0.5 / displayScale
    for height: CGFloat in [32, 53, 62, 96] {
        let rect = CGRect(x: 4, y: 0, width: 360, height: height)
        var fill: [Path.Element] = []
        var stroke: [Path.Element] = []
        shape.path(in: rect).forEach { fill.append($0) }
        shape.edge(in: rect).forEach { stroke.append($0) }
        guard fill.count == 9, stroke.count == 6 else {
            Issue.record("Biçim ve çizgi beklenen yol parçalarını içermeli")
            continue
        }
        let start = CGPoint(x: rect.minX + 8 + halfPixel, y: 8 - halfPixel)
        let end = CGPoint(x: rect.maxX - 8 - halfPixel, y: start.y)
        if case .curve(let point, let first, let second) = fill[1] {
            #expect(point == start)
            #expect(first.y == -halfPixel)
            #expect(second.x == start.x)
        } else {
            Issue.record("Üst kıvrım kübik olmalı")
        }
        if case .move(let point) = stroke[0] { #expect(point == start) }
        else { Issue.record("Müzik çizgisinin başlangıcı eksik") }
        if case .line(let point) = stroke[5] { #expect(point == end) }
        else { Issue.record("Müzik çizgisinin bitişi eksik") }
        for index in 1..<stroke.count {
            switch (stroke[index], fill[index + 1]) {
            case let (.line(a), .line(b)):
                #expect(a == b)
            case let (.curve(a, b, c), .curve(x, y, z)):
                #expect(a == x && b == y && c == z)
            default:
                Issue.record("Çizgi, siyah biçimin yolunu izlemeli")
            }
        }
        #expect(shape.edge(in: rect).boundingRect.maxY == height - halfPixel)
        #expect(NotchShape.edgeFade == 10)
    }
}

@Test func cubbyThumbnailsCacheCompositeAndItem() async throws {
    let skin = CubbySkin.mor.imageResource
    guard resourceURL(skin.name, "png", subdir: skin.subdir) != nil else { return }
    let source = CubbyThumbnail.look(.init(mood: .music, items: [.kulaklik]))
    async let first = source.image()
    async let second = source.image()
    let (one, two) = await (first, second)
    let composite = try #require(one)
    #expect(composite === two)
    #expect(composite.height == 88)
    let item = try #require(await CubbyThumbnail.item(.kulaklik).image())
    #expect(max(item.width, item.height) <= 144)
    #expect(await CubbyThumbnail.item(.kulaklik).image() === item)
}

@Test @MainActor func appearanceInitialLayoutTiming() {
    // Çalışan ayarlar penceresinden sayfaya geçişi, pencere açmadan ölç.
    let size = CGSize(width: 620, height: 305)
    let host = NSHostingView(rootView: AnyView(Color.clear.frame(width: size.width, height: size.height)))
    host.frame = CGRect(origin: .zero, size: size)
    host.layoutSubtreeIfNeeded()
    for dressed in [true, false] {
        var settings = Settings()
        settings.cubbyGiyinsin = dressed
        let start = ContinuousClock.now
        host.rootView = AnyView(AppearancePane(settings: .constant(settings))
            .toggleStyle(CubbySwitch())
            .buttonStyle(CubbyButton())
            .frame(width: size.width, height: size.height)
            .id(dressed))
        host.layoutSubtreeIfNeeded()
        let fitting = host.fittingSize
        let elapsed = start.duration(to: .now).components
        let ms = Double(elapsed.seconds) * 1_000 + Double(elapsed.attoseconds) / 1e15
        print("Görünüm / \(dressed ? "Gardırop" : "Tip ve eşya") ilk yerleşim: \(ms.formatted(.number.precision(.fractionLength(2)))) ms")
        #expect(fitting == size)
    }
}
