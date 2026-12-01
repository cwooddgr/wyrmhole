import SwiftUI

/// Effect type for portal transition animations
enum PortalEffectType {
    case fire      // Original particle effect
    case wormhole  // Wormhole distortion effect
}

/// Wrapper view that orchestrates the portal iris transition effect
struct PortalTransitionView: View {
    @EnvironmentObject var connectionManager: ConnectionManager
    @State private var transitionState: PortalTransitionState = .closed
    @State private var showEffect = true
    @State private var capturedFrame: UIImage?

    /// The effect type to use for the portal transition
    private let effectType: PortalEffectType = .wormhole

    var body: some View {
        ZStack {
            // The actual portal view (video)
            PortalView()
                .opacity(transitionState == .closed ? 0 : 1)
                .background(SnapshotHelper(capturedFrame: $capturedFrame))

            // Portal effect overlay
            if showEffect {
                effectView
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            // Start opening animation when view appears
            startOpeningAnimation()
        }
        .onChange(of: connectionManager.portalTransitionState) { newState in
            if newState == .closing && (transitionState == .open || transitionState == .opening) {
                captureFrameAndStartClosing()
            }
        }
    }

    @ViewBuilder
    private var effectView: some View {
        switch effectType {
        case .fire:
            PortalEffectView(
                isOpening: transitionState == .opening,
                isAnimating: transitionState == .opening || transitionState == .closing,
                onAnimationComplete: handleAnimationComplete
            )
        case .wormhole:
            WormholeEffectView(
                isOpening: transitionState == .opening,
                isAnimating: transitionState == .opening || transitionState == .closing,
                capturedImage: capturedFrame,
                onAnimationComplete: handleAnimationComplete
            )
        }
    }

    private func startOpeningAnimation() {
        transitionState = .opening
        showEffect = true
    }

    private func captureFrameAndStartClosing() {
        // Capture the current screen content before starting the close animation
        DispatchQueue.main.async {
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
                let image = renderer.image { context in
                    window.layer.render(in: context.cgContext)
                }
                self.capturedFrame = image
            }

            // Start closing animation after capturing
            self.transitionState = .closing
            self.showEffect = true
        }
    }

    private func handleAnimationComplete() {
        switch transitionState {
        case .opening:
            transitionState = .open
            // Remove the effect layer for clean video view
            showEffect = false

        case .closing:
            transitionState = .closed
            // Clear captured frame
            capturedFrame = nil
            // Notify connection manager that closing animation is complete
            connectionManager.completeDisconnect()

        default:
            break
        }
    }
}

/// Helper view to enable screenshot capture of the video content
struct SnapshotHelper: UIViewRepresentable {
    @Binding var capturedFrame: UIImage?

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // This view exists just to ensure we're in the view hierarchy
    }
}

#Preview {
    PortalTransitionView()
        .environmentObject(ConnectionManager())
}
