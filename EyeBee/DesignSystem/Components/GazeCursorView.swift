import SwiftUI

/// Non-interactive orange ring at the filtered gaze point (what the hit tester uses).
/// A white halo + shadow keep it visible over the amber output flash, which shares
/// `DSColor.accent` and would otherwise camouflage the ring.
struct GazeCursorView: View {
    let point: CGPoint            // FixationFilter.filteredPoint, screen coords
    let isGazeValid: Bool
    let isBlinking: Bool

    var body: some View {
        GeometryReader { geo in
            let onScreen = point.x >= 0 && point.x <= geo.size.width
                && point.y >= 0 && point.y <= geo.size.height
            let clamped = CGPoint(
                x: min(max(point.x, 0), geo.size.width),
                y: min(max(point.y, 0), geo.size.height)
            )
            let active = isGazeValid && !isBlinking
            ZStack {
                Circle().fill(DSColor.accent.opacity(0.25))
                Circle().strokeBorder(.white, lineWidth: 5)          // contrast halo
                Circle().strokeBorder(DSColor.accent, lineWidth: 2.5)
            }
            .frame(width: 30, height: 30)
            .shadow(color: .black.opacity(0.35), radius: 2.5, x: 0, y: 1)
            .position(clamped)
            .opacity(active ? (onScreen ? 1 : 0.5) : 0.3)
            .animation(.easeOut(duration: 0.12), value: active)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// `FixationFilter` isn't `@Observable`, so reading `filteredPoint` alone never
/// re-renders. Reading the `@Observable` engine's per-frame `gazeScreenPoint` drives
/// the update, at which point the fresh `filteredPoint` is re-read.
struct GazeCursorLiveView: View {
    let engine: EyeTrackingEngine
    let fixationFilter: FixationFilter

    var body: some View {
        let _ = engine.gazeScreenPoint   // re-render trigger

        return GazeCursorView(
            point: fixationFilter.filteredPoint,
            isGazeValid: engine.isGazeScreenPointValid,
            isBlinking: engine.isGazeInputBlockedByBlink
        )
    }
}

#Preview("GazeCursorView") {
    ZStack {
        DSColor.background.ignoresSafeArea()
        // amber flash swatch to verify contrast
        DSColor.accent.frame(height: 90).frame(maxHeight: .infinity, alignment: .bottom)
        GazeCursorView(point: CGPoint(x: 400, y: 300), isGazeValid: true, isBlinking: false)
        GazeCursorView(point: CGPoint(x: 400, y: 760), isGazeValid: true, isBlinking: false)
    }
}
