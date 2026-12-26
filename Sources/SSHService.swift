import Foundation

struct CommandResult: Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

enum SSHError: LocalizedError {
    case invalidKeyFile(String)
    case processLaunchFailed(String)
    case commandFailed(Int32, String)
    case cancelled
    case localFileError(String)

    var errorDescription: String? {
        switch self {
        case .invalidKeyFile(let path):
            return "找不到 SSH 私钥文件：\(path)"
        case .processLaunchFailed(let msg):
            return "无法启动 ssh 进程：\(msg)"
        case .commandFailed(let code, let msg):
            let cleaned = msg.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? "远程命令失败 (退出码 \(code))" : "远程命令失败 (\(code))：\(cleaned)"
        case .cancelled:
            return "传输已取消"
        case .localFileError(let msg):
            return "本地文件错误：\(msg)"
        }
    }
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancelled = false
    private weak var process: Process?

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _cancelled
    }

    func attach(_ proc: Process) {
        lock.lock()
        self.process = proc
        let shouldKill = _cancelled
        lock.unlock()
        if shouldKill, proc.isRunning {
            proc.terminate()
        }
    }

    func cancel() {
        lock.lock()
        _cancelled = true
        let proc = process
        lock.unlock()
        if let proc, proc.isRunning {
            proc.terminate()
        }
    }
}

enum SSHService {

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func sanitizeFileName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        let scalars = name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let res = String(scalars)
        return res.isEmpty ? "file.bar" : res
    }

    private static let appPID = ProcessInfo.processInfo.processIdentifier

    static func controlSocketPath(for config: SSHConfig) -> String {
        let safeHost = sanitizeFileName(config.host)
        return "/tmp/bd_\(appPID)_\(safeHost)_\(config.port)"
    }

    static func closeControlMaster(for config: SSHConfig) {
        let sock = controlSocketPath(for: config)
        guard FileManager.default.fileExists(atPath: sock) else { return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        proc.arguments = ["-S", sock, "-O", "exit", "\(config.user)@127.0.0.1"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
        try? FileManager.default.removeItem(atPath: sock)
    }

    static func closeAllControlMasters() {
        let prefix = "bd_\(appPID)_"
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: "/tmp") else { return }
        for f in files where f.hasPrefix(prefix) {
            let sock = "/tmp/\(f)"
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            proc.arguments = ["-S", sock, "-O", "exit", "root@127.0.0.1"]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            proc.standardInput = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
            try? FileManager.default.removeItem(atPath: sock)
        }
    }

    static func baseArgs(for config: SSHConfig, useMultiplex: Bool = true) throws -> [String] {
        let expandedKey = (config.keyPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expandedKey) else {
            throw SSHError.invalidKeyFile(expandedKey)
        }
        let bridgePort = try LocalNetworkBridge.shared.ensureListening(
            targetHost: config.host,
            targetPort: config.port
        )
        var args = [
            "-i", expandedKey,
            "-p", String(bridgePort),
            "-o", "HostKeyAlias=\(config.host)",
            "-o", "IdentitiesOnly=yes",
            "-o", "BatchMode=yes",
            "-o", "StrictHostKeyChecking=accept-new",
            "-o", "KexAlgorithms=diffie-hellman-group14-sha1,diffie-hellman-group1-sha1",
            "-o", "HostKeyAlgorithms=ssh-rsa",
            "-o", "PubkeyAcceptedAlgorithms=ssh-rsa",
            "-o", "Ciphers=aes128-ctr,aes192-ctr,aes256-ctr,aes128-cbc,3des-cbc",
            "-o", "MACs=hmac-sha1"
        ]
        if useMultiplex {
            args += [
                "-o", "ControlMaster=auto",
                "-o", "ControlPath=\(controlSocketPath(for: config))",
                "-o", "ControlPersist=300"
            ]
        } else {
            args += ["-o", "ControlMaster=no"]
        }
        args.append("\(config.user)@127.0.0.1")
        return args
    }

    static func run(
        config: SSHConfig,
        remoteCommand: String,
        stdinData: Data? = nil,
        useMultiplex: Bool = true
    ) async throws -> CommandResult {
        let first = try await runOnce(config: config, remoteCommand: remoteCommand, stdinData: stdinData, useMultiplex: useMultiplex)
        // If multiplexed control socket went stale (e.g. phone slept/restarted), reset once and retry
        if useMultiplex && first.exitCode == 255 {
            closeControlMaster(for: config)
            return try await runOnce(config: config, remoteCommand: remoteCommand, stdinData: stdinData, useMultiplex: true)
        }
        return first
    }

    private static func runOnce(
        config: SSHConfig,
        remoteCommand: String,
        stdinData: Data?,
        useMultiplex: Bool
    ) async throws -> CommandResult {
        let args = try baseArgs(for: config, useMultiplex: useMultiplex) + [remoteCommand]

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
                proc.arguments = args

                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardOutput = outPipe
                proc.standardError = errPipe

                var inPipe: Pipe?
                if stdinData != nil {
                    let p = Pipe()
                    proc.standardInput = p
                    inPipe = p
                } else {
                    proc.standardInput = FileHandle.nullDevice
                }

                do {
                    try proc.run()
                } catch {
                    continuation.resume(throwing: SSHError.processLaunchFailed(error.localizedDescription))
                    return
                }

                // Read stdout and stderr concurrently to avoid pipe deadlocks
                var outData = Data()
                var errData = Data()
                let group = DispatchGroup()

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                if let data = stdinData, let p = inPipe {
                    p.fileHandleForWriting.write(data)
                    try? p.fileHandleForWriting.close()
                }

                proc.waitUntilExit()
                group.wait()

                let stdout = String(data: outData, encoding: .utf8) ?? String(decoding: outData, as: UTF8.self)
                var stderr = String(data: errData, encoding: .utf8) ?? String(decoding: errData, as: UTF8.self)
                if proc.terminationStatus == 255, let bridgeErr = LocalNetworkBridge.shared.consumeLastRemoteError() {
                    stderr = stderr.isEmpty ? bridgeErr : "\(stderr.trimmingCharacters(in: .whitespacesAndNewlines)) [\(bridgeErr)]"
                } else if proc.terminationStatus == 0 {
                    _ = LocalNetworkBridge.shared.consumeLastRemoteError()
                }
                continuation.resume(returning: CommandResult(exitCode: proc.terminationStatus, stdout: stdout, stderr: stderr))
            }
        }
    }

    static func runStreaming(
        config: SSHConfig,
        remoteCommand: String,
        cancelFlag: CancelFlag,
        onChunk: @escaping @Sendable (String) -> Void
    ) async throws -> Int32 {
        let args = try baseArgs(for: config, useMultiplex: false) + [remoteCommand]

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
                proc.arguments = args

                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = outPipe
                proc.standardError = errPipe
                cancelFlag.attach(proc)

                do {
                    try proc.run()
                } catch {
                    continuation.resume(throwing: SSHError.processLaunchFailed(error.localizedDescription))
                    return
                }

                let group = DispatchGroup()

                func drain(_ handle: FileHandle) {
                    group.enter()
                    DispatchQueue.global(qos: .userInitiated).async {
                        while true {
                            let data = handle.availableData
                            if data.isEmpty { break }
                            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                            if !text.isEmpty {
                                onChunk(text)
                            }
                        }
                        group.leave()
                    }
                }

                drain(outPipe.fileHandleForReading)
                drain(errPipe.fileHandleForReading)

                proc.waitUntilExit()
                group.wait()

                if cancelFlag.isCancelled {
                    continuation.resume(throwing: SSHError.cancelled)
                    return
                }
                continuation.resume(returning: proc.terminationStatus)
            }
        }
    }

    static func uploadFile(
        config: SSHConfig,
        localURL: URL,
        remotePath: String,
        chmod: String? = nil,
        cancelFlag: CancelFlag,
        onProgress: @escaping @Sendable (Int64, Int64, Double) -> Void
    ) async throws {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: localURL.path),
              let totalSize = (attrs[.size] as? NSNumber)?.int64Value else {
            throw SSHError.localFileError("无法读取本地文件大小：\(localURL.path)")
        }

        let quoted = shellQuote(remotePath)
        var remoteCmd = "cat > \(quoted)"
        if let mode = chmod {
            remoteCmd += " && chmod \(mode) \(quoted)"
        }
        let args = try baseArgs(for: config, useMultiplex: false) + [remoteCmd]

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let fileHandle = try? FileHandle(forReadingFrom: localURL) else {
                    continuation.resume(throwing: SSHError.localFileError("无法打开本地文件：\(localURL.path)"))
                    return
                }
                defer { try? fileHandle.close() }

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
                proc.arguments = args

                let inPipe = Pipe()
                let errPipe = Pipe()
                proc.standardInput = inPipe
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = errPipe
                cancelFlag.attach(proc)

                do {
                    try proc.run()
                } catch {
                    continuation.resume(throwing: SSHError.processLaunchFailed(error.localizedDescription))
                    return
                }

                var errData = Data()
                let errGroup = DispatchGroup()
                errGroup.enter()
                DispatchQueue.global(qos: .utility).async {
                    errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    errGroup.leave()
                }

                let writer = inPipe.fileHandleForWriting
                let chunkSize = 65536
                var sent: Int64 = 0
                let startTime = Date()
                var lastReport = Date.distantPast
                var writeFailed = false

                while true {
                    if cancelFlag.isCancelled {
                        try? writer.close()
                        proc.terminate()
                        proc.waitUntilExit()
                        errGroup.wait()
                        continuation.resume(throwing: SSHError.cancelled)
                        return
                    }

                    let chunk: Data
                    do {
                        chunk = try fileHandle.read(upToCount: chunkSize) ?? Data()
                    } catch {
                        writeFailed = true
                        break
                    }

                    if chunk.isEmpty { break }

                    do {
                        try writer.write(contentsOf: chunk)
                    } catch {
                        writeFailed = true
                        break
                    }

                    sent += Int64(chunk.count)
                    let now = Date()
                    if now.timeIntervalSince(lastReport) >= 0.15 || sent == totalSize {
                        let elapsed = max(0.05, now.timeIntervalSince(startTime))
                        onProgress(sent, totalSize, Double(sent) / elapsed)
                        lastReport = now
                    }
                }

                try? writer.close()
                proc.waitUntilExit()
                errGroup.wait()

                if cancelFlag.isCancelled {
                    continuation.resume(throwing: SSHError.cancelled)
                    return
                }

                if writeFailed || proc.terminationStatus != 0 {
                    let errStr = String(data: errData, encoding: .utf8) ?? "上传连接中断"
                    continuation.resume(throwing: SSHError.commandFailed(proc.terminationStatus, errStr))
                    return
                }

                let elapsed = max(0.05, Date().timeIntervalSince(startTime))
                onProgress(totalSize, totalSize, Double(totalSize) / elapsed)
                continuation.resume(returning: ())
            }
        }
    }

    static func downloadFile(
        config: SSHConfig,
        remotePath: String,
        localURL: URL,
        expectedSize: Int64,
        cancelFlag: CancelFlag,
        onProgress: @escaping @Sendable (Int64, Int64, Double) -> Void
    ) async throws {
        let quoted = shellQuote(remotePath)
        let args = try baseArgs(for: config, useMultiplex: false) + ["cat \(quoted)"]

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                FileManager.default.createFile(atPath: localURL.path, contents: nil)
                guard let outHandle = try? FileHandle(forWritingTo: localURL) else {
                    continuation.resume(throwing: SSHError.localFileError("无法写入本地文件：\(localURL.path)"))
                    return
                }
                defer { try? outHandle.close() }

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
                proc.arguments = args

                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = outPipe
                proc.standardError = errPipe
                cancelFlag.attach(proc)

                do {
                    try proc.run()
                } catch {
                    continuation.resume(throwing: SSHError.processLaunchFailed(error.localizedDescription))
                    return
                }

                var errData = Data()
                let errGroup = DispatchGroup()
                errGroup.enter()
                DispatchQueue.global(qos: .utility).async {
                    errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    errGroup.leave()
                }

                let reader = outPipe.fileHandleForReading
                var received: Int64 = 0
                let startTime = Date()
                var lastReport = Date.distantPast

                while true {
                    if cancelFlag.isCancelled {
                        proc.terminate()
                        proc.waitUntilExit()
                        errGroup.wait()
                        try? FileManager.default.removeItem(at: localURL)
                        continuation.resume(throwing: SSHError.cancelled)
                        return
                    }

                    let chunk = reader.availableData
                    if chunk.isEmpty { break }

                    do {
                        try outHandle.write(contentsOf: chunk)
                    } catch {
                        proc.terminate()
                        proc.waitUntilExit()
                        errGroup.wait()
                        continuation.resume(throwing: SSHError.localFileError("写入磁盘失败：\(error.localizedDescription)"))
                        return
                    }

                    received += Int64(chunk.count)
                    let now = Date()
                    if now.timeIntervalSince(lastReport) >= 0.15 {
                        let elapsed = max(0.05, now.timeIntervalSince(startTime))
                        onProgress(received, max(expectedSize, received), Double(received) / elapsed)
                        lastReport = now
                    }
                }

                proc.waitUntilExit()
                errGroup.wait()

                if cancelFlag.isCancelled {
                    try? FileManager.default.removeItem(at: localURL)
                    continuation.resume(throwing: SSHError.cancelled)
                    return
                }

                if proc.terminationStatus != 0 {
                    try? FileManager.default.removeItem(at: localURL)
                    let errStr = String(data: errData, encoding: .utf8) ?? "下载失败"
                    continuation.resume(throwing: SSHError.commandFailed(proc.terminationStatus, errStr))
                    return
                }

                let elapsed = max(0.05, Date().timeIntervalSince(startTime))
                onProgress(received, max(expectedSize, received), Double(received) / elapsed)
                continuation.resume(returning: ())
            }
        }
    }

    static func listDirectory(config: SSHConfig, path: String) async throws -> [RemoteItem] {
        let cleanPath = normalizePath(path)
        let target = cleanPath == "/" ? "/." : "\(cleanPath)/."
        let res = try await run(config: config, remoteCommand: "ls -la \(shellQuote(target))")
        if res.exitCode != 0 {
            throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
        }
        return parseLsOutput(res.stdout, basePath: cleanPath)
    }

    static func normalizePath(_ path: String) -> String {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "/" { return "/" }
        var p = trimmed
        while p.hasSuffix("/") && p.count > 1 {
            p.removeLast()
        }
        if !p.hasPrefix("/") { p = "/" + p }
        return p
    }

    static func joinPath(_ base: String, _ name: String) -> String {
        let clean = normalizePath(base)
        return clean == "/" ? "/\(name)" : "\(clean)/\(name)"
    }

    static func parentPath(of path: String) -> String {
        let clean = normalizePath(path)
        if clean == "/" { return "/" }
        let parent = (clean as NSString).deletingLastPathComponent
        return parent.isEmpty ? "/" : parent
    }

    /// Parses QNX / POSIX `ls -la` output cleanly, preserving spaces in filenames and symlinks.
    static func parseLsOutput(_ output: String, basePath: String) -> [RemoteItem] {
        var items: [RemoteItem] = []
        let lines = output.components(separatedBy: .newlines)

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            if line.isEmpty || line.hasPrefix("total ") { continue }

            // Must start with file type char: d, -, l, c, b, p, s
            guard let first = line.first, "d-lcbps".contains(first) else { continue }

            // Parse first 8 whitespace-separated tokens, leaving the rest intact as filename
            // Format: perms links owner group size month day time_or_year filename...
            // Handle block/char devices that have "major, minor" instead of single size
            var idx = line.startIndex
            var tokens: [String] = []

            func nextToken() -> String? {
                while idx < line.endIndex && line[idx].isWhitespace {
                    idx = line.index(after: idx)
                }
                guard idx < line.endIndex else { return nil }
                let start = idx
                while idx < line.endIndex && !line[idx].isWhitespace {
                    idx = line.index(after: idx)
                }
                return String(line[start..<idx])
            }

            // perms, links, owner, group
            for _ in 0..<4 {
                if let t = nextToken() { tokens.append(t) }
            }
            guard tokens.count == 4 else { continue }

            // size (or major, minor for c/b devices)
            guard let sizeOrMajor = nextToken() else { continue }
            var sizeVal: Int64 = 0
            if sizeOrMajor.hasSuffix(",") {
                _ = nextToken() // skip minor
            } else {
                sizeVal = Int64(sizeOrMajor) ?? 0
            }

            // date: month, day, time/year (3 tokens)
            guard let m = nextToken(), let d = nextToken(), let ty = nextToken() else { continue }
            let modified = "\(m) \(d) \(ty)"

            // Skip single whitespace run before filename (preserving any spaces inside filename)
            while idx < line.endIndex && line[idx].isWhitespace {
                idx = line.index(after: idx)
            }
            guard idx < line.endIndex else { continue }
            let rest = String(line[idx...])

            let perms = tokens[0]
            let isDir = perms.hasPrefix("d")
            let isLink = perms.hasPrefix("l")

            var name = rest
            var linkTarget: String? = nil
            if isLink, let arrowRange = rest.range(of: " -> ") {
                name = String(rest[..<arrowRange.lowerBound])
                linkTarget = String(rest[arrowRange.upperBound...])
            }

            if name == "." || name == ".." || name.isEmpty { continue }

            let full = joinPath(basePath, name)
            items.append(RemoteItem(
                id: full,
                name: name,
                fullPath: full,
                permissions: perms,
                owner: tokens[2],
                group: tokens[3],
                size: sizeVal,
                modified: modified,
                isDirectory: isDir,
                isSymlink: isLink,
                symlinkTarget: linkTarget
            ))
        }

        return items.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    static func parseDfOutput(_ output: String) -> [DiskUsageItem] {
        var result: [DiskUsageItem] = []
        let lines = output.components(separatedBy: .newlines)
        for line in lines.dropFirst() {
            let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            // QNX df -h: Filesystem Size Used Avail Capacity Mounted on
            // Sometimes QNX df -k or df -h prints 6 columns
            guard parts.count >= 6 else { continue }
            let pctStr = parts[4].replacingOccurrences(of: "%", with: "")
            guard let pct = Double(pctStr) else { continue }
            let mount = parts[5...].joined(separator: " ")
            // Keep interesting mounts (skip tiny virtual/loop/ram mounts unless main ones)
            if mount == "/" || mount.hasPrefix("/accounts") || mount.hasPrefix("/var") || mount.hasPrefix("/base") || parts[1].hasSuffix("G") {
                result.append(DiskUsageItem(
                    filesystem: parts[0],
                    size: parts[1],
                    used: parts[2],
                    avail: parts[3],
                    capacityPercent: pct / 100.0,
                    mountPoint: mount
                ))
            }
        }
        return result
    }

    // MARK: - Remote Text Editor & Archive Helpers

    static func readRemoteTextFile(config: SSHConfig, remotePath: String, maxBytes: Int = 2_097_152) async throws -> String {
        let q = shellQuote(remotePath)
        let cmd = """
        if [ ! -f \(q) ]; then echo "FILE_NOT_FOUND" >&2; exit 2; fi
        SZ=$(wc -c < \(q) 2>/dev/null || ls -l \(q) 2>/dev/null | sed 's/  */ /g' | cut -d' ' -f5)
        if [ -n "$SZ" ] && [ "$SZ" -gt \(maxBytes) ] 2>/dev/null; then
          echo "FILE_TOO_LARGE:$SZ" >&2
          exit 3
        fi
        cat \(q)
        """
        let res = try await run(config: config, remoteCommand: cmd)
        if res.exitCode == 3 {
            throw SSHError.localFileError("文件过大（超过 2 MB），请直接下载到 Mac 后使用专业编辑器打开。")
        }
        if res.exitCode != 0 {
            throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
        }
        return res.stdout
    }

    static func writeRemoteTextFile(config: SSHConfig, remotePath: String, content: String) async throws {
        guard let data = content.data(using: .utf8) else {
            throw SSHError.localFileError("无法将文本编码为 UTF-8")
        }
        let q = shellQuote(remotePath)
        let tmp = shellQuote("/tmp/bd_edit_\(UUID().uuidString.prefix(8))")
        // Write to temp first, then copy over target to preserve existing permissions/inode when possible
        let cmd = "cat > \(tmp) && cp \(tmp) \(q) && rm -f \(tmp)"
        let res = try await run(config: config, remoteCommand: cmd, stdinData: data)
        if res.exitCode != 0 {
            _ = try? await run(config: config, remoteCommand: "rm -f \(tmp)")
            throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
        }
    }

    static func extractRemoteZip(config: SSHConfig, zipPath: String, destinationDir: String) async throws -> String {
        let cmd = "mkdir -p \(shellQuote(destinationDir)) && unzip -o \(shellQuote(zipPath)) -d \(shellQuote(destinationDir))"
        let res = try await run(config: config, remoteCommand: cmd, useMultiplex: false)
        if res.exitCode != 0 {
            throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
        }
        return res.stdout
    }

    // MARK: - Installed Apps & Process Management

    static func listInstalledAppsAndProcesses(config: SSHConfig) async throws -> (apps: [InstalledApp], processes: [RunningProcess]) {
        let cmd = """
        echo '===APPDATA==='
        ls -1 /accounts/1000/appdata 2>/dev/null || true
        echo '===PROCS==='
        if command -v pidin >/dev/null 2>&1; then
          pidin -F '%a|%u|%N|%A' 2>/dev/null || true
        else
          for p in /proc/[0-9]*; do
            [ -r "$p/exefile" ] || continue
            read -r exe < "$p/exefile" 2>/dev/null || continue
            printf '%s|root|%s|%s\\n' "${p#/proc/}" "${exe##*/}" "$exe"
          done
        fi
        echo '===APPS==='
        grep -E '^(Package-Name|Package-Id|Package-Version|Application-Name|Entry-Point-Type):' /apps/*/META-INF/MANIFEST.MF 2>/dev/null || true
        """
        let res = try await run(config: config, remoteCommand: cmd)
        if res.exitCode != 0 && res.stdout.isEmpty {
            throw SSHError.commandFailed(res.exitCode, res.stderr)
        }
        let appdataSec = extractBetween(res.stdout, start: "===APPDATA===", end: "===PROCS===")
        let procsSec = extractBetween(res.stdout, start: "===PROCS===", end: "===APPS===")
        let appsSec = extractBetween(res.stdout, start: "===APPS===", end: nil)

        let dataDirs = Set(
            appdataSec.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        let processes = parseProcessesOutput(procsSec)
        let apps = parseInstalledAppsOutput(appsSec, dataDirs: dataDirs, processes: processes)
        return (apps, processes)
    }

    static func extractBetween(_ text: String, start: String, end: String?) -> String {
        guard let sRange = text.range(of: start) else { return "" }
        let after = text[sRange.upperBound...]
        if let end = end, let eRange = after.range(of: end) {
            return String(after[..<eRange.lowerBound])
        }
        return String(after)
    }

    static func parseProcessesOutput(_ output: String) -> [RunningProcess] {
        var seen: [Int: RunningProcess] = [:]
        for raw in output.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\r "))
            if line.isEmpty { continue }
            let parts = line.components(separatedBy: "|")
            guard parts.count >= 3 else { continue }
            let pidStr = parts[0].trimmingCharacters(in: .whitespaces)
            guard let pid = Int(pidStr), pid > 0 else { continue }
            if seen[pid] != nil { continue } // pidin prints 1 line per thread; keep first per PID
            let user = parts[1].trimmingCharacters(in: .whitespaces)
            let rawName = parts[2].trimmingCharacters(in: .whitespaces)
            let name = (rawName as NSString).lastPathComponent
            let cmdline = parts.count >= 4 ? parts[3...].joined(separator: "|").trimmingCharacters(in: .whitespaces) : rawName
            seen[pid] = RunningProcess(
                id: pid,
                pid: pid,
                user: user.isEmpty ? "?" : user,
                name: name.isEmpty ? rawName : name,
                cmdline: cmdline.isEmpty ? rawName : cmdline
            )
        }
        return seen.values.sorted { $0.pid < $1.pid }
    }

    static func parseInstalledAppsOutput(_ output: String, dataDirs: Set<String>, processes: [RunningProcess]) -> [InstalledApp] {
        struct Builder {
            var packageName = ""
            var packageId = ""
            var version = ""
            var displayName = ""
            var entryPointType = ""
        }
        var map: [String: Builder] = [:]

        for raw in output.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            guard line.hasPrefix("/apps/"),
                  let marker = line.range(of: "/META-INF/MANIFEST.MF:") else { continue }
            let dirStart = line.index(line.startIndex, offsetBy: 6)
            let dirName = String(line[dirStart..<marker.lowerBound])
            let kv = String(line[marker.upperBound...])
            guard let colon = kv.firstIndex(of: ":") else { continue }
            let key = String(kv[..<colon]).trimmingCharacters(in: .whitespaces)
            let val = String(kv[kv.index(after: colon)...]).trimmingCharacters(in: .whitespaces)

            var b = map[dirName] ?? Builder()
            switch key {
            case "Package-Name": if b.packageName.isEmpty { b.packageName = val }
            case "Package-Id": if b.packageId.isEmpty { b.packageId = val }
            case "Package-Version": if b.version.isEmpty { b.version = val }
            case "Application-Name": if b.displayName.isEmpty { b.displayName = val }
            case "Entry-Point-Type": if b.entryPointType.isEmpty { b.entryPointType = val }
            default: break
            }
            map[dirName] = b
        }

        var apps: [InstalledApp] = []
        for (dirName, b) in map {
            let pkgName = b.packageName.isEmpty ? dirName : b.packageName
            let pkgId = b.packageId.isEmpty ? (dirName.components(separatedBy: ".").last ?? dirName) : b.packageId
            let display = b.displayName.isEmpty ? pkgName : b.displayName
            let matchedPIDs = processes
                .filter { $0.cmdline.contains(dirName) || $0.cmdline.contains("/apps/\(dirName)") }
                .map(\.pid)
            apps.append(InstalledApp(
                id: dirName,
                packageName: pkgName,
                packageId: pkgId,
                displayName: display,
                version: b.version.isEmpty ? "--" : b.version,
                entryPointType: b.entryPointType,
                hasDataDir: dataDirs.contains(dirName),
                runningPIDs: matchedPIDs
            ))
        }

        return apps.sorted { a, b in
            if a.isRunning != b.isRunning { return a.isRunning }
            if a.isSystem != b.isSystem { return !a.isSystem }
            return a.displayName.localizedCaseInsensitiveCompare(b.displayName) == .orderedAscending
        }
    }

    static func launchApp(config: SSHConfig, appFullDir: String) async throws {
        let q = shellQuote(appFullDir)
        let cmd = """
        printf 'msg::wakeupDevice\\ndat::\\n' > /pps/system/navigator/control 2>/dev/null || true
        printf 'msg::start\\ndat::%s,ORIENTATION=0\\nid::bd_launch\\n' \(q) > /pps/services/launcher/control
        """
        let res = try await run(config: config, remoteCommand: cmd)
        if res.exitCode != 0 {
            throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
        }
    }

    static func killPIDs(config: SSHConfig, pids: [Int], force: Bool = false) async throws {
        guard !pids.isEmpty else { return }
        let list = pids.map(String.init).joined(separator: " ")
        let sig = force ? "-9" : "-15"
        let res = try await run(config: config, remoteCommand: "kill \(sig) \(list) 2>&1 || true")
        if res.exitCode != 0 {
            throw SSHError.commandFailed(res.exitCode, res.stderr.isEmpty ? res.stdout : res.stderr)
        }
    }

    static func uninstallApp(config: SSHConfig, packageId: String) async throws {
        let token = String(UUID().uuidString.prefix(8))
        let jobPath = "/pps/system/installer/upd/current/job.uninst_\(token)"
        let payload = "action::uninstall\npackage_id::\(packageId)\n"
        guard let data = payload.data(using: .utf8) else { return }

        let submitCmd = "umask 000; cat > \(shellQuote(jobPath)) && chmod 666 \(shellQuote(jobPath))"
        let submitRes = try await run(config: config, remoteCommand: submitCmd, stdinData: data)
        if submitRes.exitCode != 0 {
            throw SSHError.commandFailed(submitRes.exitCode, submitRes.stderr)
        }

        defer {
            Task {
                _ = try? await run(config: config, remoteCommand: "rm -f \(shellQuote(jobPath))")
            }
        }

        var lastStatus = ""
        for _ in 1...35 {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            let poll = try await run(config: config, remoteCommand: "cat \(shellQuote(jobPath)) 2>/dev/null || true")
            lastStatus = poll.stdout
            if lastStatus.contains("result::success") {
                return
            }
            if lastStatus.contains("result::failure") || lastStatus.contains("result::error") {
                let errLine = lastStatus.components(separatedBy: .newlines).first(where: { $0.hasPrefix("result::") }) ?? lastStatus
                throw SSHError.commandFailed(1, errLine.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        throw SSHError.commandFailed(1, "等待卸载状态超时：\(lastStatus)")
    }

    // MARK: - BerryCore qpkg Parsers

    static func parseQpkgCatalog(
        packagesText: String,
        featuredText: String,
        installedText: String
    ) -> [QpkgPackage] {
        var featuredNames = Set<String>()
        for raw in featuredText.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let name = line.components(separatedBy: "|").first?.trimmingCharacters(in: .whitespaces) ?? ""
            if !name.isEmpty { featuredNames.insert(name) }
        }

        var installedMap: [String: String] = [:]
        for raw in installedText.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.components(separatedBy: "|")
            if parts.count >= 2 {
                installedMap[parts[0].trimmingCharacters(in: .whitespaces)] = parts[1].trimmingCharacters(in: .whitespaces)
            }
        }

        var result: [QpkgPackage] = []
        var seen = Set<String>()
        for raw in packagesText.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.components(separatedBy: "|")
            guard parts.count >= 5 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, !seen.contains(name) else { continue }
            seen.insert(name)
            let cat = parts[1].trimmingCharacters(in: .whitespaces)
            let ver = parts[2].trimmingCharacters(in: .whitespaces)
            let size = parts[3].trimmingCharacters(in: .whitespaces)
            let desc = parts[4].trimmingCharacters(in: .whitespaces)
            let zip = parts.count >= 6 ? parts[5].trimmingCharacters(in: .whitespaces) : ""
            let rep = parts.count >= 7 ? parts[6].trimmingCharacters(in: .whitespaces) : "none"
            let instVer = installedMap[name]
            result.append(QpkgPackage(
                name: name,
                category: cat.isEmpty ? "other" : cat,
                version: ver,
                size: size,
                description: desc,
                zipFile: zip.isEmpty ? "\(cat)-\(name)-\(ver).zip" : zip,
                replaces: rep.isEmpty ? "none" : rep,
                isFeatured: featuredNames.contains(name),
                isInstalled: instVer != nil,
                installedVersion: instVer
            ))
        }

        return result.sorted { a, b in
            if a.isInstalled != b.isInstalled { return a.isInstalled }
            if a.isFeatured != b.isFeatured { return a.isFeatured }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    static func parseBundledCatalog(_ text: String) -> [BundledToolInfo] {
        var tools: [BundledToolInfo] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.components(separatedBy: "|")
            guard parts.count >= 3 else { continue }
            tools.append(BundledToolInfo(
                name: parts[0].trimmingCharacters(in: .whitespaces),
                category: parts[1].trimmingCharacters(in: .whitespaces),
                description: parts[2...].joined(separator: "|").trimmingCharacters(in: .whitespaces)
            ))
        }
        return tools.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
