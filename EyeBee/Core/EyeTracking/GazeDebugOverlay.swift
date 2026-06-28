import SwiftUI

#if DEBUG
/// Debug overlay showing real-time gaze data (numeric readout panel).
struct GazeDebugOverlay: View {
    let rawX: Float
    let isTracking: Bool
    let leftBlink: Float
    let rightBlink: Float
    /// Raw screen projection before calibration/clamping (red dot `R`).
    let rawProjectedPoint: CGPoint
    /// Calibrated + clamped gaze point (yellow dot `C`).
    let gazeScreenPoint: CGPoint
    /// One Euro filtered point — the point hit testing consumes (green dot `F`).
    let filteredPoint: CGPoint
    let isFixating: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isTracking ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(isTracking ? "Tracking" : "Not Tracking")
                    .font(.caption2.monospaced())
            }

            Text("Raw X: \(rawX, specifier: "%.4f")")
                .font(.caption2.monospaced())
            Text("Blink L: \(leftBlink, specifier: "%.2f")  R: \(rightBlink, specifier: "%.2f")")
                .font(.caption2.monospaced())
            Text("R proj: (\(Int(rawProjectedPoint.x)), \(Int(rawProjectedPoint.y)))")
                .font(.caption2.monospaced())
                .foregroundStyle(.red)
            Text("C cal:  (\(Int(gazeScreenPoint.x)), \(Int(gazeScreenPoint.y)))")
                .font(.caption2.monospaced())
                .foregroundStyle(.yellow)
            Text("F filt: (\(Int(filteredPoint.x)), \(Int(filteredPoint.y)))")
                .font(.caption2.monospaced())
                .foregroundStyle(.green)
            Text("Fixating: \(isFixating ? "YES" : "NO")")
                .font(.caption2.monospaced())
        }
        .padding(10)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(8)
    }
}

/// Full-screen debug layer: raw/calibrated/filtered gaze dots + 2×2 card-center refs for
/// validating coordinate alignment. Off-screen raw/calibrated points ghost at the nearest
/// edge; exact values live in the `GazeDebugOverlay` readout. Non-interactive.
struct GazeDebugPointsOverlay: View {
    let rawProjectedPoint: CGPoint
    let gazeScreenPoint: CGPoint
    let filteredPoint: CGPoint
    let isGazeValid: Bool
    let isBlinking: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 2x2 card-center references (mirrors CardFlowView composition).
                ForEach(Array(cardCenters(in: geo.size).enumerated()), id: \.offset) { _, center in
                    crossMarker.position(center)
                }

                pointMarker(rawProjectedPoint, color: .red, label: "R", in: geo.size)
                pointMarker(gazeScreenPoint, color: .yellow, label: "C", in: geo.size)
                pointMarker(filteredPoint, color: .green, label: "F", in: geo.size)
                    .opacity(isGazeValid && !isBlinking ? 1 : 0.3)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var crossMarker: some View {
        Image(systemName: "plus")
            .font(.system(size: 18, weight: .thin))
            .foregroundStyle(.white.opacity(0.35))
    }

    private func pointMarker(_ point: CGPoint, color: Color, label: String, in size: CGSize) -> some View {
        let onScreen = point.x >= 0 && point.x <= size.width && point.y >= 0 && point.y <= size.height
        let clamped = CGPoint(
            x: min(max(point.x, 0), size.width),
            y: min(max(point.y, 0), size.height)
        )
        return ZStack {
            Circle()
                .stroke(color, lineWidth: 2)
                .background(Circle().fill(color.opacity(0.25)))
                .frame(width: 22, height: 22)
            Text(label)
                .font(.system(size: 10, weight: .bold).monospaced())
                .foregroundStyle(color)
                .offset(x: 16, y: -14)
        }
        .position(clamped)
        .opacity(onScreen ? 1 : 0.4)
    }

    /// Card centers computed the same way the live v2 route lays them out:
    /// CardFlowView stacks the grid above an 88pt sentence bar, and the grid
    /// reserves a top peek. Keep in sync with `CardFlowView` / `GazeLayout`.
    private func cardCenters(in size: CGSize) -> [CGPoint] {
        let config = GazeLayout.Configuration.default
        let gridArea = CGSize(width: size.width, height: max(0, size.height - config.sentenceBarHeight))
        var gridConfig = config
        gridConfig.sentenceBarHeight = 0
        let metrics = GazeLayout.metrics(in: gridArea, configuration: gridConfig, showsTopPeek: true)
        return (0..<(GazeLayout.columnCount * GazeLayout.rowCount)).compactMap { index in
            GazeLayout.cardFrame(at: index, metrics: metrics).map { CGPoint(x: $0.midX, y: $0.midY) }
        }
    }
}

#Preview("GazeDebugOverlay") {
    ZStack(alignment: .topLeading) {
        DSColor.background.ignoresSafeArea()
        GazeDebugPointsOverlay(
            rawProjectedPoint: CGPoint(x: 560, y: 470),
            gazeScreenPoint: CGPoint(x: 597, y: 417),
            filteredPoint: CGPoint(x: 590, y: 410),
            isGazeValid: true,
            isBlinking: false
        )
        GazeDebugOverlay(
            rawX: -0.023,
            isTracking: true,
            leftBlink: 0.1,
            rightBlink: 0.12,
            rawProjectedPoint: CGPoint(x: 560, y: 470),
            gazeScreenPoint: CGPoint(x: 597, y: 417),
            filteredPoint: CGPoint(x: 590, y: 410),
            isFixating: true
        )
    }
}
#endif
