import SwiftUI
import Combine

/// Debug-only gaze accuracy harness (paper measurement #1). For each live 2×2 card center
/// (where a patient actually selects) it collects blink-rejected, valid `gazeScreenPoint`
/// samples and reports error vs. the target in degrees of visual angle (using live
/// `faceDistanceMeters`) plus points. Isolated like `CalibrationView` — its own 30Hz timer,
/// reads the already-calibrated point, no card flow / `GazeTickCoordinator`. Device-only.
struct GazeAccuracyTestView: View {
    let engine: EyeTrackingEngine
    var onClose: () -> Void = {}

    // Live 2×2 card centers (row-major), so targets match where a patient selects.
    private func cardCenters(in size: CGSize) -> [CGPoint] {
        cardFrames(in: size).map { CGPoint(x: $0.midX, y: $0.midY) }
    }

    private func cardFrames(in size: CGSize) -> [CGRect] {
        let metrics = GazeLayout.metrics(in: size, showsTopPeek: false)
        return (0..<targetCount).compactMap { GazeLayout.cardFrame(at: $0, metrics: metrics) }
    }

    private var targetCount: Int { GazeLayout.columnCount * GazeLayout.rowCount }

    // iPad 11"/13" are 264 ppi → 132 pt/inch (@2x). 25.4mm / 132pt.
    private static let mmPerPoint: Double = 25.4 / 132.0
    private static let fallbackDistanceMeters: Double = 0.45

    private let settleDelay: TimeInterval = 0.5
    private let collectDuration: TimeInterval = 2.0
    private let tickTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    // Distance lock: collect only while the patient holds the calibration distance, so every
    // target/run is sampled identically. The lookAtPoint pipeline is distance-locked (a few
    // cm injects degrees of error), so this removes that confound.
    private static let lockToleranceCM: Double = 2.0
    private static let defaultLockCM: Double = 42.0     // fallback if no valid reading
    private var requiredSamples: Int { Int(collectDuration * 30.0) }   // ~2.0s in-band @30Hz
    private let maxCollectSeconds: TimeInterval = 10.0  // safety: never stall on a target

    struct TargetResult: Identifiable {
        let id = UUID()
        let index: Int
        let target: CGPoint          // screen points
        let meanGaze: CGPoint        // screen points
        let errorPoints: Double
        let errorDegrees: Double
        let sampleCount: Int
        let meanDistanceMeters: Double
    }

    @State private var phase: Phase = .idle
    @State private var currentIndex: Int = 0
    @State private var phaseStart: Date = .now
    @State private var samples: [CGPoint] = []
    @State private var distanceSamples: [Double] = []
    @State private var results: [TargetResult] = []
    @State private var lockTargetCM: Double = defaultLockCM   // calibration distance to hold
    @State private var liveDistanceCM: Double = 0

    private enum Phase { case idle, settling, collecting, done }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DSColor.background.ignoresSafeArea()

                if phase == .done {
                    resultsView
                } else {
                    cardOutlines(in: geo.size)
                    if phase == .settling || phase == .collecting,
                       currentIndex < cardCenters(in: geo.size).count {
                        targetDot(collecting: phase == .collecting, inBand: isInBand)
                            .position(cardCenters(in: geo.size)[currentIndex])
                    }
                    overlayCard(geo: geo)
                }
            }
            .onReceive(tickTimer) { _ in tick(screenSize: geo.size) }
            .onAppear { captureLockTarget(); startTest() }
        }
    }

    // MARK: - Measurement loop

    private func startTest() {
        results.removeAll()
        currentIndex = 0
        beginTarget()
    }

    private func beginTarget() {
        samples.removeAll()
        distanceSamples.removeAll()
        phaseStart = .now
        phase = .settling
    }

    private func tick(screenSize: CGSize) {
        guard phase == .settling || phase == .collecting else { return }
        guard engine.isTracking else { return }

        // Live distance for the on-screen indicator + band gate.
        if engine.faceDistanceMeters > 0.05 {
            liveDistanceCM = Double(engine.faceDistanceMeters) * 100.0
        }
        let elapsed = Date().timeIntervalSince(phaseStart)

        if phase == .settling {
            if elapsed >= settleDelay {
                phase = .collecting
                phaseStart = .now
            }
            return
        }

        // Collect only in-band. Reject blink-gate-frozen frames: the bottom row lowers the
        // eyelids past the gate's enter threshold, freezing gazeScreenPoint while still
        // passing a 0.15 filter — gate on isGazeInputBlockedByBlink so frozen points don't leak.
        if isInBand,
           !engine.isGazeInputBlockedByBlink,
           engine.isGazeScreenPointValid,
           engine.leftEyeBlink <= 0.15,
           engine.rightEyeBlink <= 0.15 {
            samples.append(engine.gazeScreenPoint)
            if engine.faceDistanceMeters > 0.05 {
                distanceSamples.append(Double(engine.faceDistanceMeters))
            }
        }

        // Finalize on enough in-band samples; the cap only guards a target that never
        // reaches the band (low N, flagged).
        if samples.count >= requiredSamples || elapsed >= maxCollectSeconds {
            finalizeTarget(screenSize: screenSize)
        }
    }

    /// Lock to the patient's current (calibration) distance when the test opens; a sane
    /// default keeps the lock constant across "다시 측정" runs.
    private func captureLockTarget() {
        let d = Double(engine.faceDistanceMeters) * 100.0
        if d >= 30, d <= 60 { lockTargetCM = d.rounded() }
    }

    private var isInBand: Bool {
        liveDistanceCM > 0 && abs(liveDistanceCM - lockTargetCM) <= Self.lockToleranceCM
    }

    private func finalizeTarget(screenSize: CGSize) {
        let centers = cardCenters(in: screenSize)
        guard currentIndex < centers.count else { phase = .done; exportResults(); return }
        let target = centers[currentIndex]
        let meanDistance = distanceSamples.isEmpty
            ? Self.fallbackDistanceMeters
            : distanceSamples.reduce(0, +) / Double(distanceSamples.count)

        if !samples.isEmpty {
            let meanGaze = CGPoint(
                x: samples.map(\.x).reduce(0, +) / CGFloat(samples.count),
                y: samples.map(\.y).reduce(0, +) / CGFloat(samples.count)
            )
            let errPt = hypot(Double(target.x - meanGaze.x), Double(target.y - meanGaze.y))
            let errMM = errPt * Self.mmPerPoint
            let errDeg = atan2(errMM, meanDistance * 1000.0) * 180.0 / .pi
            results.append(TargetResult(
                index: currentIndex, target: target, meanGaze: meanGaze,
                errorPoints: errPt, errorDegrees: errDeg,
                sampleCount: samples.count, meanDistanceMeters: meanDistance
            ))
        } else {
            results.append(TargetResult(
                index: currentIndex, target: target, meanGaze: .zero,
                errorPoints: .nan, errorDegrees: .nan,
                sampleCount: 0, meanDistanceMeters: meanDistance
            ))
        }

        if currentIndex + 1 < targetCount {
            currentIndex += 1
            beginTarget()
        } else {
            phase = .done
            exportResults()
        }
    }

    // MARK: - Aggregation

    private var validResults: [TargetResult] { results.filter { !$0.errorDegrees.isNaN } }

    private var meanErrorDegrees: Double {
        guard !validResults.isEmpty else { return .nan }
        return validResults.map(\.errorDegrees).reduce(0, +) / Double(validResults.count)
    }

    private var sdErrorDegrees: Double {
        let xs = validResults.map(\.errorDegrees)
        guard xs.count > 1 else { return .nan }
        let m = meanErrorDegrees
        let varSum = xs.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(xs.count - 1)
        return varSum.squareRoot()
    }

    private var meanErrorPoints: Double {
        guard !validResults.isEmpty else { return .nan }
        return validResults.map(\.errorPoints).reduce(0, +) / Double(validResults.count)
    }

    private var meanDistanceCM: Double {
        guard !validResults.isEmpty else { return .nan }
        return validResults.map(\.meanDistanceMeters).reduce(0, +) / Double(validResults.count) * 100.0
    }

    // MARK: - Export

    private func exportResults() {
        var lines: [String] = []
        lines.append("=== EyeBee Gaze Accuracy Test ===")
        lines.append("timestamp: \(ISO8601DateFormatter().string(from: .now))")
        lines.append(String(format: "mean error: %.2f deg (SD %.2f), %.1f pt", meanErrorDegrees, sdErrorDegrees, meanErrorPoints))
        lines.append(String(format: "mean face distance: %.1f cm", meanDistanceCM))
        lines.append(String(format: "lock target: %.0f ± %.1f cm", lockTargetCM, Self.lockToleranceCM))
        lines.append("idx\ttargetX\ttargetY\tgazeX\tgazeY\terr_pt\terr_deg\tN\tdist_cm")
        for r in results {
            lines.append(String(
                format: "%d\t%.0f\t%.0f\t%.0f\t%.0f\t%.1f\t%.2f\t%d\t%.1f",
                r.index, r.target.x, r.target.y, r.meanGaze.x, r.meanGaze.y,
                r.errorPoints, r.errorDegrees, r.sampleCount, r.meanDistanceMeters * 100.0
            ))
        }
        let text = lines.joined(separator: "\n")
        print(text)

        let name = "eyebee-accuracy-\(Int(Date().timeIntervalSince1970)).txt"
        if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? text.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Subviews

    private func cardOutlines(in size: CGSize) -> some View {
        ForEach(Array(cardFrames(in: size).enumerated()), id: \.offset) { _, frame in
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(DSColor.textPrimary.opacity(0.12), lineWidth: 2)
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
        }
    }

    private func targetDot(collecting: Bool, inBand: Bool) -> some View {
        // Out of band → dim grey dot with a gold ring: "fix your distance before looking".
        Circle()
            .fill(inBand ? (collecting ? DSColor.dwellProgress : DSColor.focus)
                         : DSColor.textPrimary.opacity(0.18))
            .frame(width: 36, height: 36)
            .overlay(Circle().fill(.white).frame(width: 8, height: 8))
            .overlay(Circle().stroke(inBand ? DSColor.focusBorder : DSColor.warning, lineWidth: 2))
    }

    private var distanceStatus: (text: String, color: Color) {
        guard liveDistanceCM > 0 else {
            return ("거리 인식 안 됨", DSColor.textPrimary.opacity(0.4))
        }
        let delta = liveDistanceCM - lockTargetCM
        if abs(delta) <= Self.lockToleranceCM {
            return ("\(Int(liveDistanceCM))cm · 좋음 ✓", DSColor.dwellProgress)
        }
        // distance > target → too far → come closer; distance < target → move back
        let hint = delta > 0 ? "더 가까이" : "더 멀리"
        return ("\(Int(liveDistanceCM))cm · \(hint)", DSColor.warning)
    }

    private func overlayCard(geo: GeometryProxy) -> some View {
        VStack(spacing: 10) {
            Text("정확도 측정")
                .font(DSFont.stepTitle())
                .foregroundStyle(DSColor.textPrimary)
            Text("점 \(currentIndex + 1)/\(targetCount) — 점을 응시하세요")
                .font(DSFont.caption())
                .foregroundStyle(DSColor.textPrimary.opacity(0.7))
            Text(distanceStatus.text)
                .font(DSFont.caption().monospaced().bold())
                .foregroundStyle(distanceStatus.color)
            Text("목표 \(Int(lockTargetCM))±\(Int(Self.lockToleranceCM))cm · "
                 + (phase == .collecting ? "측정 중 \(samples.count)/\(requiredSamples)" : "준비…"))
                .font(DSFont.caption())
                .foregroundStyle(DSColor.textPrimary.opacity(0.5))
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(DSColor.cardDefault.opacity(0.95)))
        .position(x: geo.size.width / 2, y: geo.size.height - 80)
    }

    private var resultsView: some View {
        VStack(spacing: 14) {
            Text("측정 결과")
                .font(DSFont.stepTitle())
                .foregroundStyle(DSColor.textPrimary)
            Text(String(format: "평균 오차  %.2f°  (SD %.2f)", meanErrorDegrees, sdErrorDegrees))
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(DSColor.dwellProgress)
            Text(String(format: "%.0f pt · 평균 거리 %.0f cm", meanErrorPoints, meanDistanceCM))
                .font(DSFont.caption())
                .foregroundStyle(DSColor.textPrimary.opacity(0.7))

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(results) { r in
                        Text(r.sampleCount == 0
                             ? String(format: "#%d  —  표본 없음", r.index + 1)
                             : String(format: "#%d  %.2f°  (%.0f pt, N=%d)", r.index + 1, r.errorDegrees, r.errorPoints, r.sampleCount))
                            .font(DSFont.caption().monospaced())
                            .foregroundStyle(DSColor.textPrimary.opacity(0.8))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
            }
            .frame(maxHeight: 260)

            HStack(spacing: 16) {
                Button(action: startTest) {
                    Text("다시 측정")
                        .font(DSFont.cardText())
                        .foregroundStyle(DSColor.textPrimary)
                        .padding(.horizontal, 32).padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DSColor.cardDefault))
                }
                Button(action: onClose) {
                    Text("닫기")
                        .font(DSFont.cardText())
                        .foregroundStyle(DSColor.textPrimary)
                        .padding(.horizontal, 32).padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DSColor.cardDefault))
                }
            }
        }
        .padding(32)
    }
}

#Preview("GazeAccuracyTestView", traits: .fixedLayout(width: 1194, height: 834), .landscapeLeft) {
    GazeAccuracyTestView(engine: EyeTrackingEngine())
}
