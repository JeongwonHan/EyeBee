import ARKit
import CoreGraphics
import simd
import UIKit

/// Converts ARKit lookAtPoint (face-local 3D) to a screen CGPoint via world coords
/// and `ARCamera.projectPoint`.
class GazeScreenProjector {
    struct ProjectionResult {
        let rawPoint: CGPoint
        let isNearScreen: Bool
    }

    var screenSize: CGSize = .zero
    var edgeSnapMargin: CGFloat = 80
    /// Wider above the top edge: top-zone gaze over-projects above the screen, so this
    /// keeps it valid (clamped to y=0) instead of flickering. Tune on device.
    var topEdgeSnapMargin: CGFloat = 200

    func project(
        lookAtPoint: simd_float3,
        faceTransform: simd_float4x4,
        camera: ARCamera,
        orientation: UIInterfaceOrientation,
        viewportSize: CGSize
    ) -> ProjectionResult {
        let local4 = simd_float4(lookAtPoint.x, lookAtPoint.y, lookAtPoint.z, 1.0)
        let world4 = faceTransform * local4
        let worldPoint = simd_float3(world4.x, world4.y, world4.z)
        let rawPoint = camera.projectPoint(
            worldPoint,
            orientation: orientation,
            viewportSize: viewportSize
        )

        return ProjectionResult(
            rawPoint: rawPoint,
            isNearScreen: isNearScreen(rawPoint)
        )
    }

    func isNearScreen(_ point: CGPoint) -> Bool {
        point.x >= -edgeSnapMargin &&
        point.x <= screenSize.width + edgeSnapMargin &&
        point.y >= -topEdgeSnapMargin &&
        point.y <= screenSize.height + edgeSnapMargin
    }
}
