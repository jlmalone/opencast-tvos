import Foundation
import Network
import UIKit

// MARK: - FCastServer

/// TCP server on port 46899 with Bonjour advertisement (_fcast._tcp).
/// Manages all active FCastSession connections and dispatches commands to PlayerManager.
@MainActor
@Observable
class FCastServer {

    static let port: UInt16 = 46899

    private var listener: NWListener?
    private(set) var address = ""
    private(set) var failed = false
    private var recovery: Task<Void, Never>?
    private var monitor: NWPathMonitor?
    private var retries = 0
    private let receiverID: String = {
        let key = "ovrcast.receiverID"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()
    private var sessions: [ObjectIdentifier: FCastSession] = [:]
    private let playerManager: PlayerManager

    init(playerManager: PlayerManager) {
        self.playerManager = playerManager
    }

    // MARK: - Lifecycle

    func start() {
        if monitor == nil {
            let path = NWPathMonitor()
            monitor = path
            path.pathUpdateHandler = { [weak self, weak path] _ in
                Task { @MainActor in
                    guard let self, let path, self.monitor === path else { return }
                    if self.failed || (!self.address.isEmpty && self.address != NetworkHelper.getLocalIPAddress()) {
                        self.restart()
                    } else if case .ready = self.listener?.state {
                        self.address = NetworkHelper.getLocalIPAddress() ?? ""
                    }
                }
            }
            path.start(queue: .main)
        }
        guard listener == nil else { return }
        let params = NWParameters.tcp
        params.includePeerToPeer = true
        params.allowLocalEndpointReuse = true

        guard let nwPort = NWEndpoint.Port(rawValue: Self.port),
              let listener = try? NWListener(using: params, on: nwPort) else {
            recover()
            return
        }

        listener.service = NWListener.Service(
            name: UIDevice.current.name,
            type: "_fcast._tcp",
            txtRecord: NetService.data(fromTXTRecord: ["blueJayID": Data(receiverID.utf8)])
        )

        listener.newConnectionHandler = { [weak self, weak listener] connection in
            Task { @MainActor in
                guard let self, let listener, self.listener === listener else { connection.cancel(); return }
                self.handleNewConnection(connection)
            }
        }

        listener.stateUpdateHandler = { [weak self, weak listener] state in
            Task { @MainActor in
                guard let self, let listener, self.listener === listener else { return }
                switch state {
                case .ready:
                    self.address = NetworkHelper.getLocalIPAddress() ?? ""
                    self.retries = 0
                case .failed, .cancelled, .waiting:
                    self.recover()
                default: break
                }
            }
        }

        listener.start(queue: .global(qos: .userInitiated))
        self.listener = listener
        print("FCastServer started on port \(Self.port)")
    }

    private func retireListener() {
        recovery?.cancel()
        recovery = nil
        address = ""
        listener?.cancel()
        listener = nil
    }

    // Rebind the listening socket without dropping established sender controls.
    func restart() {
        retireListener()
        retries = 0
        failed = false
        start()
    }

    private func recover() {
        retireListener()
        guard retries < 3 else { failed = true; return }
        retries += 1
        recovery = Task { [weak self, delay = retries] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            self?.start()
        }
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        retireListener()
        failed = false
        retries = 0
        sessions.values.forEach { $0.cancel() }
        sessions.removeAll()
    }

    // MARK: - Connection Handling

    private func handleNewConnection(_ connection: NWConnection) {
        print("[FCastServer] New connection from \(connection.endpoint)")
        let session = FCastSession(connection: connection)
        session.delegate = self
        sessions[ObjectIdentifier(session)] = session
        session.start()
        // Receiver waits for sender to initiate Version handshake
    }

    // MARK: - Broadcast

    func broadcastPlaybackUpdate() {
        let msg = PlaybackUpdateMessage(
            blueJayAudio: playerManager.audioStatus,
            blueJayPlaybackID: playerManager.blueJayPlaybackID,
            generationTime: Date().timeIntervalSince1970 * 1000,
            state: playerManager.playbackState,
            time: playerManager.currentTime,
            duration: playerManager.duration,
            speed: playerManager.speed
        )
        sessions.values.forEach { $0.send(.playbackUpdate, msg) }
    }

    func broadcastVolumeUpdate() {
        let msg = VolumeUpdateMessage(
            generationTime: Date().timeIntervalSince1970 * 1000,
            volume: playerManager.volume
        )
        sessions.values.forEach { $0.send(.volumeUpdate, msg) }
    }

    func broadcastError(_ message: String) {
        let msg = PlaybackErrorMessage(message: message)
        sessions.values.forEach { $0.send(.playbackError, msg) }
    }

    // MARK: - Message Dispatch

    private func handleMessage(session: FCastSession, opcode: Opcode, data: Data?) {
        switch opcode {
        case .version:
            // Respond with our version
            session.send(.version, VersionMessage(version: 3))

        case .initial:
            let reply = InitialReceiverMessage(
                displayName: UIDevice.current.name,
                blueJayID: receiverID,
                experimentalCapabilities: ReceiverCapabilities(
                    av: AVCapabilities(
                        livestream: LivestreamCapabilities(whep: true)
                    )
                )
            )
            session.send(.initial, reply)
            broadcastPlaybackUpdate()
            broadcastVolumeUpdate()

        case .event:
            guard let data, data.count <= 8192,
                  let caption = try? JSONDecoder().decode(BlueJayCaption.self, from: data),
                  caption.blueJayPlaybackID == playerManager.blueJayPlaybackID,
                  caption.text.utf8.count <= 2048, caption.start >= 0,
                  caption.end >= caption.start, caption.end - caption.start <= 120 else { return }
            playerManager.caption = caption.text.isEmpty ? nil : caption

        case .ping:
            session.send(.pong)

        case .play:
            guard let data, let msg = try? JSONDecoder().decode(PlayMessage.self, from: data) else {
                broadcastError("Invalid play message")
                return
            }
            playerManager.play(message: msg)

        case .pause:
            playerManager.pause()

        case .resume:
            playerManager.resume()

        case .stop:
            playerManager.stop()

        case .seek:
            guard let data, let msg = try? JSONDecoder().decode(SeekMessage.self, from: data) else {
                broadcastError("Invalid seek message")
                return
            }
            playerManager.seek(to: msg.time)

        case .setVolume:
            guard let data, let msg = try? JSONDecoder().decode(SetVolumeMessage.self, from: data) else {
                broadcastError("Invalid volume message")
                return
            }
            playerManager.setVolume(msg.volume)
            broadcastVolumeUpdate()

        case .setSpeed:
            guard let data, let msg = try? JSONDecoder().decode(SetSpeedMessage.self, from: data) else {
                broadcastError("Invalid speed message")
                return
            }
            playerManager.setSpeed(msg.speed)

        case .setPlaylistItem:
            guard let data, let msg = try? JSONDecoder().decode(SetPlaylistItemMessage.self, from: data) else {
                broadcastError("Invalid playlist item message")
                return
            }
            playerManager.setPlaylistItem(index: msg.itemIndex)

        case .playUpdate:
            // Sender is updating the playlist contents
            guard let data, let msg = try? JSONDecoder().decode(PlayUpdateMessage.self, from: data) else {
                broadcastError("Invalid play update message")
                return
            }
            playerManager.playlist = msg.items

        default:
            break
        }
    }
}

// MARK: - FCastSessionDelegate

extension FCastServer: FCastSessionDelegate {
    nonisolated func session(_ session: FCastSession, didReceive opcode: Opcode, data: Data?) {
        Task { @MainActor [weak self] in
            self?.handleMessage(session: session, opcode: opcode, data: data)
        }
    }

    nonisolated func sessionDidDisconnect(_ session: FCastSession) {
        Task { @MainActor [weak self] in
            self?.sessions.removeValue(forKey: ObjectIdentifier(session))
        }
    }
}
