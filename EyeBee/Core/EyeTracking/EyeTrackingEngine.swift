import ARKit
import UIKit
import simd

@Observable
class EyeTrackingEngine: NSObject, ARSessionDelegate {

    // MARK: - Published gaze data

    private(set) var rawLookAtX: Float = 0.0          // face-local; − left, + right
    private(set) var leftEyeBlink: Float = 0.0         // 0 open … 1 closed
    private(set) var rightEyeBlink: Float = 0.0
    private(set) var isTracking = false
    private(set) var lastUpdateTimestamp: TimeInterval = 0

    // MARK: - 2D gaze projection

    private(set) var gazeScreenPoint: CGPoint = .zero
    private(set) var isGazeScreenPointValid = false
    private(set) var isGazeInputBlockedByBlink = false
    private(set) var rawLookAtPoint: simd_float3 = .zero

    /// Raw projection before calibration/clamping; debug overlay only.
    @ObservationIgnored private(set) var rawProjectedPoint: CGPoint = .zero

    // MARK: - Mount alignment metrics

    private(set) var faceDistanceMeters: Float = 0     // meters; 0 = no face
    private(set) var faceOffset: CGPoint = .zero       // from camera forward, ~[-1,1]/axis

    private var currentFaceTransform: simd_float4x4 = .init(1)
    private let gazeProjector = GazeScreenProjector()
    private var blinkGate = BlinkGateState(config: BlinkGateConfig(from: EyeTrackingConfig()))

    // MARK: - Injected dependencies

    var calibrationManager: GazeCalibrationManager?
    var blinkClassifier: BlinkClassifier?

    // MARK: - Session

    private var session: ARSession?
    private var isSessionStarted = false

    // MARK: - Lifecycle

    func startTracking() {
        guard !isSessionStarted else { return }
        guard ARFaceTrackingConfiguration.isSupported else {
            #if DEBUG
            print("[EyeTrackingEngine] ARFaceTracking not supported on this device")
            #endif
            return
        }

        let config = ARFaceTrackingConfiguration()
        config.isWorldTrackingEnabled = false

        let newSession = ARSession()
        newSession.delegate = self
        newSession.run(config)

        session = newSession
        isSessionStarted = true
        isTracking = true
        updateProjectorScreenSize()

        UIApplication.shared.isIdleTimerDisabled = true
        #if DEBUG
        print("[EyeTrackingEngine] Tracking started, screenSize: \(gazeProjector.screenSize)")
        #endif
    }

    @MainActor
    private func updateProjectorScreenSize() {
        guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
              let window = scene.windows.first(where: { $0.isKeyWindow }) ?? scene.windows.first
        else {
            // Fallback to UIScreen, swapped to landscape if reported portrait.
            let native = UIScreen.main.bounds.size
            gazeProjector.screenSize = native.width < native.height
                ? CGSize(width: native.height, height: native.width)
                : native
            return
        }
        gazeProjector.screenSize = window.bounds.size
    }

    func stopTracking() {
        session?.pause()
        session = nil
        isSessionStarted = false
        isTracking = false
        UIApplication.shared.isIdleTimerDisabled = false
        #if DEBUG
        print("[EyeTrackingEngine] Tracking stopped")
        #endif
    }

    func pauseTracking() {
        session?.pause()
        isTracking = false
        rawLookAtX = 0
        gazeScreenPoint = .zero
        isGazeScreenPointValid = false
        isGazeInputBlockedByBlink = false
        #if DEBUG
        print("[EyeTrackingEngine] Tracking paused")
        #endif
    }

    func resumeTracking() {
        guard isSessionStarted, let session else { return }
        let config = ARFaceTrackingConfiguration()
        config.isWorldTrackingEnabled = false
        session.run(config)
        isTracking = true
        #if DEBUG
        print("[EyeTrackingEngine] Tracking resumed")
        #endif
    }

    // MARK: - ARSessionDelegate

    nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        guard let face = anchors.first as? ARFaceAnchor else { return }

        let lookX = face.lookAtPoint.x
        let leftBlink = face.blendShapes[.eyeBlinkLeft]?.floatValue ?? 0
        let rightBlink = face.blendShapes[.eyeBlinkRight]?.floatValue ?? 0
        let timestamp = CACurrentMediaTime()

        let facePos = face.transform.columns.3
        let faceDist = simd_length(simd_float3(facePos.x, facePos.y, facePos.z))
        let faceDepth = abs(facePos.z)
        let faceOff: CGPoint = faceDepth > 0.001
            ? CGPoint(x: CGFloat(facePos.x / faceDepth), y: CGFloat(facePos.y / faceDepth))
            : .zero

        MainActor.assumeIsolated {
            self.rawLookAtX = lookX
            self.leftEyeBlink = leftBlink
            self.rightEyeBlink = rightBlink
            self.lastUpdateTimestamp = timestamp
            self.faceDistanceMeters = faceDist
            self.faceOffset = faceOff

            self.blinkClassifier?.update(leftBlink: leftBlink, rightBlink: rightBlink, timestamp: timestamp)

            // Hold projection through blinks — lookAtPoint is unstable as the lids move.
            let projectionSuppressed = self.blinkGate.update(
                leftBlink: leftBlink,
                rightBlink: rightBlink,
                timestamp: timestamp
            )
            guard !projectionSuppressed else {
                self.isGazeInputBlockedByBlink = true
                return
            }

            self.isGazeInputBlockedByBlink = false
            self.rawLookAtPoint = face.lookAtPoint
            guard let camera = session.currentFrame?.camera else {
                self.isGazeScreenPointValid = false
                return
            }
            self.currentFaceTransform = face.transform

            // lookAtPoint projection (ray-plane reverted: projectPoint fails at depth ≈ 0).
            let projection = self.gazeProjector.project(
                lookAtPoint: face.lookAtPoint,
                faceTransform: face.transform,
                camera: camera,
                orientation: self.currentInterfaceOrientation(),
                viewportSize: self.gazeProjector.screenSize
            )
            self.rawProjectedPoint = projection.rawPoint
            let calibratedPoint = self.calibrationManager?.calibrate(projection.rawPoint) ?? projection.rawPoint
            self.isGazeScreenPointValid = projection.isNearScreen && self.isNearScreen(calibratedPoint)
            self.gazeScreenPoint = self.clampedToScreen(calibratedPoint)
        }
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        #if DEBUG
        print("[EyeTrackingEngine] Session failed: \(error.localizedDescription)")
        #endif
        MainActor.assumeIsolated { self.isTracking = false }
    }

    nonisolated func sessionWasInterrupted(_ session: ARSession) {
        #if DEBUG
        print("[EyeTrackingEngine] Session interrupted")
        #endif
        MainActor.assumeIsolated { self.isTracking = false }
    }

    nonisolated func sessionInterruptionEnded(_ session: ARSession) {
        #if DEBUG
        print("[EyeTrackingEngine] Session interruption ended")
        #endif
        MainActor.assumeIsolated { self.isTracking = true }
    }

    // MARK: - Geometry

    private func isNearScreen(_ point: CGPoint) -> Bool {
        point.x >= -gazeProjector.edgeSnapMargin &&
        point.x <= gazeProjector.screenSize.width + gazeProjector.edgeSnapMargin &&
        point.y >= -gazeProjector.topEdgeSnapMargin &&
        point.y <= gazeProjector.screenSize.height + gazeProjector.edgeSnapMargin
    }

    private func clampedToScreen(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: max(0, min(gazeProjector.screenSize.width, point.x)),
            y: max(0, min(gazeProjector.screenSize.height, point.y))
        )
    }

    private func currentInterfaceOrientation() -> UIInterfaceOrientation {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?
            .interfaceOrientation ?? .landscapeRight
    }
}
