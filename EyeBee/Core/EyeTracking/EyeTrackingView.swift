import SwiftUI
import UIKit

/// A hidden 1×1 UIView shell for ARKit lifecycle.
/// ARSession is owned by EyeTrackingEngine directly — no ARSCNView, no SceneKit overhead.
/// This view exists solely to anchor the engine's lifecycle to the SwiftUI view hierarchy.
struct EyeTrackingView: UIViewRepresentable {
    let engine: EyeTrackingEngine

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.isHidden = true
        engine.startTracking()
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // No-op — immune to SwiftUI re-rendering
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        // Engine stop is handled externally by the owner
    }
}
