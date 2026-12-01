# CLAUDE.md

Wyrmhole: a persistent video and audio portal between two iPads on the same local network (WebRTC media, Bonjour discovery, length-prefixed JSON signaling over TCP). Tier 2. Real devices only.

## Commands

```bash
xcodegen generate   # after any project.yml change
xcodebuild -project Wyrmhole.xcodeproj -scheme Wyrmhole -destination 'generic/platform=iOS Simulator' build
```

There is no test target. Test connections between iPads on different iOS versions (16, 17, and 26); an iOS 16 initiator is the most sensitive case.

## iOS 16 gotchas

- Hop to the main thread with `DispatchQueue.main.async`, not `Task { @MainActor in }`, even though `ConnectionManager` is `@MainActor`.
- Discovery uses peer-to-peer Bonjour (`includePeerToPeer = true` on the browser), but signaling TCP connections must stay Wi-Fi only: AWDL between iOS 16 and newer versions causes "Connection refused".
- The deprecated `onChange(of:perform:)` syntax is required.
- Start device orientation notifications at app launch. `OrientationAwareCapturer` replaces `RTCCameraVideoCapturer` and reads `UIWindowScene.interfaceOrientation`, because `UIDevice.current.orientation` is unreliable at launch.

## Connection cancellation

- A cancel during `.connecting` calls `completeDisconnect()` directly. `PortalTransitionView` is mounted only in `.connected`, so an animation-based disconnect can't run then.
- A `disconnect` message received during `.connecting` completes the disconnect immediately.
- Handle the `.cancelled` connection state to clean up when the peer cancels.

## Portal effects

`PortalEffectType` in `PortalTransitionView.swift` selects `.wormhole` (the default) or `.fire`. Animation waits for `layoutSubviews` to provide valid bounds, and `ConnectionManager.portalTransitionState` coordinates the animation with the disconnect flow.
