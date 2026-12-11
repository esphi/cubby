import AVFoundation
import SwiftUI

/// Kamera aynası: yalnız görünürken çalışır, panel kapanınca kamera kapanır.
@MainActor
final class Mirror: ObservableObject {
    @Published var visible = false {
        didSet { visible ? start() : stop() }
    }
    @Published private(set) var problem: String?

    let session = AVCaptureSession()
    private let capture = MirrorCapture()
    private var request = 0

    private func start() {
        problem = nil
        request += 1
        let token = request
        Task { @MainActor [weak self] in
            var ok = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            if !ok, AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                ok = await AVCaptureDevice.requestAccess(for: .video)
            }
            guard let self, visible, request == token else { return }
            guard ok else { problem = L("Kamera izni yok"); return }
            capture.start(session) { [weak self] in
                guard let self, self.visible, self.request == token else { return }
                self.problem = L("Kamera bulunamadı")
            }
        }
    }

    private func stop() {
        request += 1
        capture.stop(session)
    }
}

struct MirrorView: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        v.wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        // Ayna gibi: sağ elin sağda.
        layer.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))
        layer.frame = v.bounds
        layer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        v.layer = layer
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
