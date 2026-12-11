import Darwin
import Foundation

enum ClaudePermissionWire {
    static let limit = 1_048_576
    static let url = Migration.dataDir.appendingPathComponent("izin", isDirectory: true).appendingPathComponent("claude.sock")

    static func address(_ url: URL, _ action: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        var address = sockaddr_un()
        let path = url.path.utf8CString
        guard path.count <= MemoryLayout.size(ofValue: address.sun_path) else { return -1 }
        address.sun_family = sa_family_t(AF_UNIX)
        let length = socklen_t(MemoryLayout<sockaddr_un>.size)
        address.sun_len = UInt8(length)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.map { UInt8(bitPattern: $0) }) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { action($0, length) }
        }
    }

    static func configure(_ fd: Int32) -> Bool {
        var one: Int32 = 1
        return fcntl(fd, F_SETFL, O_NONBLOCK) == 0
            && fcntl(fd, F_SETFD, FD_CLOEXEC) == 0
            && setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size)) == 0
    }

    static func sameUser(_ fd: Int32) -> Bool {
        var user: uid_t = 0
        var group: gid_t = 0
        return getpeereid(fd, &user, &group) == 0 && user == geteuid()
    }

    static func deadline(_ seconds: TimeInterval) -> TimeInterval { ProcessInfo.processInfo.systemUptime + seconds }

    static func wait(_ fd: Int32, for events: Int16, until deadline: TimeInterval) -> Bool {
        var descriptor = pollfd(fd: fd, events: events, revents: 0)
        while true {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { return false }
            let ready = poll(&descriptor, 1, Int32((remaining * 1000).rounded(.up)))
            if ready < 0, errno == EINTR { continue }
            return ready > 0 && descriptor.revents & (events | Int16(POLLHUP)) != 0
        }
    }

    static func readInput(_ fd: Int32, until deadline: TimeInterval) -> Data? {
        var input = Data()
        var chunk = [UInt8](repeating: 0, count: 16_384)
        while wait(fd, for: Int16(POLLIN), until: deadline) {
            let n = read(fd, &chunk, min(chunk.count, limit + 1 - input.count))
            if n == 0 { return input }
            if n < 0, errno == EINTR || errno == EAGAIN { continue }
            guard n > 0, input.count + n <= limit else { return nil }
            input.append(contentsOf: chunk.prefix(n))
        }
        return nil
    }

    static func exchange(_ input: Data, at url: URL, until deadline: TimeInterval) -> Data {
        guard let fd = connect(to: url, until: deadline) else { return Data() }
        defer { close(fd) }
        return exchange(input, connected: fd, until: deadline)
    }

    static func exchange(_ input: Data, connected fd: Int32, until deadline: TimeInterval) -> Data {
        guard let request = ClaudePermissionRequest(input), configure(fd), sameUser(fd),
              let output = decision(input, connected: fd, until: deadline),
              !request.question else { return Data() }
        return output.output
    }

    static func hookOutput(inputFD: Int32 = STDIN_FILENO, at url: URL = url, timeout: TimeInterval = 120) -> Data {
        let end = deadline(timeout)
        guard let input = readInput(inputFD, until: end) else { return Data() }
        return exchange(input, at: url, until: end)
    }

    private static func connect(to url: URL, until deadline: TimeInterval) -> Int32? {
        var info = stat()
        let directory = url.deletingLastPathComponent()
        guard lstat(directory.path, &info) == 0, info.st_uid == geteuid(), info.st_mode & (S_IFMT | 0o777) == (S_IFDIR | 0o700),
              lstat(url.path, &info) == 0, info.st_uid == geteuid(), info.st_mode & (S_IFMT | 0o777) == (S_IFSOCK | 0o600)
        else { return nil }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        var keep = false
        defer { if !keep { close(fd) } }
        guard configure(fd) else { return nil }

        let connected = address(url) { Darwin.connect(fd, $0, $1) }
        if connected != 0 {
            guard errno == EINPROGRESS, wait(fd, for: Int16(POLLOUT), until: deadline) else { return nil }
            var error: Int32 = 0
            var size = socklen_t(MemoryLayout<Int32>.size)
            guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size) == 0, error == 0 else { return nil }
        }
        guard sameUser(fd) else { return nil }
        keep = true
        return fd
    }

    private static func decision(_ input: Data, connected fd: Int32, until deadline: TimeInterval) -> ClaudePermissionDecision? {
        var size = UInt32(input.count).bigEndian
        var frame = withUnsafeBytes(of: &size) { Data($0) }
        frame.append(input)
        let sent = frame.withUnsafeBytes { bytes -> Bool in
            guard let base = bytes.baseAddress else { return false }
            var offset = 0
            while offset < bytes.count, wait(fd, for: Int16(POLLOUT), until: deadline) {
                let n = send(fd, base + offset, bytes.count - offset, 0)
                if n < 0, errno == EINTR || errno == EAGAIN { continue }
                guard n > 0 else { return false }
                offset += n
            }
            return offset == bytes.count
        }
        guard sent else { return nil }

        // Karar, sunucu bağlantıyı kapattığında kesinleşir. Fazladan tek bayt bile geçersizdir.
        var result: ClaudePermissionDecision?
        while wait(fd, for: Int16(POLLIN), until: deadline) {
            var byte: UInt8 = 0
            let n = recv(fd, &byte, 1, 0)
            if n == 0 { return result }
            if n < 0, errno == EINTR || errno == EAGAIN { continue }
            guard n == 1, result == nil, let value = ClaudePermissionDecision(rawValue: byte) else { return nil }
            result = value
        }
        return nil
    }
}

@MainActor
final class ClaudePermissionSocket {
    struct Pending {
        let request: ClaudePermissionRequest
        let pid: pid_t
    }

    private final class Client {
        let fd: Int32
        let source: DispatchSourceRead
        var buffer = Data()
        var pending: Pending?

        init(fd: Int32) {
            self.fd = fd
            source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
            source.setCancelHandler { close(fd) }
        }
    }

    private let url: URL
    private var listener: DispatchSourceRead?
    private var lockFD: Int32 = -1
    private var clients: [UUID: Client] = [:]
    private var order: [UUID] = []
    var shouldPresent: () -> Bool = { false }
    var onChange: ([Pending]) -> Void = { _ in }

    init(url: URL = ClaudePermissionWire.url) { self.url = url }

    func start() -> Bool {
        if listener != nil { return true }
        let parent = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        } catch { return false }

        var info = stat()
        guard lstat(parent.path, &info) == 0, info.st_uid == geteuid(),
              info.st_mode & (S_IFMT | 0o777) == (S_IFDIR | 0o700) else { return false }
        let lock = open(parent.appendingPathComponent("dinleyici").path, O_CREAT | O_NOFOLLOW | O_CLOEXEC | O_RDWR | O_NONBLOCK, 0o600)
        guard lock >= 0 else { return false }
        var keepLock = false
        defer { if !keepLock { close(lock) } }
        guard fstat(lock, &info) == 0, info.st_uid == geteuid(),
              info.st_mode & (S_IFMT | 0o777) == (S_IFREG | 0o600),
              flock(lock, LOCK_EX | LOCK_NB) == 0 else { return false }

        // Yalnız kilidi aldıktan sonra önceki Cubby sürecinden kalan soket temizlenir.
        if lstat(url.path, &info) == 0 {
            guard info.st_uid == geteuid(), info.st_mode & S_IFMT == S_IFSOCK,
                  unlink(url.path) == 0 else { return false }
        } else if errno != ENOENT { return false }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        guard ClaudePermissionWire.configure(fd),
              ClaudePermissionWire.address(url, { bind(fd, $0, $1) }) == 0 else {
            close(fd)
            return false
        }
        guard chmod(url.path, 0o600) == 0, listen(fd, 8) == 0 else {
            close(fd)
            unlink(url.path)
            return false
        }

        keepLock = true
        lockFD = lock
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            guard let self, self.listener?.handle == UInt(fd) else { return }
            self.acceptClients(fd)
        }
        listener = source
        source.resume()
        return true
    }

    func stop() {
        dropPending()
        guard let listener else { return }
        listener.cancel()
        self.listener = nil
        unlink(url.path)
        close(lockFD)
        lockFD = -1
    }

    func dropPending() {
        for client in clients.values { client.source.cancel() }
        let hadCards = !order.isEmpty
        clients.removeAll()
        order.removeAll()
        if hadCards { publish() }
    }

    func answer(_ id: UUID, _ decision: ClaudePermissionDecision?) {
        guard let key = order.first, let client = clients[key], let pending = client.pending,
              pending.request.id == id else { return }
        if shouldPresent(), !pending.request.question, let decision {
            // EOF veya beklenmeyen ek veri geldiyse eski karta yanıt verilmez.
            var byte = decision.rawValue
            if recv(client.fd, &byte, 1, MSG_PEEK) < 0, errno == EAGAIN {
                byte = decision.rawValue
                _ = send(client.fd, &byte, 1, 0)
            }
        }
        finish(key)
    }

    private func acceptClients(_ listener: Int32) {
        for _ in 0..<8 {
            let fd = accept(listener, nil, nil)
            guard fd >= 0 else { return }
            acceptClient(fd)
        }
    }

    // Başarılı olsun olmasın, soketi bu noktadan sonra dinleyici kapatır.
    func acceptClient(_ fd: Int32) {
        guard clients.count < 8, shouldPresent(), ClaudePermissionWire.configure(fd), ClaudePermissionWire.sameUser(fd) else {
            close(fd)
            return
        }
        let id = UUID()
        let client = Client(fd: fd)
        clients[id] = client
        client.source.setEventHandler { [weak self] in self?.readClient(id) }
        client.source.resume()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if let self, let client = self.clients[id], client.pending == nil { self.finish(id) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) { [weak self] in self?.finish(id) }
    }

    private func readClient(_ id: UUID) {
        guard let client = clients[id] else { return }
        var chunk = [UInt8](repeating: 0, count: 16_384)
        while true {
            let n = recv(client.fd, &chunk, chunk.count, 0)
            if n < 0, errno == EINTR { continue }
            if n < 0, errno == EAGAIN { break }
            guard n > 0, client.pending == nil, client.buffer.count + n <= ClaudePermissionWire.limit + 4
            else { finish(id); return }
            client.buffer.append(contentsOf: chunk.prefix(n))
        }
        guard client.pending == nil, client.buffer.count >= 4 else { return }
        let size = client.buffer.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        guard size > 0, size <= ClaudePermissionWire.limit, client.buffer.count <= size + 4 else { finish(id); return }
        guard client.buffer.count == size + 4 else { return }
        guard shouldPresent(), let request = ClaudePermissionRequest(Data(client.buffer.dropFirst(4))) else { finish(id); return }

        var pid: pid_t = 0
        var length = socklen_t(MemoryLayout<pid_t>.size)
        if getsockopt(client.fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &length) != 0 { pid = 0 }
        client.pending = Pending(request: request, pid: pid)
        client.buffer.removeAll()
        order.append(id)
        publish()
    }

    private func finish(_ id: UUID) {
        guard let client = clients.removeValue(forKey: id) else { return }
        client.source.cancel()
        if client.pending != nil {
            order.removeAll { $0 == id }
            publish()
        }
    }

    private func publish() { onChange(order.compactMap { clients[$0]?.pending }) }
}
