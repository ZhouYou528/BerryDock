import Foundation
import AppKit
import Darwin

/// Persistent interactive PTY-backed SSH shell session inside BerryDock.
/// Uses `openpty` + `/usr/bin/ssh -tt` through LocalNetworkBridge so the user has a real,
/// stateful BB10 shell (persistent `cd`, env, BerryCore PATH, Ctrl+C, interactive prompts)
/// without ever touching the phone's physical keyboard.
@MainActor
final class InteractiveTerminalSession: ObservableObject {
    @Published var isActive: Bool = false
    @Published var isStarting: Bool = false
    @Published var statusText: String = "未启动交互会话"
    @Published var outputText: String = ""
    @Published var scrollVersion: Int = 0

    private var masterFD: Int32 = -1
    private var readSource: DispatchSourceRead?
    private var process: Process?
    private let maxBufferChars = 120_000

    func start(config: SSHConfig, loadBerryCore: Bool, isEnglish: Bool = false) {
        stop()

        let expandedKey = (config.keyPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expandedKey) else {
            appendSystemLine(isEnglish ? "[Error] SSH private key not found: \(expandedKey)" : "[错误] 找不到 SSH 私钥：\(expandedKey)")
            return
        }

        let bridgePort: UInt16
        do {
            bridgePort = try LocalNetworkBridge.shared.ensureListening(
                targetHost: config.host,
                targetPort: config.port
            )
        } catch {
            appendSystemLine(isEnglish ? "[Error] Failed to start Local Network bridge: \(error.localizedDescription)" : "[错误] 无法启动局域网桥接：\(error.localizedDescription)")
            return
        }

        var mfd: Int32 = -1
        var sfd: Int32 = -1
        var ws = winsize(ws_row: 36, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&mfd, &sfd, nil, nil, &ws) == 0 else {
            appendSystemLine(isEnglish ? "[Error] Failed to allocate PTY (openpty errno=\(errno))" : "[错误] 无法创建 macOS 伪终端 (openpty errno=\(errno))")
            return
        }

        isStarting = true
        statusText = isEnglish ? "Starting SSH session..." : "正在建立 SSH 交互会话..."
        appendSystemLine(isEnglish ? "─── Connecting to \(config.user)@\(config.host):\(config.port) ───" : "─── 正在连接 \(config.user)@\(config.host):\(config.port) ───")

        let slaveHandle = FileHandle(fileDescriptor: sfd, closeOnDealloc: true)

        // Build clean remote login shell bootstrap command.
        // Inside BerryDock's embedded scrollback view, disable interactive pagers (less/more/qpkg paginate)
        // so commands like `qpkg ports` or `git log` never freeze waiting for `q` at "(END)".
        let remoteInit: String
        if loadBerryCore {
            remoteInit = """
            export TERM=xterm-256color
            export BERRYCORE_QUIET=1
            export PAGER=cat
            export GIT_PAGER=cat
            export MANPAGER=cat
            export PATH="/base/bin:/base/usr/bin:/bin:/usr/bin:/sbin:/usr/sbin:$PATH"
            if [ -f /accounts/1000/shared/misc/berrycore/env.sh ]; then
              . /accounts/1000/shared/misc/berrycore/env.sh >/dev/null 2>&1
            fi
            if [ -x /accounts/1000/shared/misc/berrycore/bin/bash ]; then
              cat > /tmp/bd_bashrc <<'BDRC'
            [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
            [ -f /accounts/1000/shared/misc/berrycore/env.sh ] && BERRYCORE_QUIET=1 . /accounts/1000/shared/misc/berrycore/env.sh >/dev/null 2>&1
            export PAGER=cat GIT_PAGER=cat MANPAGER=cat
            less() { local f=(); for a in "$@"; do [[ "$a" == -* ]] || f+=("$a"); done; if ((${#f[@]})); then cat "${f[@]}"; else cat; fi; }
            more() { less "$@"; }
            qpkg() {
              case "$1" in
                ports|catalog|bins|available|search|list|info|show|help|--help|-h)
                  command qpkg "$@" | cat ;;
                *)
                  command qpkg "$@" ;;
              esac
            }
            PS1='root@bb10:\\w# '
            BDRC
              exec /accounts/1000/shared/misc/berrycore/bin/bash --init-file /tmp/bd_bashrc -i
            else
              exec /bin/sh -i
            fi
            """
        } else {
            remoteInit = """
            export TERM=xterm-256color
            export PAGER=cat
            export GIT_PAGER=cat
            export PATH="/base/bin:/base/usr/bin:/bin:/usr/bin:/sbin:/usr/sbin:$PATH"
            exec /bin/sh -i
            """
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        proc.arguments = [
            "-tt",
            "-i", expandedKey,
            "-p", String(bridgePort),
            "-o", "HostKeyAlias=\(config.host)",
            "-o", "IdentitiesOnly=yes",
            "-o", "BatchMode=yes",
            "-o", "StrictHostKeyChecking=accept-new",
            "-o", "ControlMaster=no",
            "-o", "KexAlgorithms=diffie-hellman-group14-sha1,diffie-hellman-group1-sha1",
            "-o", "HostKeyAlgorithms=ssh-rsa",
            "-o", "PubkeyAcceptedAlgorithms=ssh-rsa",
            "-o", "Ciphers=aes128-ctr,aes192-ctr,aes256-ctr,aes128-cbc,3des-cbc",
            "-o", "MACs=hmac-sha1",
            "\(config.user)@127.0.0.1",
            remoteInit
        ]
        proc.standardInput = slaveHandle
        proc.standardOutput = slaveHandle
        proc.standardError = slaveHandle

        // Set master non-blocking for DispatchSourceRead
        let flags = fcntl(mfd, F_GETFL)
        _ = fcntl(mfd, F_SETFL, flags | O_NONBLOCK)

        self.masterFD = mfd
        self.process = proc

        let source = DispatchSource.makeReadSource(fileDescriptor: mfd, queue: DispatchQueue.global(qos: .userInteractive))
        source.setEventHandler { [weak self] in
            var buf = [UInt8](repeating: 0, count: 8192)
            let n = read(mfd, &buf, buf.count)
            if n > 0 {
                let data = Data(buf[0..<n])
                let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
                Task { @MainActor [weak self] in
                    self?.appendRawOutput(text)
                }
            } else if n == 0 {
                source.cancel()
            }
        }
        source.setCancelHandler {
            close(mfd)
        }
        self.readSource = source
        source.resume()

        proc.terminationHandler = { [weak self] p in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let code = p.terminationStatus
                self.isActive = false
                self.isStarting = false
                self.statusText = isEnglish ? "Session ended (exit \(code))" : "会话已结束 (退出码 \(code))"
                self.appendSystemLine(isEnglish ? "\n─── SSH session closed (exit \(code)) ───" : "\n─── SSH 会话已关闭 (退出码 \(code)) ───")
                if let src = self.readSource {
                    src.cancel()
                    self.readSource = nil
                }
                self.masterFD = -1
                self.process = nil
            }
        }

        do {
            try proc.run()
            // Parent no longer needs slave FD once spawned
            try? slaveHandle.close()
            isActive = true
            isStarting = false
            statusText = isEnglish ? "Online (\(config.host))" : "交互会话在线 (\(config.host))"
        } catch {
            source.cancel()
            self.readSource = nil
            self.masterFD = -1
            self.process = nil
            isActive = false
            isStarting = false
            statusText = isEnglish ? "Launch failed" : "启动失败"
            appendSystemLine(isEnglish ? "[Error] Failed to start SSH session: \(error.localizedDescription)" : "[错误] 无法启动 SSH 交互会话：\(error.localizedDescription)")
        }
    }

    func sendCommand(_ line: String) {
        sendRaw(line + "\n")
    }

    func sendRaw(_ text: String) {
        guard masterFD >= 0, let data = text.data(using: .utf8) else { return }
        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return }
            _ = write(masterFD, base, data.count)
        }
    }

    func sendCtrlC() {
        sendRaw("\u{03}")
    }

    func sendCtrlD() {
        sendRaw("\u{04}")
    }

    func clearOutput() {
        outputText = ""
        scrollVersion += 1
    }

    func stop() {
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        if let src = readSource {
            src.cancel()
            readSource = nil
        } else if masterFD >= 0 {
            close(masterFD)
        }
        masterFD = -1
        isActive = false
        isStarting = false
        statusText = "未启动交互会话"
    }

    private func appendSystemLine(_ line: String) {
        if !outputText.isEmpty && !outputText.hasSuffix("\n") {
            outputText += "\n"
        }
        outputText += line + "\n"
        trimIfNeeded()
        scrollVersion += 1
    }

    private func appendRawOutput(_ chunk: String) {
        let cleaned = Self.sanitizeTerminalChunk(chunk)
        guard !cleaned.isEmpty else { return }

        // Handle backspaces cleanly
        if cleaned.contains("\u{08}") {
            var current = outputText
            for ch in cleaned {
                if ch == "\u{08}" {
                    if !current.isEmpty && current.last != "\n" {
                        current.removeLast()
                    }
                } else {
                    current.append(ch)
                }
            }
            outputText = current
        } else {
            outputText += cleaned
        }

        trimIfNeeded()
        scrollVersion += 1
    }

    private func trimIfNeeded() {
        if outputText.count > maxBufferChars {
            outputText = String(outputText.suffix(maxBufferChars * 3 / 4))
        }
    }

    /// Strips terminal control sequences (OSC, CSI, charset escapes) and normalizes CRLF,
    /// leaving clean readable text for the embedded dark console view.
    static func sanitizeTerminalChunk(_ raw: String) -> String {
        var s = raw.replacingOccurrences(of: "\r\n", with: "\n")
        // Strip OSC sequences: ESC ] ... (BEL or ESC \)
        if let osc = try? NSRegularExpression(pattern: "\\u001B\\][^\\u0007\\u001B]*(?:\\u0007|\\u001B\\\\)") {
            s = osc.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
        }
        // Strip CSI sequences: ESC [ ... final byte
        if let csi = try? NSRegularExpression(pattern: "\\u001B\\[[0-9;?]*[ -/]*[@-~]") {
            s = csi.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
        }
        // Strip 2-byte ESC sequences (charset, keypad, etc.)
        if let esc = try? NSRegularExpression(pattern: "\\u001B[()\\*+][0-9A-Za-z]|\\u001B[=>M78c]") {
            s = esc.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
        }
        // Convert standalone CR to newline if followed by text, else strip
        s = s.replacingOccurrences(of: "\r", with: "")
        // Strip BEL
        s = s.replacingOccurrences(of: "\u{07}", with: "")
        return s
    }

    /// Launches a full native macOS Terminal.app window connected straight to the BB10 device
    /// with legacy SSH algorithms + optional BerryCore env (best for vim, nano, mc, top, bcllm).
    static func openInMacTerminal(config: SSHConfig, loadBerryCore: Bool) throws {
        let expandedKey = (config.keyPath as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expandedKey) else {
            throw SSHError.invalidKeyFile(expandedKey)
        }

        let scriptPath = "/tmp/berrydock_ssh_\(ProcessInfo.processInfo.processIdentifier)_\(UUID().uuidString.prefix(6)).command"
        let remoteCmd: String
        if loadBerryCore {
            remoteCmd = "export PATH=\"/base/bin:/base/usr/bin:/bin:/usr/bin:/sbin:/usr/sbin:$PATH\"; [ -f /accounts/1000/shared/misc/berrycore/env.sh ] && . /accounts/1000/shared/misc/berrycore/env.sh; if [ -x /accounts/1000/shared/misc/berrycore/bin/bash ]; then exec /accounts/1000/shared/misc/berrycore/bin/bash -i; else exec /bin/sh -i; fi"
        } else {
            remoteCmd = "export PATH=\"/base/bin:/base/usr/bin:/bin:/usr/bin:/sbin:/usr/sbin:$PATH\"; exec /bin/sh -i"
        }

        let qKey = SSHService.shellQuote(expandedKey)
        let qTarget = SSHService.shellQuote("\(config.user)@\(config.host)")
        let qRemote = SSHService.shellQuote(remoteCmd)
        let qSelf = SSHService.shellQuote(scriptPath)

        let content = """
        #!/bin/zsh
        clear
        echo "=== BerryDock -> BlackBerry 10 (\(config.host):\(config.port)) ==="
        rm -f \(qSelf)
        exec /usr/bin/ssh -tt \\
          -i \(qKey) \\
          -p \(config.port) \\
          -o IdentitiesOnly=yes \\
          -o StrictHostKeyChecking=accept-new \\
          -o KexAlgorithms=diffie-hellman-group14-sha1,diffie-hellman-group1-sha1 \\
          -o HostKeyAlgorithms=ssh-rsa \\
          -o PubkeyAcceptedAlgorithms=ssh-rsa \\
          -o Ciphers=aes128-ctr,aes192-ctr,aes256-ctr,aes128-cbc,3des-cbc \\
          -o MACs=hmac-sha1 \\
          \(qTarget) \(qRemote)
        """

        try content.write(toFile: scriptPath, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptPath)

        let termURL = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        let scriptURL = URL(fileURLWithPath: scriptPath)
        NSWorkspace.shared.open([scriptURL], withApplicationAt: termURL, configuration: NSWorkspace.OpenConfiguration())
    }
}
