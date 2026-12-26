import Foundation
import Network

/// In-process TCP bridge using Apple's native Network.framework (`NWConnection`).
/// macOS Sequoia / macOS 27 sometimes fails to attribute Local Network permission to child
/// `/usr/bin/ssh` processes spawned by locally signed apps. By having BerryDock itself open the
/// LAN connection via `NWConnection` and exposing a loopback-only `127.0.0.1` port to `/usr/bin/ssh`,
/// every LAN packet originates directly from BerryDock's own Network.framework stack.
final class LocalNetworkBridge: @unchecked Sendable {
    static let shared = LocalNetworkBridge()

    private let queue = DispatchQueue(label: "com.local.BerryDock.bridge", qos: .userInitiated)
    private let lock = NSLock()

    private var listener: NWListener?
    private var localPort: UInt16 = 0
    private var targetHost: String = "192.168.1.100"
    private var targetPort: UInt16 = 22
    private var lastRemoteError: String?

    private init() {}

    func ensureListening(targetHost: String, targetPort: Int) throws -> UInt16 {
        lock.lock()
        self.targetHost = targetHost
        self.targetPort = UInt16(clamping: targetPort)
        self.lastRemoteError = nil
        if let existing = listener, existing.state == .ready, localPort > 0 {
            let p = localPort
            lock.unlock()
            return p
        }
        lock.unlock()

        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        params.allowLocalEndpointReuse = true

        let newListener = try NWListener(using: params)
        let sema = DispatchSemaphore(value: 0)
        var startError: Error?
        var boundPort: UInt16 = 0

        newListener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                boundPort = newListener.port?.rawValue ?? 0
                self?.lock.lock()
                self?.localPort = boundPort
                self?.listener = newListener
                self?.lock.unlock()
                sema.signal()
            case .failed(let err):
                startError = err
                self?.lock.lock()
                self?.listener = nil
                self?.localPort = 0
                self?.lock.unlock()
                sema.signal()
            default:
                break
            }
        }

        newListener.newConnectionHandler = { [weak self] clientConn in
            self?.handleIncoming(clientConn)
        }

        newListener.start(queue: queue)
        let waitRes = sema.wait(timeout: .now() + 3.0)
        if waitRes == .timedOut {
            newListener.cancel()
            throw SSHError.processLaunchFailed("本地桥接监听启动超时")
        }
        if let err = startError {
            throw SSHError.processLaunchFailed("本地桥接监听失败：\(err.localizedDescription)")
        }
        guard boundPort > 0 else {
            throw SSHError.processLaunchFailed("本地桥接端口分配失败")
        }
        return boundPort
    }

    func consumeLastRemoteError() -> String? {
        lock.lock()
        defer { lock.unlock() }
        let err = lastRemoteError
        lastRemoteError = nil
        return err
    }

    private func setLastRemoteError(_ msg: String) {
        lock.lock()
        lastRemoteError = msg
        lock.unlock()
    }

    private func handleIncoming(_ client: NWConnection) {
        lock.lock()
        let host = targetHost
        let port = targetPort
        lock.unlock()

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            client.cancel()
            return
        }

        let params = NWParameters.tcp
        let remote = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: params)
        let session = RelaySession(client: client, remote: remote, queue: queue) { [weak self] errMsg in
            self?.setLastRemoteError(errMsg)
        }
        session.start()
    }
}

private final class RelaySession: @unchecked Sendable {
    private let client: NWConnection
    private let remote: NWConnection
    private let queue: DispatchQueue
    private let onError: (String) -> Void
    private var closed = false
    private var startedPumping = false
    private var halfClosedCount = 0

    init(client: NWConnection, remote: NWConnection, queue: DispatchQueue, onError: @escaping (String) -> Void) {
        self.client = client
        self.remote = remote
        self.queue = queue
        self.onError = onError
    }

    func start() {
        var clientReady = false
        var remoteReady = false

        let tryPump = { [self] in
            if clientReady && remoteReady && !self.startedPumping && !self.closed {
                self.startedPumping = true
                self.pump(from: self.client, to: self.remote)
                self.pump(from: self.remote, to: self.client)
            }
        }

        // Guard against stuck .waiting state if LAN is unreachable
        queue.asyncAfter(deadline: .now() + 10.0) { [self] in
            if !self.startedPumping && !self.closed {
                self.onError("局域网连接 10 秒未建立（请检查手机 IP 与 macOS 本地网络权限）")
                self.closeBoth()
            }
        }

        client.stateUpdateHandler = { [self] state in
            switch state {
            case .ready:
                clientReady = true
                tryPump()
            case .failed, .cancelled:
                self.closeBoth()
            default:
                break
            }
        }

        remote.stateUpdateHandler = { [self] state in
            switch state {
            case .ready:
                remoteReady = true
                tryPump()
            case .waiting(let err):
                let desc = err.localizedDescription
                if desc.localizedCaseInsensitiveContains("refused") || desc.contains("61") {
                    self.onError("手机 22 端口拒绝连接（sshd 未运行）")
                    self.closeBoth()
                } else {
                    self.onError("等待局域网连接 (\(desc))")
                }
            case .failed(let err):
                self.onError("局域网连接失败：\(err.localizedDescription)")
                self.closeBoth()
            case .cancelled:
                self.closeBoth()
            default:
                break
            }
        }

        client.start(queue: queue)
        remote.start(queue: queue)
    }

    private func markHalfClosed() {
        halfClosedCount += 1
        if halfClosedCount >= 2 {
            closeBoth()
        }
    }

    private func pump(from src: NWConnection, to dst: NWConnection) {
        src.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [self] data, _, isComplete, error in
            if self.closed { return }

            if let data = data, !data.isEmpty {
                dst.send(content: data, isComplete: isComplete, completion: .contentProcessed { sendErr in
                    if sendErr != nil {
                        self.closeBoth()
                        return
                    }
                    if isComplete {
                        self.markHalfClosed()
                    } else if error == nil {
                        self.pump(from: src, to: dst)
                    } else {
                        self.closeBoth()
                    }
                })
            } else if isComplete {
                dst.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                    self.markHalfClosed()
                })
            } else if error != nil {
                self.closeBoth()
            } else {
                self.pump(from: src, to: dst)
            }
        }
    }

    private func closeBoth() {
        if closed { return }
        closed = true
        client.cancel()
        remote.cancel()
    }
}
