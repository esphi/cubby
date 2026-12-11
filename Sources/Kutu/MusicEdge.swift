import AppKit
import Combine
import SwiftUI

enum MusicEdgeMode: String, Codable {
    case ilerleme, dolu, ritim, kapali
}

struct MusicProgress: Equatable {
    let fraction: Double
    let remaining: Double

    init(position: Double, duration: Double) {
        guard duration.isFinite, duration > 0 else {
            fraction = 0
            remaining = 0
            return
        }
        let elapsed = min(duration, max(0, position.isFinite ? position : 0))
        fraction = elapsed / duration
        remaining = duration - elapsed
    }
}

struct NotchMusicEdge: View {
    @ObservedObject var controller: NotchController
    @ObservedObject var rhythm: MusicRhythm
    let savedMode: MusicEdgeMode
    let size: CGSize
    let shape: NotchShape
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var displayAwake = true
    @State private var sessionActive = true
    @State private var windowVisible = false
    @State private var progressTick = 0

    private static let fallbackTint = ArtworkTint(red: 124.0 / 255, green: 196.0 / 255, blue: 1)

    private var mode: MusicEdgeMode {
        if savedMode == .kapali, MusicDemo.active != nil { return .ilerleme }
        return savedMode
    }

    private var visible: Bool {
        mode != .kapali && displayAwake && sessionActive && windowVisible
            && controller.closedMusicSource != nil
            && controller.claudePermissions.current == nil
            && !controller.expanded && !controller.prompter.active && !controller.windowSnap.dragging
    }

    private var staticProgress: Bool { reduceMotion || lowPower }
    private var track: Track? {
        if case .track(let track) = controller.closedMusicSource { return track }
        return nil
    }
    private var playing: Bool { controller.closedMusicPlaying }
    private var tapRequest: TapRequest {
        let enabled = MusicDemo.active == nil && visible && playing && track != nil && mode == .ritim && !staticProgress
        return TapRequest(enabled: enabled, pid: enabled ? controller.media.rhythmProcess : nil)
    }

    private struct TapRequest: Equatable {
        let enabled: Bool
        let pid: pid_t?
    }

    private var displayMode: MusicEdgeMode {
        if track == nil { return .dolu }
        if staticProgress { return .ilerleme }
        if mode == .ritim, rhythm.status != .listening { return .dolu }
        return mode
    }

    var body: some View {
        ZStack(alignment: .top) {
            if visible {
                let media = controller.media
                let playback = EdgePlayback(mode: displayMode, playing: playing,
                                            track: track?.identity, duration: track?.duration ?? 0,
                                            position: controller.closedMusicPosition, date: media.positionDate,
                                            stationary: staticProgress, tick: progressTick)
                AnimatedEdgePath(size: size, shape: shape, menuHeight: controller.metrics.height,
                                 tint: track == nil ? Self.fallbackTint :
                                    (media.track == nil ? media.stoppedArtworkTint : media.dominantArtworkTint) ?? Self.fallbackTint,
                                 playback: playback, rhythm: rhythm)
                    .transition(.swap)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: tapRequest, initial: true) { _, request in
            rhythm.update(enabled: request.enabled, pid: request.pid)
        }
        .onAppear {
            windowVisible = controller.panel?.occlusionState.contains(.visible) == true
        }
        .onDisappear { rhythm.update(enabled: false, pid: nil) }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            guard let window = note.object as? NSWindow, window === controller.panel else { return }
            windowVisible = window.occlusionState.contains(.visible)
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in
            displayAwake = false
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidWakeNotification)) { _ in
            displayAwake = true
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidResignActiveNotification)) { _ in
            sessionActive = false
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)) { _ in
            sessionActive = true
        }
        .task(id: progressInterval) {
            guard let seconds = progressInterval else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                guard !Task.isCancelled else { return }
                // Her çalar sarma olayını bildirmiyor. Yalnız anlamlı sapmada animasyonu yeniden kur.
                if MusicDemo.active == nil {
                    controller.media.refreshPosition(ifDriftExceeds: 0.8)
                }
                if seconds == 5 { progressTick += 1 }
            }
        }
    }

    private var progressInterval: Int? {
        guard visible, playing, displayMode == .ilerleme, let track, track.duration > 0 else { return nil }
        if staticProgress { return 5 }
        return MusicDemo.active == nil ? 2 : nil
    }
}

private struct EdgePlayback: Equatable {
    let mode: MusicEdgeMode
    let playing: Bool
    let track: Track.Identity?
    let duration: Double
    let position: Double
    let date: Date
    let stationary: Bool
    let tick: Int

    var progress: MusicProgress {
        let since = playing ? max(0, Date().timeIntervalSince(date)) : 0
        return MusicProgress(position: position + since, duration: duration)
    }
}

private struct AnimatedEdgePath: View, Animatable {
    var size: CGSize
    var shape: NotchShape
    let menuHeight: CGFloat
    let tint: ArtworkTint
    let playback: EdgePlayback
    let rhythm: MusicRhythm

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, NotchShape.AnimatableData> {
        get { AnimatablePair(AnimatablePair(size.width, size.height), shape.animatableData) }
        set {
            size = CGSize(width: newValue.first.first, height: newValue.first.second)
            shape.animatableData = newValue.second
        }
    }

    var body: some View {
        let width = max(0, size.width)
        let height = max(0, size.height)
        let rect = CGRect(x: 4, y: 0, width: width, height: height)
        // AppKit katmanının başlangıcı sol alttadır. Işıma için her yanda dört nokta ayır.
        let transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height + 4)
        let edge = shape.edge(in: rect).applying(transform).cgPath
        let silhouette = shape.path(in: rect).applying(transform).cgPath
        EdgeLayerHost(edge: edge, silhouette: silhouette, canvasHeight: height + 8, menuHeight: menuHeight,
                      tint: tint, playback: playback, rhythm: rhythm)
            .frame(width: width + 8, height: height + 8)
            .offset(y: -4)
            .frame(width: width, height: height, alignment: .top)
    }
}

private struct EdgeLayerHost: NSViewRepresentable {
    let edge: CGPath
    let silhouette: CGPath
    let canvasHeight: CGFloat
    let menuHeight: CGFloat
    let tint: ArtworkTint
    let playback: EdgePlayback
    let rhythm: MusicRhythm

    func makeNSView(context: Context) -> EdgeLayerView { EdgeLayerView(rhythm: rhythm) }

    func updateNSView(_ view: EdgeLayerView, context: Context) {
        view.update(edge: edge, silhouette: silhouette, menuBottom: canvasHeight - 4 - menuHeight,
                    canvasHeight: canvasHeight, color: tint.cgColor, playback: playback)
    }
}

private final class EdgeLayerView: NSView {
    private let drawing = CALayer()
    private let bright = CALayer()
    private let glowLimit = CAShapeLayer()
    private let menuLimit = CAShapeLayer()
    private let fade = CAGradientLayer()
    private let track = CAShapeLayer()
    private let stroke = CAShapeLayer()
    private var playback: EdgePlayback?
    private var edge: CGPath?
    private var menuBottom: CGFloat?
    private var color: CGColor?
    private var rhythmWatch: AnyCancellable?

    init(rhythm: MusicRhythm) {
        super.init(frame: .zero)
        wantsLayer = true
        layer = CALayer()
        layer?.addSublayer(drawing)
        layer?.mask = fade
        fade.colors = [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 1)]
        drawing.addSublayer(track)
        drawing.addSublayer(bright)
        bright.addSublayer(stroke)
        bright.mask = glowLimit
        drawing.mask = menuLimit
        for line in [track, stroke] {
            line.fillColor = nil
            line.lineCap = .round
            line.lineJoin = .round
            line.lineWidth = 2
        }
        track.opacity = 0.18
        stroke.shadowOffset = .zero
        stroke.shadowRadius = 2
        stroke.shadowOpacity = 0.95
        menuLimit.fillColor = CGColor(gray: 1, alpha: 1)
        menuLimit.strokeColor = menuLimit.fillColor
        menuLimit.lineWidth = 4
        glowLimit.fillColor = CGColor(gray: 1, alpha: 1)
        rhythmWatch = rhythm.levels.sink { [weak self] in self?.setRhythm($0) }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let scale = window?.backingScaleFactor ?? 1
        for layer in [drawing, bright, stroke, track, glowLimit, menuLimit, fade] {
            layer.frame = bounds
            layer.contentsScale = scale
        }
        CATransaction.commit()
    }

    func update(edge: CGPath, silhouette: CGPath, menuBottom: CGFloat, canvasHeight: CGFloat,
                color: CGColor, playback next: EdgePlayback) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if edge != self.edge || menuBottom != self.menuBottom {
            self.edge = edge
            self.menuBottom = menuBottom
            for line in [track, stroke] { line.path = edge }
            let top = edge.boundingBoxOfPath.maxY
            let height = max(1, canvasHeight)
            fade.startPoint = CGPoint(x: 0.5, y: top / height)
            fade.endPoint = CGPoint(x: 0.5, y: (top - NotchShape.edgeFade) / height)
            glowLimit.path = edge.copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 1)
            // Menü çubuğunun üstünde dış ışıma menü simgelerine taşmasın.
            let clip = CGMutablePath()
            clip.addPath(silhouette)
            let span = silhouette.boundingBox
            clip.move(to: CGPoint(x: span.minX - 4, y: menuBottom))
            clip.addLine(to: CGPoint(x: span.minX - 4, y: 0))
            clip.addLine(to: CGPoint(x: span.maxX + 4, y: 0))
            clip.addLine(to: CGPoint(x: span.maxX + 4, y: menuBottom))
            clip.closeSubpath()
            menuLimit.path = clip
        }
        if color != self.color {
            self.color = color
            for line in [track, stroke] { line.strokeColor = color }
            stroke.shadowColor = color
        }
        guard next != playback else { return }
        let previous = playback
        playback = next
        track.isHidden = next.mode != .ilerleme
        if next.mode != previous?.mode || next.playing != previous?.playing {
            stroke.removeAnimation(forKey: "nefes")
            stroke.lineWidth = next.mode == .ritim ? 1.5 : 2
            stroke.opacity = next.mode == .ritim ? 0.4 : 1
        }
        switch next.mode {
        case .ilerleme:
            let progress = next.progress
            stroke.removeAnimation(forKey: "ilerleme")
            stroke.strokeEnd = progress.fraction
            guard next.playing, !next.stationary, progress.remaining > 0 else { return }
            // Çizginin gölgesi aynı katmanda ilerler.
            stroke.strokeEnd = 1
            let move = CABasicAnimation(keyPath: "strokeEnd")
            move.fromValue = progress.fraction
            move.toValue = 1
            move.duration = progress.remaining
            move.timingFunction = CAMediaTimingFunction(name: .linear)
            stroke.add(move, forKey: "ilerleme")
        case .dolu, .ritim, .kapali:
            stroke.removeAnimation(forKey: "ilerleme")
            stroke.strokeEnd = 1
            if next.playing, next.mode == .dolu, stroke.animation(forKey: "nefes") == nil {
                let breathe = CABasicAnimation(keyPath: "opacity")
                breathe.fromValue = 0.46
                breathe.toValue = 1
                breathe.duration = 2.4
                breathe.autoreverses = true
                breathe.repeatCount = .infinity
                breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                stroke.add(breathe, forKey: "nefes")
            }
        }
    }

    private func setRhythm(_ rms: Double) {
        guard playback?.mode == .ritim, playback?.playing == true else { return }
        let amount = min(1, max(0, rms * 5))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stroke.lineWidth = 1.5 + 2 * amount
        stroke.opacity = Float(0.4 + 0.6 * amount)
        CATransaction.commit()
    }
}
