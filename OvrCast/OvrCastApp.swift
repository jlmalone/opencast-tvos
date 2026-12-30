import SwiftUI

@main
struct OvrCastApp: App {

    @State private var playerManager = PlayerManager()
    @State private var server: FCastServer?
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            // ContentView is a proper View struct — @Observable tracking works
            // correctly inside View.body (not App.body). This is critical for
            // playerManager.isPresenting changes to trigger UI updates.
            ContentView(playerManager: playerManager, server: server)
                .onAppear { setup() }
                .onChange(of: phase) { _, value in
                    if value == .active { setup() }
                    if value == .background { server?.stop() }
                }
        }
    }

    @MainActor
    private func setup() {
        if let server { server.start(); return }
        let srv = FCastServer(playerManager: playerManager)
        server = srv
        playerManager.onStateChange = { [weak srv] in
            srv?.broadcastPlaybackUpdate()
        }
        playerManager.onPlaybackError = { [weak srv] message in
            srv?.broadcastError(message)
        }
        srv.start()
    }
}
