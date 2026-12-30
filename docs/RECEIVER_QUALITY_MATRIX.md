# OvrCast receiver quality matrix (CME-005)

Quality closure for advertised FCast v3 receiver behavior. Builds on
[RECEIVER_ACCEPTANCE_BASELINE.md](RECEIVER_ACCEPTANCE_BASELINE.md) (CME-004). This ticket adds a
**behavior verification matrix**, static code-path audit, bounded build evidence, and targeted fixes
for reproducible gaps found without physical Apple TV hardware on the build host.

**Related:** [CME-005.md](../../IdeaProjects/cinemaphile/docs/roadmap/CME-005.md),
[GRAYJAY_UPSTREAM_INVENTORY.md](../../IdeaProjects/cinemaphile/docs/GRAYJAY_UPSTREAM_INVENTORY.md)
(sender pin references), `tools/fcast-sender.py` (LAN test helper when a receiver is running).

## Evidence classes (this close)

| Class | CME-005 claim | Notes |
| --- | --- | --- |
| Static | Yes | Matrix below, source trace, handshake version fix, transport decode errors |
| Build | Yes | Unsigned `appletvos` **BUILD SUCCEEDED** 2026-09-15 (post-fix revision) |
| Simulator | No | No tvOS Simulator runtime installed on build host |
| Device | No | No paired Apple TV; `xcrun devicectl list` shows no tvOS target |
| Deployed | Unchanged | Store 1.6 **REJECTED** per CME-004 handoff; not re-queried |
| Live listing | No | Publication remains **CME-006** |

## Source revision

| Item | Value |
| --- | --- |
| Repository | `/Users/joseph.malone/ios_code/opencast-tvos` |
| Git revision | Record at accept: `git log -1 --format=%h -- docs/RECEIVER_QUALITY_MATRIX.md` |
| Marketing / build | 1.6 (3) per Xcode project |
| Sender pins (reference) | Grayjay Android tag `391` @ `a1cbdfdc`; Desktop tag `18` @ `3fb6e99b` (CME-022) |
| FCast desktop | Latest from [fcast.org](https://fcast.org); protocol v3 |

Build command (same as CME-004):

```bash
xcodebuild -workspace OvrCast.xcworkspace -scheme OvrCast \
  -sdk appletvos -destination 'generic/platform=tvOS' CODE_SIGNING_ALLOWED=NO build
```

## Behavior matrix

**Legend:** Static = implementation present and reviewed in source. Device = exercised on physical
Apple TV with a real sender (owner gate for this close).

| Area | Advertised | Static (CME-005) | Device (owner) | Primary sources |
| --- | --- | --- | --- | --- |
| Bonjour `_fcast._tcp` | Yes | Listener service on device name; peer-to-peer enabled | Not run | `FCastServer.start` |
| TCP accept port 46899 | Yes | `NWListener` on 46899 | Not run | `FCastServer` |
| Version opcode 11 → v3 | Yes | Responds `VersionMessage(version: 3)` | Not run | `FCastServer.handleMessage` |
| Initial opcode 14 + WHEP cap | Yes | `InitialReceiverMessage` + `experimentalCapabilities.av.livestream.whep` | Not run | `FCastServer`, `FCastPackets` |
| Initial `appVersion` matches build | Yes | **Fixed:** reads `CFBundleShortVersionString` + build (was stale `1.4.0`) | Not run | `FCastAppMetadata`, `FCastPackets` |
| Ping / pong | Yes | Echo pong on ping | Not run | `FCastServer` |
| Play + backend routing | Yes | MIME/extension routing to AVPlayer, VLC, image, WHEP | Not run | `PlayerManager.selectBackend` |
| Play Sample + mirror fallback | Yes | Bundled MP4 first, then two legacy mirrors on failure | Not run | `PlayerManager.playSample` |
| Pause / resume / stop | Yes | Per-backend transport | Not run | `PlayerManager`, `FCastServer` |
| Seek | Yes | Bounded seek; invalid JSON → `PlaybackError` (**fixed**) | Not run | `FCastServer`, `PlayerManager` |
| Volume + speed | Yes | AVPlayer + VLC; invalid JSON → `PlaybackError` (**fixed**) | Not run | `FCastServer`, `PlayerManager` |
| Playback updates to sender | Yes | `onStateChange` → `broadcastPlaybackUpdate` | Not run | `OvrCastApp`, `FCastServer` |
| Playback errors to sender + UI | Yes | `onPlaybackError` + idle banner / VoiceOver | Not run | `ContentView`, `PlayerManager` |
| Playlist opcode 15 (`playUpdate`) | Yes | Replaces `playlist` array | Not run | `FCastServer`, `PlayerManager` |
| Playlist opcode 16 (`setPlaylistItem`) | Yes | Index bounds check + error | Not run | `PlayerManager.setPlaylistItem` |
| Sender disconnect | Yes | Session removed; playback continues (no auto-stop) | Not run | `FCastSession`, `FCastServer` |
| Sender reconnect | Yes | New TCP session; full handshake again | Not run | Connection model |
| HTTP headers on play | Yes | AVPlayer asset options; VLC `--http-user-agent` / referrer | Not run | `PlayerManager.playWithAVPlayer/VLC` |
| HLS / MP4 / MOV / audio | Yes | AVPlayer | Not run | `PlayerManager` |
| MKV / WebM / AVI / TS | Yes | TVVLCKit dynamic | Not run | `PlayerManager`, Podfile |
| Images | Yes | `ImageDisplayView` | Not run | `PlayerManager`, `ContentView` |
| WHEP mirroring | Yes | `WHEPClient` + WebRTC view | Not run | `PlayerManager`, `WHEPClient` |
| MPEG-DASH | No | Not routed (README) | N/A | — |
| Event subscribe 17/18 | Planned | Opcodes defined; no handler | N/A | `FCastPackets` |

## Fixes in this ticket (build-verified)

1. **Stale Initial `appVersion`:** Handshake reported `1.4.0` while the app ships **1.6 (3)**.
   Senders and support logs now receive `FCastAppMetadata.receiverVersionString`.
2. **Silent transport decode failures:** Malformed seek, volume, or speed JSON was ignored. Receiver
   now emits `PlaybackError` with a short message (matches play / playlist error behavior).

No App Store submission, signing, or archive export in this ticket.

## Owner device sign-off (before CME-006 demo capture)

Run on **physical Apple TV**, tvOS 17+, with the exact release candidate, same Wi‑Fi as senders.

| Step | Sender | Pass criterion |
| --- | --- | --- |
| 1 | OS | Local Network **Allow** for OvrCast |
| 2 | FCast desktop or Grayjay | mDNS lists Apple TV name |
| 3 | Same sender | Version + Initial succeed; `appVersion` matches the installed build in sender logs if visible |
| 4 | Same sender | Cast HLS or MP4; picture and audio |
| 5 | Same sender | Pause, resume, seek, volume, speed reflected on TV and in sender UI |
| 6 | Same sender | Stop; idle screen returns |
| 7 | Same sender | Disconnect sender app or kill TCP; reconnect and cast again |
| 8 | Optional second sender | Android Grayjay vs desktop: same steps 3–7 |
| 9 | On TV only | **Play Sample** plays without a sender |
| 10 | Optional | MKV or WebM URL; VLC path |
| 11 | Optional | WHEP screen mirror from capable sender |

Record date, Apple TV model, tvOS version, sender app versions, and any failures in
`organiser/work/ovrcast.md`. Do not commit owner captures or credentials.

## Cinemaphile cross-link

Ticket **CME-005** acceptance rollup:
`IdeaProjects/cinemaphile/docs/roadmap/CME-005.md`.
