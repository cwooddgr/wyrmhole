import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// A UIViewRepresentable that creates a wormhole distortion effect with real gravitational lensing
/// applied to a captured video frame using Core Image filters
struct WormholeEffectView: UIViewRepresentable {
    let isOpening: Bool
    let isAnimating: Bool
    let capturedImage: UIImage?
    let onAnimationComplete: () -> Void

    static let animationDuration: TimeInterval = 1.5

    func makeUIView(context: Context) -> WormholeEffectUIView {
        let view = WormholeEffectUIView()
        view.onAnimationComplete = onAnimationComplete
        return view
    }

    func updateUIView(_ uiView: WormholeEffectUIView, context: Context) {
        if isAnimating {
            uiView.requestAnimation(isOpening: isOpening, capturedImage: capturedImage)
        }
    }
}

class WormholeEffectUIView: UIView {
    // Layers
    private var irisLayer: CAShapeLayer?
    private var distortedImageLayer: CALayer?
    private var edgeGlowLayer: CAShapeLayer?

    // Core Image
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private var sourceCIImage: CIImage?

    // Animation state
    private var displayLink: CADisplayLink?
    private var animationStartTime: CFTimeInterval = 0
    private var animationIsOpening: Bool = true
    private var hasStartedAnimation = false
    private var maxRadius: CGFloat = 0
    private var pendingAnimation: Bool = false
    private var pendingIsOpening: Bool = true
    private var pendingCapturedImage: UIImage?

    // Distortion configuration
    private let numberOfRipples = 3
    private let rippleSpacing: CGFloat = 40

    var onAnimationComplete: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // Update layer frames if they exist
        irisLayer?.frame = bounds
        distortedImageLayer?.frame = bounds
        edgeGlowLayer?.frame = bounds

        // If we have a pending animation and now have valid bounds, start it
        if pendingAnimation && bounds.width > 0 && bounds.height > 0 {
            pendingAnimation = false
            startAnimation(isOpening: pendingIsOpening, capturedImage: pendingCapturedImage)
        }
    }

    func requestAnimation(isOpening: Bool, capturedImage: UIImage?) {
        guard !hasStartedAnimation else { return }

        // If bounds aren't ready yet, defer the animation
        if bounds.width == 0 || bounds.height == 0 {
            pendingAnimation = true
            pendingIsOpening = isOpening
            pendingCapturedImage = capturedImage
            return
        }

        startAnimation(isOpening: isOpening, capturedImage: capturedImage)
    }

    private func startAnimation(isOpening: Bool, capturedImage: UIImage?) {
        guard !hasStartedAnimation else { return }
        hasStartedAnimation = true
        animationIsOpening = isOpening

        // Calculate max radius to cover corners
        maxRadius = sqrt(pow(bounds.width / 2, 2) + pow(bounds.height / 2, 2)) * 1.2

        // Store the captured image as CIImage for distortion
        if let image = capturedImage, let cgImage = image.cgImage {
            sourceCIImage = CIImage(cgImage: cgImage)
        }

        // For opening, we started with black background, now switch to layers
        backgroundColor = .clear

        // Create all layers
        setupDistortedImageLayer()
        setupIrisLayer()
        setupEdgeGlowLayer()

        // Set initial state
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let initialRadius: CGFloat = isOpening ? 0.1 : maxRadius
        updateIris(center: center, radius: initialRadius)

        // Start the display link for manual animation
        animationStartTime = CACurrentMediaTime()
        displayLink = CADisplayLink(target: self, selector: #selector(updateAnimation))
        displayLink?.add(to: .main, forMode: .common)
    }

    // MARK: - Layer Setup

    private func setupDistortedImageLayer() {
        let imageLayer = CALayer()
        imageLayer.frame = bounds
        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        layer.addSublayer(imageLayer)
        distortedImageLayer = imageLayer
    }

    private func setupIrisLayer() {
        let iris = CAShapeLayer()
        iris.frame = bounds
        iris.fillColor = UIColor.black.cgColor
        iris.fillRule = .evenOdd
        layer.addSublayer(iris)
        irisLayer = iris
    }

    private func setupEdgeGlowLayer() {
        let glow = CAShapeLayer()
        glow.frame = bounds
        glow.fillColor = UIColor.clear.cgColor
        glow.strokeColor = UIColor(red: 0.85, green: 0.95, blue: 1.0, alpha: 0.9).cgColor
        glow.lineWidth = 4
        glow.shadowColor = UIColor(red: 0.5, green: 0.85, blue: 1.0, alpha: 1.0).cgColor
        glow.shadowRadius = 15
        glow.shadowOpacity = 1.0
        glow.shadowOffset = .zero
        layer.addSublayer(glow)
        edgeGlowLayer = glow
    }

    // MARK: - Animation Update

    @objc private func updateAnimation() {
        let elapsed = CACurrentMediaTime() - animationStartTime
        let duration = WormholeEffectView.animationDuration
        var progress = min(elapsed / duration, 1.0)

        // Apply easeInOut timing function
        progress = easeInOut(progress)

        let center = CGPoint(x: bounds.midX, y: bounds.midY)

        // Calculate current iris radius based on progress
        let irisRadius: CGFloat
        if animationIsOpening {
            irisRadius = maxRadius * progress
        } else {
            irisRadius = maxRadius * (1.0 - progress)
        }

        // Update iris (the black mask with hole)
        updateIris(center: center, radius: irisRadius)

        // Update edge glow at iris boundary
        updateEdgeGlow(center: center, radius: irisRadius)

        // Update distorted image - apply lensing effect
        if sourceCIImage != nil {
            updateDistortedImage(center: center, irisRadius: irisRadius, progress: progress)
        }

        // Fade out effect layers near the end of animation
        if progress > 0.85 {
            let fadeProgress = (progress - 0.85) / 0.15
            let opacity = Float(1.0 - fadeProgress)
            edgeGlowLayer?.opacity = opacity
        }

        // Check if animation is complete
        if elapsed >= duration {
            displayLink?.invalidate()
            displayLink = nil

            // Small delay before completing
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.onAnimationComplete?()
            }
        }
    }

    // MARK: - Layer Updates

    private func updateIris(center: CGPoint, radius: CGFloat) {
        guard bounds.width > 0 && bounds.height > 0 else { return }

        let path = UIBezierPath(rect: bounds)
        let circlePath = UIBezierPath(arcCenter: center, radius: max(radius, 1), startAngle: 0, endAngle: .pi * 2, clockwise: true)
        path.append(circlePath)
        irisLayer?.path = path.cgPath
    }

    private func updateEdgeGlow(center: CGPoint, radius: CGFloat) {
        let circlePath = UIBezierPath(arcCenter: center, radius: max(radius, 1), startAngle: 0, endAngle: .pi * 2, clockwise: true)
        edgeGlowLayer?.path = circlePath.cgPath
    }

    private func updateDistortedImage(center: CGPoint, irisRadius: CGFloat, progress: Double) {
        guard let sourceImage = sourceCIImage else { return }

        // Scale factor to convert from view coordinates to image coordinates
        let imageSize = sourceImage.extent.size
        let scaleX = imageSize.width / bounds.width
        let scaleY = imageSize.height / bounds.height

        // Center in image coordinates (CIImage has origin at bottom-left)
        let imageCenter = CGPoint(x: center.x * scaleX, y: (bounds.height - center.y) * scaleY)

        // Apply multiple bump distortions to create ripple lensing effect
        var distortedImage = sourceImage

        // Calculate distortion ring positions
        // When closing: rings LEAD the iris (smaller radius, closer to center)
        // When opening: rings TRAIL the iris (smaller radius, behind the edge)
        for i in 0..<numberOfRipples {
            let ringOffset = CGFloat(i + 1) * rippleSpacing

            let distortionRadius: CGFloat
            if animationIsOpening {
                // Rings trail behind the iris when opening
                distortionRadius = max(10, irisRadius - ringOffset)
            } else {
                // Rings LEAD ahead of the iris when closing (inside the visible area)
                distortionRadius = max(10, irisRadius + ringOffset)
            }

            // Only apply distortion if the ring is in a visible area
            let isVisible: Bool
            if animationIsOpening {
                isVisible = distortionRadius > 20 && distortionRadius < irisRadius - 10
            } else {
                isVisible = distortionRadius > irisRadius + 10 && distortionRadius < maxRadius - 20
            }

            guard isVisible else { continue }

            // Scale radius to image coordinates
            let scaledRadius = distortionRadius * max(scaleX, scaleY)

            // Intensity decreases for rings further from the iris edge
            let distanceFromEdge = abs(irisRadius - distortionRadius)
            let maxDistance = rippleSpacing * CGFloat(numberOfRipples)
            let intensityFactor = max(0.3, 1.0 - distanceFromEdge / maxDistance)

            // Apply bump distortion - negative scale creates a "pulling" effect
            // Positive scale creates a "pushing" effect
            // Alternate for ripple appearance
            let bumpScale: CGFloat
            if animationIsOpening {
                // When opening, push outward (following the expanding iris)
                bumpScale = 0.4 * intensityFactor * (i % 2 == 0 ? 1 : -0.5)
            } else {
                // When closing, pull inward (sucking into the closing iris)
                bumpScale = -0.5 * intensityFactor * (i % 2 == 0 ? 1 : -0.5)
            }

            let bumpFilter = CIFilter.bumpDistortion()
            bumpFilter.inputImage = distortedImage
            bumpFilter.center = imageCenter
            bumpFilter.radius = Float(scaledRadius)
            bumpFilter.scale = Float(bumpScale)

            if let output = bumpFilter.outputImage {
                distortedImage = output
            }
        }

        // Add a main distortion at the iris edge itself for pronounced effect
        let edgeBumpFilter = CIFilter.bumpDistortion()
        edgeBumpFilter.inputImage = distortedImage
        edgeBumpFilter.center = imageCenter
        edgeBumpFilter.radius = Float(irisRadius * max(scaleX, scaleY) * 0.8)

        if animationIsOpening {
            edgeBumpFilter.scale = Float(0.3 * (1.0 - progress))  // Decrease as it opens
        } else {
            edgeBumpFilter.scale = Float(-0.4 * progress)  // Increase pull as it closes
        }

        if let output = edgeBumpFilter.outputImage {
            distortedImage = output
        }

        // Render the distorted image
        if let cgImage = ciContext.createCGImage(distortedImage, from: sourceImage.extent) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            distortedImageLayer?.contents = cgImage
            CATransaction.commit()
        }
    }

    private func easeInOut(_ t: Double) -> Double {
        return t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
    }

    deinit {
        displayLink?.invalidate()
    }
}

#Preview {
    ZStack {
        Color.blue
        WormholeEffectView(isOpening: true, isAnimating: true, capturedImage: nil, onAnimationComplete: {})
    }
}
