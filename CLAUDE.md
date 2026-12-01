# Claude Code Guidelines for Wyrmhole

## Project Overview

Wyrmhole is an iOS app that creates a persistent video/audio portal between two iPads on the same local network. It uses WebRTC for media streaming and Bonjour for device discovery.

## Build Commands

```bash
# Generate Xcode project (required after modifying project.yml)
xcodegen generate

# Build from command line
xcodebuild -project Wyrmhole.xcodeproj -scheme Wyrmhole -destination 'generic/platform=iOS' build
```

## Architecture

- **WyrmholeApp.swift** - App entry point, initializes device orientation notifications
- **ConnectionManager.swift** - Orchestrates connection lifecycle, signaling protocol, reconnection logic
- **BonjourService.swift** - Bonjour advertising/discovery using Network.framework
- **WebRTCService.swift** - WebRTC peer connection, video/audio capture and streaming
- **OrientationAwareCapturer.swift** - Custom video capturer using interface orientation (fixes iOS 16)
- **Views/** - SwiftUI views (ContentView, DiscoveryView, PortalView)
- **Views/Effects/** - Portal transition effects (fire particles, wormhole distortion)

## Key Technical Details

### Network Connections
- Discovery uses peer-to-peer Bonjour (`includePeerToPeer = true` on browser)
- Signaling TCP connections use WiFi only (no `includePeerToPeer`) for iOS 16 compatibility
- AWDL (Apple Wireless Direct Link) is unreliable between iOS 16 and newer versions

### Threading
- ConnectionManager is `@MainActor` isolated
- NWConnection uses a dedicated `connectionQueue` for connection operations
- State updates are dispatched to main queue for UI updates
- Use `DispatchQueue.main.async` instead of `Task { @MainActor in }` for iOS 16 compatibility

### Signaling Protocol
Messages are length-prefixed JSON over TCP:
- `hello(String)` - Exchange display names
- `sdp(RTCSessionDescriptionWrapper)` - SDP offer/answer
- `iceCandidate(RTCIceCandidateWrapper)` - ICE candidates
- `disconnect` - Graceful disconnect notification

### WebRTC Configuration
- No STUN/TURN servers (local network only)
- Uses unified plan SDP semantics
- H.264, VP8, VP9, AV1 video codecs supported
- Opus audio codec

## Common Issues

### iOS 16 Compatibility
- Avoid `Task { @MainActor in }` - use `DispatchQueue.main.async` instead
- Don't use AWDL for signaling connections (causes "Connection refused" errors)
- The deprecated `onChange(of:perform:)` syntax is required for iOS 16

### Camera Orientation
- Device orientation notifications must be started at app launch
- Uses custom `OrientationAwareCapturer` instead of `RTCCameraVideoCapturer` to fix iOS 16 orientation issues
- `OrientationAwareCapturer` uses `UIWindowScene.interfaceOrientation` instead of `UIDevice.current.orientation` (which is unreliable at app launch on iOS 16)

### Connection Cancellation
- Cancel during `.connecting` state must call `completeDisconnect()` directly (not trigger portal animation)
- `PortalTransitionView` is only mounted in `.connected` state, so animation-based disconnect doesn't work during connection phase
- When receiving `disconnect` message during `.connecting`, complete disconnect immediately
- Handle `.cancelled` connection state to clean up when peer cancels

### Portal Transition Effects
Two effect types available, selectable via `PortalEffectType` enum in `PortalTransitionView.swift`:

**Fire Effect (`.fire`)** - Original particle-based effect:
- Uses CAEmitterLayer with CADisplayLink for frame-by-frame animation
- Particle birth rate scales dynamically with radius to maintain edge coverage

**Wormhole Effect (`.wormhole`)** - Layered visual distortion effect (default):
- Pre-shimmer pulse (0-100ms) at center before iris opens
- Glow rings: cyan outer (20pt, shadow blur) + white core (4pt)
- Chromatic aberration: blue ring at radius-3pt, red ring at radius+3pt
- All layers animate together with the iris

**Common to both effects:**
- Iris uses CAShapeLayer with `fillRule = .evenOdd` to create a circular hole in a black layer
- Animation deferred until layoutSubviews provides valid bounds to ensure correct centering
- ConnectionManager.portalTransitionState coordinates animation timing with disconnect flow
- Effect layers fade out at 85% progress

## Testing

Test connections between devices running different iOS versions (16, 17, 26) to ensure compatibility. The iOS 16 device as initiator is the most sensitive to connection issues.
