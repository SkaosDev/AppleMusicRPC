import Darwin
import Foundation
import MusicRPCCore

/// Connection to the Discord desktop app through its local Unix socket
/// (`$TMPDIR/discord-ipc-0` … `-9`). Reconnects on its own every 10 s.
@MainActor
final class DiscordIPC {
    enum State: Equatable {
        case disconnected
        case connecting
        /// Handshake accepted: activities can be sent.
        case ready
    }

    var onStateChange: ((State) -> Void)?
    private(set) var state: State = .disconnected {
        didSet { if state != oldValue { onStateChange?(state) } }
    }

    private let clientID: String
    private var socketFD: Int32 = -1
    private var readSource: DispatchSourceRead?
    private var buffer = Data()
    private var retryTask: Task<Void, Never>?
    private static let retryDelay: Duration = .seconds(10)

    init(clientID: String) {
        self.clientID = clientID
    }

    func start() {
        connect()
    }

    /// `nil` clears the presence. Ignored while not connected: the owner resends on `.ready`.
    func setActivity(_ activity: Activity?) {
        guard state == .ready else { return }
        let payload = DiscordProtocol.setActivityPayload(
            activity, pid: ProcessInfo.processInfo.processIdentifier, nonce: UUID().uuidString
        )
        send(DiscordFrame(opcode: .frame, payload: payload))
    }

    // MARK: - Connection

    private func connect() {
        retryTask?.cancel()
        retryTask = nil
        guard socketFD < 0 else { return }
        state = .connecting

        // A crashed Discord can leave a dead socket file behind: try each one in turn.
        for path in Self.candidatePaths() {
            guard let fd = Self.openSocket(path: path) else { continue }
            attach(fd)
            Log.discord.info("Socket ouverte : \(path, privacy: .public)")
            send(DiscordFrame(opcode: .handshake, payload: DiscordProtocol.handshakePayload(clientID: clientID)))
            return
        }
        state = .disconnected
        scheduleRetry()
    }

    private static func candidatePaths() -> [String] {
        let directory = NSTemporaryDirectory() as NSString
        return (0..<10)
            .map { directory.appendingPathComponent("discord-ipc-\($0)") }
            .filter { FileManager.default.fileExists(atPath: $0) }
    }

    private static func openSocket(path: String) -> Int32? {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }

        // Without this, writing to a socket Discord just closed kills the app with SIGPIPE.
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(path.utf8)
        guard pathBytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
            close(fd)
            return nil
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: pathBytes) }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        let result = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard result == 0 else {
            close(fd)
            return nil
        }
        return fd
    }

    private func attach(_ fd: Int32) {
        socketFD = fd
        buffer.removeAll()
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.readAvailable() }
        }
        source.setCancelHandler { close(fd) }
        readSource = source
        source.resume()
    }

    private func disconnect(retry: Bool) {
        readSource?.cancel() // the cancel handler closes the socket
        readSource = nil
        socketFD = -1
        buffer.removeAll()
        state = .disconnected
        if retry { scheduleRetry() }
    }

    private func scheduleRetry() {
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: Self.retryDelay)
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }

    // MARK: - Reading and writing

    private func readAvailable() {
        guard socketFD >= 0 else { return }
        var chunk = [UInt8](repeating: 0, count: 16 * 1024)
        let count = read(socketFD, &chunk, chunk.count)
        guard count > 0 else {
            Log.discord.info("Discord a fermé la connexion")
            disconnect(retry: true)
            return
        }
        buffer.append(contentsOf: chunk[0..<count])
        do {
            for frame in try DiscordFrame.decodeAll(from: &buffer) {
                handle(frame)
                if socketFD < 0 { return } // a close frame was just handled
            }
        } catch {
            Log.discord.error("Données illisibles de Discord : \(String(describing: error), privacy: .public)")
            disconnect(retry: true)
        }
    }

    private func handle(_ frame: DiscordFrame) {
        switch frame.opcode {
        case .ping:
            send(DiscordFrame(opcode: .pong, payload: frame.payload))
        case .close:
            let reason = DiscordProtocol.event(in: frame.payload).map { String(describing: $0) } ?? "?"
            Log.discord.error("Discord a refusé la connexion : \(reason, privacy: .public)")
            disconnect(retry: true)
        case .frame:
            switch DiscordProtocol.event(in: frame.payload) {
            case .ready:
                Log.discord.info("Connecté à Discord")
                state = .ready
            case let .error(code, message):
                Log.discord.error("Discord a refusé une commande (\(code ?? -1)) : \(message ?? "", privacy: .public)")
            default:
                break
            }
        case .handshake, .pong:
            break
        }
    }

    private func send(_ frame: DiscordFrame) {
        let fd = socketFD
        guard fd >= 0 else { return }
        let data = frame.encoded()
        let written = data.withUnsafeBytes { raw -> Bool in
            guard let base = raw.baseAddress else { return true }
            var offset = 0
            while offset < raw.count {
                let n = write(fd, base + offset, raw.count - offset)
                if n < 0, errno == EINTR { continue }
                if n <= 0 { return false }
                offset += n
            }
            return true
        }
        if !written {
            Log.discord.error("Écriture impossible sur la socket Discord")
            disconnect(retry: true)
        }
    }
}
