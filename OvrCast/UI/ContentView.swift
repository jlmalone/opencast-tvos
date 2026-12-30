import SwiftUI
import UIKit

// MARK: - ContentView
//
// Must be a separate View struct so @Observable tracking fires inside
// View.body (App.body with WindowGroup doesn't trigger it reliably).

struct ContentView: View {
    let playerManager: PlayerManager
    let port: UInt16

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ipAddress = ""
    @State private var showError = false
    @State private var errorText = ""
    @State private var visibleVolume: PlayerManager.VolumeNotice?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if playerManager.isPresenting {
                switch playerManager.activeBackend {
                case .avPlayer:
                    PlayerView(player: playerManager.avPlayer)
                        .onExitCommand { playerManager.stop() }
                        .ignoresSafeArea()
                case .vlc:
                    VLCPlayerView(playerManager: playerManager)
                        .ignoresSafeArea()
                case .image:
                    if let imageURL = playerManager.imageURL {
                        ImageDisplayView(url: imageURL) {
                            playerManager.stop()
                        }
                    }
                case .webrtc:
                    WebRTCPlayerView(playerManager: playerManager)
                        .ignoresSafeArea()
                }
            } else {
                IdleView(
                    deviceName: UIDevice.current.name,
                    ipAddress: ipAddress,
                    port: port,
                    onPlaySample: { playerManager.playSample() }
                )
            }

            if playerManager.isPresenting, let caption = playerManager.caption,
               playerManager.currentTime >= caption.start, playerManager.currentTime < caption.end {
                VStack {
                    Spacer()
                    Text(verbatim: caption.text)
                        .font(.system(size: 42, weight: .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .lineLimit(3)
                        .padding(.horizontal, 16).padding(.vertical, 6)
                        .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 8))
                }
                .padding(.horizontal, 140).padding(.bottom, 80)
                .allowsHitTesting(false)
            }

            // Error banner — shown when a cast attempt fails (unsupported format, etc.)
            if showError {
                VStack {
                    Spacer()
                    HStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                            .font(.system(size: 28))
                            .accessibilityHidden(true)
                        Text(errorText)
                            .font(.system(size: 22))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 40)
                    .padding(.vertical, 24)
                    .background(.ultraThinMaterial)
                    .cornerRadius(16)
                    .padding(.bottom, 60)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Error: \(errorText)")
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if let notice = visibleVolume {
                HStack(spacing: 18) {
                    Image(systemName: notice.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(notice.label)  \(Int((notice.level * 100).rounded()))%")
                            .font(.system(size: 24, weight: .medium).monospacedDigit())
                        ProgressView(value: notice.level).tint(.white)
                    }
                    .frame(width: 260)
                }
                .foregroundStyle(.white)
                .padding(24)
                .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 22))
                .padding(48)
                .allowsHitTesting(false)
                .accessibilityElement(children: .combine)
            }
        }
        .task(id: playerManager.volumeNotice?.id) {
            visibleVolume = playerManager.volumeNotice
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            visibleVolume = nil
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: showError)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: playerManager.isPresenting)
        .onAppear {
            ipAddress = NetworkHelper.getLocalIPAddress() ?? ""
        }
        .onChange(of: playerManager.lastError) { _, newError in
            guard let newError else { return }
            errorText = newError
            withAnimation { showError = true }
            // Announce error to VoiceOver
            UIAccessibility.post(notification: .announcement, argument: "Error: \(newError)")
            // Auto-dismiss after 6 seconds
            Task {
                try? await Task.sleep(for: .seconds(6))
                withAnimation { showError = false }
            }
        }
    }
}
