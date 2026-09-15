# OvrCast receiver acceptance baseline (CME-004)

Baseline for the FCast-compatible tvOS receiver track in the Cinemaphile ecosystem. This ticket
records **static and build** evidence only. It does not claim simulator exercise, physical Apple TV
runs, App Store Connect live queries, or a hosted reviewer demo video unless explicitly labeled.

**Related:** [APP_REVIEW_DEMO_VIDEO.md](APP_REVIEW_DEMO_VIDEO.md) (shot list and review copy),
[README.md](../README.md) (advertised capabilities), organiser handoff
`IdeaProjects/organiser/work/ovrcast.md` (last App Store snapshot).

## Evidence classes (this close)

| Class | CME-004 claim | Notes |
| --- | --- | --- |
| Static | Yes | Repo version strings, README matrix, review docs, organiser handoff |
| Build | Yes | `xcodebuild` Debug `appletvos`, unsigned, 2026-09-15 |
| Simulator | No | No tvOS Simulator runtime available on the build host; WebRTC xcframework lacks x86_64 for generic simulator link |
| Device | No | Physical Apple TV not exercised in this ticket |
| Deployed | Partial | App Store Connect **1.6 (3)** described from handoff; not re-queried live here |
| Live listing | No | Version 1.6 remains rejected; no public App Store acceptance |

## Source and release revisions

| Item | Value | Evidence |
| --- | --- | --- |
| Repository | `/Users/joseph.malone/ios_code/opencast-tvos` | Path |
| Git revision (baseline) | `master` @ 2026-09-15 | `git log -1 --format=%h -- docs/RECEIVER_ACCEPTANCE_BASELINE.md` |
| Marketing version | 1.6 | `MARKETING_VERSION` in `OvrCast.xcodeproj` |
| Build number | 3 | `CURRENT_PROJECT_VERSION` in `OvrCast.xcodeproj` |
| Bundle ID | `vision.salient.opencast` | Xcode project / App Store listing |
| Deployment target | tvOS 17.0 | Project settings |
| FCast protocol | v3, TCP port 46899 | README, `FCastServer` |
| WebRTC package | `webrtc-sdk/Specs` @ 137.7151.0 | `Package.resolved` |

Build command used for CME-004 (unsigned device SDK):

```bash
xcodebuild -workspace OvrCast.xcworkspace -scheme OvrCast \
  -sdk appletvos -destination 'generic/platform=tvOS' CODE_SIGNING_ALLOWED=NO build
```

Result: **BUILD SUCCEEDED** (2026-09-15).

## App Store build and review matrix

Snapshot below is from organiser `work/ovrcast.md`, **verified 2026-08-12**. Treat dates and
review state as stale until CME-006 refreshes App Store Connect. This ticket intentionally avoids
browser or API probes.

| Field | State (handoff) | Gate |
| --- | --- | --- |
| App Store Connect app | OvrCast (`vision.salient.opencast`) | Listing exists |
| Store version | 1.6 | Matches marketing version in repo |
| Version review state | **REJECTED** (July 2026 submission) | Publication blocked |
| Attached build | **1.6 (3)** | Matches repo build number |
| Build processing | **VALID**, App Store eligible | Reuse candidate for resubmit |
| Build expiry | Through **2026-10-03** (handoff) | Confirm before upload |
| Active submission | None at handoff time | Resubmit after demo evidence |
| Guideline | **2.1 Information Needed** | Demo video on physical Apple TV |
| Review notes | Play Sample explained; **no demo video URL** | Owner action |
| Listing assets | Two 1920×1080 screenshots, metadata, privacy copy, Entertainment, 4+, free | Complete per handoff |
| Redo publication task | `app-store-publication-1-6-3` (ovrcast ecosystem) | Tracked as **CME-006**, not this ticket |

**Do not assume** build 3 remains attached or unexpired without a fresh ASC check before upload.

## Supported receiver feature matrix (finite)

Advertised behavior is what README and architecture docs claim. **Device proof** for each row is
deferred to **CME-005** (quality) and **CME-006** (publication). Status here is **code present /
advertised**, not field-verified on hardware in CME-004.

| Capability | Backend / mechanism | Advertised | CME-004 evidence |
| --- | --- | --- | --- |
| FCast v3 handshake (Version + Initial) | TCP + JSON | Yes | Static (README, sources) |
| Bonjour discovery (`_fcast._tcp`) | Network.framework | Yes | Static |
| Idle UI (name, IP, QR, Play Sample) | SwiftUI | Yes | Static; demo script in APP_REVIEW_DEMO_VIDEO |
| Play Sample (no sender) | Public-domain HLS/MP4 mirrors | Yes | Static; App Review path |
| HLS (`.m3u8`) | AVPlayer | Yes | Static |
| MP4 / MOV / M4V / audio | AVPlayer | Yes | Static |
| MKV / WebM / AVI / TS | TVVLCKit (dynamic) | Yes | Static |
| HEVC / VP8 / VP9 (in supported containers) | TVVLCKit | Yes | Static |
| Images (PNG / JPEG / GIF) | Image display | Yes | Static |
| WHEP screen mirroring (`application/x-whep`) | WebRTC | Yes | Static |
| Playlist opcodes 15 / 16 | FCast dispatch | Yes | Static |
| Transport: pause, resume, seek, volume, speed | FCast + players | Yes | Static; required in demo video |
| MPEG-DASH (`.mpd`) | — | **No** | Static (README) |
| Subtitle track selection | — | Planned | Roadmap only |
| Background audio when app backgrounded | — | Planned | Roadmap only |
| Event subscribe / unsubscribe opcodes | — | Planned | Roadmap only |
| Analytics / accounts / data collection | — | **No** | Privacy manifest + product copy |

Senders referenced in acceptance material: FCast desktop (fcast.org), Grayjay on Android, and any
FCast v3-compatible sender on the same LAN.

## Runtime permissions and review posture

| Permission | Behavior |
| --- | --- |
| Local Network | **Only** runtime permission; required for mDNS and TCP receive |
| Camera / Microphone | Purpose strings present for WebRTC linkage only; **no** capture, **no** prompt |

Privacy: no analytics, tracking, or collected user data declared for App Store privacy questionnaire
(per repository delivery rules).

## Demo video gate (Guideline 2.1)

Publication is blocked until Apple receives a **physical Apple TV** demonstration. Simulator footage
is explicitly unsuitable.

| Requirement | Detail |
| --- | --- |
| Hardware | Apple TV 4th gen or later, tvOS 17+ |
| Build | OvrCast **1.6 (3)** on device |
| Sender | FCast desktop or Grayjay on same Wi-Fi |
| Capture | Phone camera at TV and/or HDMI capture card (not QuickTime direct from modern Apple TV) |
| Duration | 2–4 minutes, narrated or captioned |
| Shot list | Local Network Allow → idle screen → mDNS discover/pair → cast → controls → optional second format → optional Play Sample |
| Deliverables | Public **VIDEO_URL** in App Review notes + Resolution Center reply (templates in APP_REVIEW_DEMO_VIDEO.md) |
| Reuse | Apple allows referencing the same master recording in later notes if the app is unchanged |

CME-004 **does not** include recording, hosting, or linking the video. That is owner-gated work on
the path to **CME-006**.

## Smallest remaining release work (receiver track)

Ordered for the ecosystem roadmap; scope boundaries match CME-005 and CME-006.

1. **Owner:** Record and host the Guideline 2.1 demo video per APP_REVIEW_DEMO_VIDEO.md on physical
   Apple TV with build 1.6 (3).
2. **Owner:** Paste video URL into App Review Information notes and reply in Resolution Center; confirm
   build 3 is still valid and unexpired in App Store Connect.
3. **CME-005:** Re-verify discovery, handshake, Play Sample, controls, seeking, reconnection, playlist
   and backend switches on device against Android and Desktop senders; file fixes for reproducible gaps.
4. **CME-006:** Resubmit, respond to review, and record **live** listing acceptance.

Non-blockers for 1.6 publication (product roadmap): subtitles, background audio, event subscriptions,
TVVLCKit SPM migration.

## Rollback and authority

Disable new receiver integrations and revoke scoped access; retain the last accepted store release and
authoritative backend state. For this baseline, the authoritative **code** state is git `master` at
the revision above; the authoritative **store** state remains rejected 1.6 until CME-006 closes.

## Cinemaphile cross-link

Ticket **CME-004** acceptance rollup:
`IdeaProjects/cinemaphile/docs/roadmap/CME-004.md`.
