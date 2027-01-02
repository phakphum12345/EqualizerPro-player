# EqualizerPro Master Product Specification

**Status:** Accepted product direction; implementation and validation are tracked by linked GitHub Issues.  
**Parent tracking issue:** #117  
**Repository:** phakphum12345/EqualizerPro-player  
**Target:** Web/PWA, iOS, Android and Desktop where platform capabilities permit.

## Product vision

**Play • Watch • Equalize • Discover • Continue**

EqualizerPro is a source-aware music and video studio. Users should be able to discover media, maintain one understandable listening queue, play local and authorized audio, use real DSP where audio is accessible, and retain their library and preferences across sessions and devices.

This specification distinguishes product intent from technical/platform capability. A feature is not complete merely because its UI exists.

## Product principles and non-negotiable constraints

1. One authoritative playback/queue state, with source-specific adapters and explicit capability reporting.
2. Exactly one audible output at a time; no duplicate playback, feedback loops or stale asynchronous transitions.
3. DSP is reported as LIVE only when actual audio frames are verified through the DSP processing chain. Otherwise show bypass, unavailable or unsupported.
4. Local/imported and otherwise authorized audio may use DSP and background playback where platform APIs and permissions allow.
5. YouTube uses the official embedded player and official API surfaces. Preserve required controls, branding, attribution and ads. Do not extract/download streams, bypass DRM, hide ads or provide hidden/background YouTube audio. Do not claim YouTube audio is processed by our DSP unless a permitted PCM path is genuinely available and verified.
6. Every capability is source- and platform-specific. Unsupported features must have an honest explanation and safe fallback.
7. Cloud sync is opt-in and does not upload user media bytes by default.
8. Diagnostics must reflect actual engine/platform observations; unknown values must be shown as unavailable, not guessed.
9. Protect user privacy: transparent history controls, consent-based reporting, export and deletion.
10. Device-specific acceptance requires real-device evidence; CI or simulator results are not substitutes.

## P0 — Playback foundation and reliability

### Unified player and queue
- Unified Now Playing model for local/imported audio and external YouTube references.
- Typed queue entries with stable IDs and source labels.
- Queue actions: Play Now, Play Next, Add to Queue, reorder, remove, clear and deduplicate.
- Auto Play Next on a genuine ended/completed event.
- Previous/Next and seeking where supported by the active source.
- Modes: Off, Repeat One, Repeat All and Shuffle.
- Persist queue, current item, playback position and mode; restore safely after supported app restarts.
- Bounded failure handling: report the failed item, skip according to policy and avoid infinite retry loops.
- Gapless and crossfade only where decoder, source and output pipeline support them.
- Sleep timer and playback speed only where supported.
- Source switches must not create overlapping players or lose queue ordering.

### YouTube playback and discovery foundation
- Official YouTube embedded player in Studio, responsive 16:9, visible required player UI and truthful player state.
- Foreground playback; pause/stop according to official player and platform lifecycle behavior.
- In-app search/feed using a secure server-side YouTube Data API proxy.
- Search, pagination, metadata hydration, playlist item listing/import, saved video-link playlists and quota/error states.
- API keys remain server-side; no scraping or stream extraction.
- Diagnose embed errors including missing Referer/origin, unsupported embed, user-gesture/autoplay restrictions, privacy/cookie restrictions and quota/configuration failures.
- YouTube background audio and YouTube DSP are not promised.

### Local/imported background audio
- Native iOS and Android audio session/service architecture for local/authorized audio.
- Background playback, lock-screen/notification/Control Center/remote controls, headset/Bluetooth controls, audio focus, interruptions, route changes and queue restoration as supported.
- Physical-device validation required on iPhone and Android hardware.

## P1 — Audio engine and DSP

- Parametric EQ with frequency, gain and Q; retain graphic EQ and presets.
- Preamp and safe gain staging.
- Per-track and per-device profiles with global fallback and reliable restore before playback.
- Spectrum analyzer driven by actual PCM/engine data.
- Stereo balance/width controls where supported.
- Smart volume normalization with documented loudness measurement and bounded gain.
- Compressor and limiter with safe defaults, bypass and clipping protection.
- Headphone calibration profiles sourced from measured/user-provided data; disclose profile provenance and limitations.
- Hi-Res/lossless local formats including FLAC, WAV and ALAC where decoders, OS and output route support them.
- Audio quality indicator for actual known format, sample rate, bit depth, resampling and output route.
- No bit-perfect or Hi-Res claim unless verified end-to-end.

## P1 — Library and offline experience

- Import and organize user-selected local audio by artist, album, track and available metadata.
- Smart library indexing and duplicate detection; duplicates are candidates for review, never silently deleted.
- Favorites, collections and smart playlists.
- Offline Music Center with local availability, missing files, import state and storage usage.
- Import/export playlists, EQ profiles and settings using documented formats.
- Stable IDs and migration support; preserve links from queue and playlists.
- YouTube links remain references, not downloaded/local media.

## P2 — Discovery, lyrics and listening insights

- Universal search across supported local library, collections and official YouTube metadata.
- Discovery/recommendations based only on authorized metadata and user-controlled signals.
- Mood/activity playlists such as Focus, Workout, Relax and Sleep.
- Lyrics from licensed/permitted sources or user-imported content; synchronized lyrics only when valid timing data is available.
- Listening history and statistics such as plays, listening time, frequently played items and weekly summaries.
- Pause, clear, export and delete history; do not fabricate metadata, popularity or recommendations.

## P2 — Device and interaction experience

- Responsive desktop mode, keyboard shortcuts, drag/drop where supported and large-screen queue/library management.
- Car Mode with simplified large controls; Android Auto/CarPlay only through approved APIs and applicable entitlement/review requirements.
- Audio Device Manager showing actual output route and only offering route actions the OS permits.
- Authenticated, explicitly paired remote playback control with revocable access.
- Accessibility: semantic labels, screen-reader support, focus order, scalable text, contrast and large-control mode.
- Customizable Studio themes, accent colors and layouts.
- Playback controls through supported headset/Bluetooth/lock-screen/notification surfaces.

## P2 — Cloud sync and backup

- Optional sync for playlists, saved links, EQ profiles, settings, favorites and supported library metadata.
- Versioned backup/restore, integrity checks, retry and conflict resolution.
- Explicit sign-in and per-category sync controls.
- Do not upload local audio bytes by default; separate explicit opt-in and storage policy required for any media upload.
- Secure token storage, data isolation, retention, export and account deletion.
- Verify restore on a clean second device/test account.

## P1 — Diagnostics, compatibility and recovery

- Audio Diagnostics & Compatibility Center with capability matrix by source and platform.
- Observed route graph: Source → Decoder/PCM → DSP → Output.
- Actual output route, codec/format, sample rate/bit depth, DSP/bypass, buffer/latency and engine errors where observable.
- Clear reason when a source cannot play, continue in background, or enter DSP.
- Playback recovery for queue and position after supported interruptions/restarts.
- CPU, memory, battery/energy and buffer health indicators where platform APIs permit.
- Consent-based, redacted crash/playback reporting with review, export and deletion controls.
- Device compatibility profiles based on measured/API-reported capability, not assumptions.

## P3 — Modular internal architecture

- Stable contracts for source adapters, playback sessions, queue items, audio engines, DSP/effects, platform adapters, capability reporting and diagnostics.
- Isolate official YouTube embedded playback from the local/authorized PCM DSP pipeline.
- Platform implementations may include Web Audio, Android native audio, iOS AVFoundation/AVAudioEngine and desktop engines.
- Module lifecycle: registration, initialization, disposal, error isolation and compatibility/version contracts.
- First phase uses internal modules only; arbitrary third-party executable plugin loading requires a separate security design.
- Explicit ownership of playback state and events to prevent stale callbacks, race conditions and duplicate audio.

## Platform capability matrix

| Capability | Web/PWA | Native iOS | Android | Desktop |
|---|---|---|---|---|
| Official YouTube embed in foreground | Yes, subject to browser/embed policy | Yes, subject to WebView/player policy | Yes, subject to player policy | Yes |
| YouTube background audio | Not promised | Not promised | Not promised | Not promised |
| Local audio EQ | Where Web Audio/file access permits | Native DSP for accessible local/authorized audio | Native DSP for accessible local/authorized audio | Engine-dependent |
| Local audio background | Browser/PWA lifecycle-limited | Native background audio configuration | Native foreground service/audio session | OS/app dependent |
| System audio capture | Browser permission/API-limited | No general cross-app capture promise | Consent and source-policy dependent | OS/API dependent |
| Lock-screen/media controls | Media Session/browser support | Native media session | MediaSession/notification | OS integration dependent |
| Car integration | No general promise | CarPlay subject to entitlement | Android Auto subject to approval | Not applicable |
| Hi-Res/lossless | File/decoder/output dependent | Decoder/output-route dependent | Decoder/output-route dependent | Decoder/output-route dependent |

This matrix is a planning baseline, not a claim that every feature is currently implemented.

## Acceptance and release gates

- Every feature has tests at the appropriate unit/widget/integration/platform level.
- One active audible output; no duplicate audio or self-capture feedback.
- Queue transitions, Auto Next, repeat/shuffle, persistence, restoration and error recovery are tested.
- YouTube policy-compliant official player behavior and server-side API proxy are verified.
- DSP LIVE requires actual PCM/frame evidence through the processing chain.
- iOS physical-device evidence: local EQ, background playback, lock-screen controls, Bluetooth, interruptions and route changes.
- Android physical-device evidence: user-authorized AudioPlaybackCapture feasibility by source, PCM format/latency/buffering, DSP output, consent revocation and error handling.
- Web evidence: embed behavior on iOS Safari/PWA and desktop browsers; tab-capture source muting/no-echo where supported.
- Native iOS/macOS CI and artifacts are verified independently from Flutter Web CI.
- Deployment/runtime smoke tests are recorded.
- Each issue closes only after implementation, passing required checks, merge, post-merge verification and required device/runtime evidence.
- Missing hardware, credentials, service configuration or eligible runner is a named blocker, never a pass.

## Delivery work map

Existing issues remain authoritative for their scopes:
- #99 Web tab-capture double-audio behavior.
- #50 secure YouTube metadata proxy; #98 Home feed; #35 YouTube search/saved playlist.
- #47 official YouTube foreground player; #49 source-aware Studio and truthful DSP.
- #48 local/imported background playback.
- #34 Android capture feasibility; #15 permitted PCM-to-DSP path.
- #16 mixed local/YouTube playlists.
- #41 UI completion; #21 DCP/macOS native CI; #17 release gate.

New roadmap issues:
- #118 unified queue and Auto Play Next.
- #119 advanced DSP and lossless formats.
- #120 smart library and offline center.
- #121 discovery, lyrics and listening insights.
- #122 desktop, car, accessibility and device control.
- #123 consent-based cloud sync/backup.
- #124 diagnostics and compatibility center.
- #125 modular audio/source/DSP architecture.

## Suggested execution sequence

1. Establish source, queue and DSP contracts (#125, #16, #49); fix independent Web capture issue (#99).
2. Secure YouTube API proxy (#50), then feed/search/playlist integration (#98, #35, #47).
3. Implement unified queue/Auto Next (#118) with #16/#47/#48/#49 integration.
4. Deliver local background audio (#48); investigate Android capture (#34) before any permitted PCM DSP implementation (#15).
5. Build DSP enhancements (#119), smart library (#120) and diagnostics (#124) in parallel where files do not overlap.
6. Add discovery (#121), device experiences (#122) and cloud sync (#123) after stable data/source contracts.
7. Complete UI, native CI and release gates (#41, #21, #17).

## Status tracking

Use the project states: Specification → Implementation → Validation → Ready → Merged-Verified. Track branch/PR, commit SHA, CI run, runtime/device evidence, blockers and post-merge verification on the relevant issue.
