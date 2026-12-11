import Foundation

/// Süre sınırı kuyrukta beklemeyi de kapsar. Zaman aşımında çıktı bekleyen iş uyandırılır.
enum TimedProcess {
    static func run<Value>(_ process: Process, on queue: DispatchQueue, timeout: TimeInterval,
                           decode: @escaping (Data) -> Value?) async -> Value? {
        let request = Request<Value>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard request.prepare(continuation) else { return }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                    request.finish(nil, stop: true)
                }
                queue.async {
                    let output = Pipe()
                    process.standardOutput = output
                    guard request.start(process) else {
                        request.finish(nil)
                        return
                    }
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    request.finish(process.terminationStatus == 0 ? decode(data) : nil)
                }
            }
        } onCancel: {
            request.finish(nil, stop: true)
        }
    }

    private final class Request<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var ended = false
        private var continuation: CheckedContinuation<Value?, Never>?
        private var process: Process?

        func prepare(_ continuation: CheckedContinuation<Value?, Never>) -> Bool {
            let ready = lock.withLock {
                guard !ended else { return false }
                self.continuation = continuation
                return true
            }
            if !ready { continuation.resume(returning: nil) }
            return ready
        }

        func start(_ process: Process) -> Bool {
            lock.withLock {
                guard !ended, (try? process.run()) != nil else { return false }
                self.process = process
                return true
            }
        }

        func finish(_ value: Value?, stop: Bool = false) {
            let pending = lock.withLock {
                ended = true
                if stop, let process, process.isRunning { kill(process.processIdentifier, SIGKILL) }
                process = nil
                let pending = continuation
                continuation = nil
                return pending
            }
            pending?.resume(returning: value)
        }
    }
}
