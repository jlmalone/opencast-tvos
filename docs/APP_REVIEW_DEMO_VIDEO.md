# App Review demo video (Guideline 2.1, Information Needed)

## Why this exists

OvrCast is an FCast *receiver*. It shows an idle screen and waits for an FCast
*sender* on the same Wi-Fi to discover it and cast media. App Review cannot
exercise that path without standing up a sender on their network, so for every
submission they request a demo video of the app on a physical Apple TV, pairing
and interacting with FCast.

Rejection reference: Submission ID `b5635831-79f5-4f4e-8ca7-fb791398fd6f`,
reviewed 2026-07-09, Guideline 2.1 (Information Needed), version 1.6 (3).

Apple's own note: once a valid video exists and the app is unchanged, later
submissions can reference the same recording by stating in the Notes field that
it remains valid for all storefronts. So this is mostly a one-time cost as long
as we keep a good master recording.

## What you need

1. A physical Apple TV (4th gen or later, tvOS 17+) with the exact OvrCast candidate
   installed. Simulator footage is explicitly rejected.
2. An FCast sender on the same Wi-Fi. Easiest is the free FCast desktop app from
   fcast.org (macOS / Windows / Linux). Grayjay on Android also works.
3. Capture the physical Apple TV using a method supported by the installed tvOS version.
   Options include the following.
   - Point a phone camera at the TV. Simplest, and it proves the app is on real
     hardware, which is exactly what Apple asked for.
   - A compatible HDMI capture device connected to a Mac.

## Shot list (aim for 2 to 4 minutes)

Record in this order. Narrate each step (voiceover or on-screen captions) so the
reviewer can follow.

1. First launch and permission prompt. If the
   permission was granted, show its setting and explain that on camera. On
   launch, tvOS shows the Local Network permission dialog:
   "OvrCast uses the local network to receive video and audio streams from
   FCast-compatible sender devices." Select Allow on camera. This is the only
   runtime permission the app requests.
2. Idle screen. Hold on it long enough to read the device name, local IP
   address, QR code, and the "Play Sample" button.
3. Discovery and pairing. Switch to the FCast sender. Show OvrCast (the Apple
   TV's name) appearing automatically in the sender's device list over mDNS, and
   connect to it. This is the pairing Apple asked to see.
4. Cast and play. In the sender, choose a video (an HLS `.m3u8` or MP4 works
   best) and cast it. Show playback starting on the Apple TV.
5. Transport controls. Using the Siri Remote and/or the sender, demonstrate
   pause, resume, seek, volume, and playback speed. Show the picture responding.
6. Format breadth (optional but recommended). Cast one more item of a different
   kind, for example an image (PNG or JPEG shows fullscreen) or an MKV/WebM
   (plays through the bundled VLC backend).
7. Built-in demo (optional). Back on the idle screen, select "Play Sample" to
   show playback with no sender attached.
8. End on the idle screen.

Note on camera and microphone: the app declares camera and microphone purpose
strings only because the embedded WebRTC framework references those APIs. The
app never captures camera or mic, so no camera or microphone permission prompt
will appear. There is nothing to record there.

## Private submission to App Review

Use App Review Information for physical-device footage. App Store Connect accepted one
attachment for this version. Combine multiple takes into one H.264/AAC file with consistent
orientation and frame rate, strip location metadata and check audio and video durations.
Preserve the originals privately. Confirm the uploaded checksum and COMPLETE status before
submitting. Keep the recordings out of public screenshots and previews.

In Notes, name the attachment, list the start time of each take and identify the physical
Apple TV. Only describe actions confirmed by the person recording or by inspection.

Explain that the reviewer can open OvrCast, allow Local Network if prompted and choose
Play Sample without signing in or connecting a sender. The 40-second offline clip has a
moving color pattern and a soft tone every two seconds. To try casting, leave OvrCast
open, select the TV in an FCast-compatible sender on the same network and start a video.

For the public listing use current receiver and playback screenshots. Use a fictional
receiver name and a documentation address for the QR code. Verify the selected build and
review status independently of the upload receipt.
