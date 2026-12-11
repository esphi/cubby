import Darwin
import Foundation

enum ClaudePermissionSettings {
    enum Change { case install, remove, relocate }
    enum Failure: Error { case json, file }

    static func command(for executable: String) -> String {
        "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "' --claude-izin"
    }

    static func edit(_ data: Data, change: Change, command: String, previous: String? = nil) throws -> Data {
        guard var root = ClaudePermissionJSON.object(data),
              var hooks = (root["hooks"] ?? [:]) as? [String: Any],
              let groups = (hooks["PermissionRequest"] ?? []) as? [[String: Any]]
        else { throw Failure.json }

        let newHook: [String: Any] = ["type": "command", "command": command, "timeout": 130]
        var result: [[String: Any]] = []
        var found = false
        var changed = false
        for var group in groups {
            guard let list = group["hooks"] as? [[String: Any]] else { throw Failure.json }
            var kept: [[String: Any]] = []
            for hook in list {
                let original = hook["command"] as? String
                if group["matcher"] == nil, hook["type"] as? String == "command",
                   hook["timeout"] as? Int == 130, hook.count == 3,
                   let original, original == command || original == previous {
                    if !found, change != .remove {
                        kept.append(newHook)
                        changed = changed || original != command
                    } else {
                        changed = true
                    }
                    found = true
                } else {
                    kept.append(hook)
                }
            }
            if kept.count == list.count || !kept.isEmpty || group.count > 1 {
                group["hooks"] = kept
                result.append(group)
            }
        }
        if !found, change == .install {
            result.append(["hooks": [newHook]])
            changed = true
        }
        guard changed else { return data }
        hooks["PermissionRequest"] = result
        root["hooks"] = hooks
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    static var url: URL {
        let override = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"] ?? ""
        let directory = override.isEmpty
            ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude", isDirectory: true)
            : URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        return directory.appendingPathComponent("settings.json")
    }

    static func update(_ url: URL, change: Change, command: String, previous: String?) throws {
        // Atomik değiştirme, sembolik bağın kendisine değil hedefine uygulanır.
        let target = url.resolvingSymlinksInPath()
        var original = stat()
        let exists = lstat(target.path, &original) == 0
        guard exists || errno == ENOENT else { throw Failure.file }
        guard !exists || original.st_mode & S_IFMT == S_IFREG else { throw Failure.file }
        if !exists, change != .install { return }

        let source: FileHandle?
        if exists {
            let fd = open(target.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
            guard fd >= 0 else { throw Failure.file }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            var opened = stat()
            guard fstat(fd, &opened) == 0, opened.st_dev == original.st_dev, opened.st_ino == original.st_ino,
                  opened.st_mode & S_IFMT == S_IFREG else { throw Failure.file }
            source = handle
        } else {
            source = nil
        }
        let before = try source.map { try $0.readToEnd() ?? Data() } ?? Data("{}".utf8)
        let after = try edit(before, change: change, command: command, previous: previous)
        guard before != after else { return }

        if !exists {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        let backup = url.deletingLastPathComponent().appendingPathComponent("settings.json.cubby-yedek")
        var backupInfo = stat()
        if lstat(backup.path, &backupInfo) != 0 {
            guard errno == ENOENT else { throw Failure.file }
            try write(before, to: backup, source: nil, original: nil) { temporary in
                guard link(temporary, backup.path) == 0 || errno == EEXIST else { throw Failure.file }
            }
        } else if backupInfo.st_mode & S_IFMT != S_IFREG {
            throw Failure.file
        }
        try write(after, to: target, source: source, original: exists ? original : nil) { temporary in
            var current = stat()
            let stillExists = lstat(target.path, &current) == 0
            guard stillExists == exists, stillExists || errno == ENOENT else { throw Failure.file }
            if exists {
                guard original.st_ino == current.st_ino, original.st_dev == current.st_dev,
                      original.st_mode == current.st_mode, try Data(contentsOf: target) == before else { throw Failure.file }
            }
            guard url.resolvingSymlinksInPath() == target, rename(temporary, target.path) == 0 else { throw Failure.file }
        }
    }

    private static func write(_ data: Data, to url: URL, source: FileHandle?, original: stat?,
                              replace: (String) throws -> Void) throws {
        let template = url.deletingLastPathComponent().appendingPathComponent(".cubby-izin.XXXXXX").path
        var path = Array(template.utf8CString)
        let fd = mkstemp(&path)
        guard fd >= 0 else { throw Failure.file }
        let temporary = String(decoding: path.dropLast().map { UInt8(bitPattern: $0) }, as: UTF8.self)
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { unlink(temporary) }
        try handle.write(contentsOf: data)
        if let source, let original {
            var created = stat()
            guard fstat(fd, &created) == 0 else { throw Failure.file }
            if created.st_uid != original.st_uid || created.st_gid != original.st_gid {
                guard fchown(fd, original.st_uid, original.st_gid) == 0 else { throw Failure.file }
            }
            guard fchmod(fd, original.st_mode & 0o7777) == 0,
                  fcopyfile(source.fileDescriptor, fd, nil, copyfile_flags_t(COPYFILE_ACL)) == 0 else { throw Failure.file }
        } else {
            guard let acl = acl_init(0) else { throw Failure.file }
            defer { acl_free(UnsafeMutableRawPointer(acl)) }
            guard fchmod(fd, 0o600) == 0, acl_set_fd_np(fd, acl, ACL_TYPE_EXTENDED) == 0 else { throw Failure.file }
        }
        guard fsync(fd) == 0 else { throw Failure.file }
        try replace(temporary)
    }
}
