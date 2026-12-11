import AVFoundation

/// Oturumun yapılandırması ve çalışması aynı kuyrukta değişir.
final class MirrorCapture: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Cubby.kamera", qos: .userInitiated)
    private var configured = false

    func start(_ session: AVCaptureSession, onFailure: @escaping @MainActor () -> Void) {
        queue.async {
            if !self.configured {
                guard let camera = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: camera),
                      session.canAddInput(input) else {
                    DispatchQueue.main.async { onFailure() }
                    return
                }
                session.beginConfiguration()
                session.sessionPreset = .medium
                session.addInput(input)
                session.commitConfiguration()
                self.configured = true
            }
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop(_ session: AVCaptureSession) {
        queue.async { if session.isRunning { session.stopRunning() } }
    }
}
