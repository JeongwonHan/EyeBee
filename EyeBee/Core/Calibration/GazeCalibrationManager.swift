import Foundation
import CoreGraphics

@Observable
class GazeCalibrationManager {
    enum Phase: String, CaseIterable {
        case idle, center, left, right, top, bottom, computing, complete
    }

    struct CalibrationPair {
        let screenTarget: CGPoint
        let gazeAverage: CGPoint
    }

    struct CalibrationData: Codable {
        var scaleX: CGFloat = 1.0
        var offsetX: CGFloat = 0.0
        var scaleY: CGFloat = 1.0
        var offsetY: CGFloat = 0.0
    }

    private(set) var currentPhase: Phase = .idle
    private(set) var calibrationData: CalibrationData = .init()
    private(set) var isCalibrated: Bool = false
    private(set) var validSampleCount: Int = 0

    private var samples: [CGPoint] = []
    private var collectedPairs: [CalibrationPair] = []
    // V6 = lookAtPoint contract (V7 ray-plane was reverted with the projection).
    private let calibrationStorageKey = "gazeCalibrationV6"

    static let targets: [(phase: Phase, normalized: CGPoint)] = [
        (.center, CGPoint(x: 0.5, y: 0.5)),
        (.left,   CGPoint(x: 0.1, y: 0.5)),
        (.right,  CGPoint(x: 0.9, y: 0.5)),
        (.top,    CGPoint(x: 0.5, y: 0.1)),
        (.bottom, CGPoint(x: 0.5, y: 0.9)),
    ]

    static let minSamplesPerPhase: Int = 30
    /// Permissive magnitude gate — only rejects runaway amplification (a negative scale
    /// is valid: the projection is inverted and calibration absorbs the sign).
    static let validScaleRange: ClosedRange<CGFloat> = 0.2...20.0

    // MARK: - Calibration Flow

    func startCalibration() {
        samples.removeAll()
        collectedPairs.removeAll()
        calibrationData = .init()
        isCalibrated = false
        validSampleCount = 0
        currentPhase = .center
    }

    func addSample(_ rawGazePoint: CGPoint) {
        guard rawGazePoint != .zero else { return }
        guard Self.isCollectingPhase(currentPhase) else { return }
        samples.append(rawGazePoint)
        validSampleCount = samples.count
    }

    static func isCollectingPhase(_ phase: Phase) -> Bool {
        switch phase {
        case .center, .left, .right, .top, .bottom: return true
        default: return false
        }
    }

    var canAdvance: Bool {
        samples.count >= Self.minSamplesPerPhase
    }

    func advancePhase(screenSize: CGSize) {
        guard canAdvance else { return }
        finalizeCurrentPhase(screenSize: screenSize)

        switch currentPhase {
        case .center: currentPhase = .left
        case .left:   currentPhase = .right
        case .right:  currentPhase = .top
        case .top:    currentPhase = .bottom
        case .bottom:
            currentPhase = .computing
            computeCalibration()
        default: break
        }

        samples.removeAll()
        validSampleCount = 0
    }

    // MARK: - Phase Finalization

    private func finalizeCurrentPhase(screenSize: CGSize) {
        guard !samples.isEmpty else { return }
        let avg = trimmedMeanPoint(samples)
        guard let target = Self.targets.first(where: { $0.phase == currentPhase }) else { return }
        let screenTarget = CGPoint(
            x: target.normalized.x * screenSize.width,
            y: target.normalized.y * screenSize.height
        )
        collectedPairs.append(CalibrationPair(screenTarget: screenTarget, gazeAverage: avg))
    }

    // MARK: - Computation

    private func computeCalibration() {
        // collectedPairs order follows the phase order: center, left, right, top, bottom.
        guard collectedPairs.count == 5 else {
            currentPhase = .idle
            return
        }

        let center = collectedPairs[0]
        let left = collectedPairs[1]
        let right = collectedPairs[2]
        let top = collectedPairs[3]
        let bottom = collectedPairs[4]

        // X is fit from center/left/right, Y from center/top/bottom; each axis needs a
        // usable raw range before fitting.
        let gazeRangeX = right.gazeAverage.x - left.gazeAverage.x
        let gazeRangeY = bottom.gazeAverage.y - top.gazeAverage.y
        guard abs(gazeRangeX) > 1.0 else {
            print("[Cal] FAILED: gazeRangeX=\(gazeRangeX) too narrow")
            currentPhase = .idle
            return
        }
        guard abs(gazeRangeY) > 1.0 else {
            print("[Cal] FAILED: gazeRangeY=\(gazeRangeY) too narrow")
            currentPhase = .idle
            return
        }

        guard let fitX = linearFit(pairs: [center, left, right], axis: \.x),
              let fitY = linearFit(pairs: [center, top, bottom], axis: \.y) else {
            print("[Cal] FAILED: linear fit could not be computed")
            currentPhase = .idle
            return
        }

        calibrationData.scaleX = fitX.scale
        calibrationData.offsetX = fitX.offset
        calibrationData.scaleY = fitY.scale
        calibrationData.offsetY = fitY.offset

        // A negative scale is legitimate (inverted projection), so gate on magnitude.
        guard Self.validScaleRange.contains(abs(calibrationData.scaleX)),
              Self.validScaleRange.contains(abs(calibrationData.scaleY)) else {
            print("[Cal] FAILED: scaleX=\(calibrationData.scaleX) scaleY=\(calibrationData.scaleY) outside \(Self.validScaleRange)")
            calibrationData = .init()
            currentPhase = .idle
            isCalibrated = false
            UserDefaults.standard.removeObject(forKey: calibrationStorageKey)
            return
        }

        print("[Cal] RESULT: scaleX=\(String(format:"%.2f", calibrationData.scaleX)) offsetX=\(String(format:"%.1f", calibrationData.offsetX)) scaleY=\(String(format:"%.2f", calibrationData.scaleY)) offsetY=\(String(format:"%.1f", calibrationData.offsetY))")
        print("[Cal] X gaze L=(\(Int(left.gazeAverage.x))) R=(\(Int(right.gazeAverage.x))) rangeX=\(Int(gazeRangeX)) | Y gaze T=(\(Int(top.gazeAverage.y))) B=(\(Int(bottom.gazeAverage.y))) rangeY=\(Int(gazeRangeY))")

        isCalibrated = true
        currentPhase = .complete
        save()
    }

    // MARK: - Apply Calibration

    func calibrate(_ rawPoint: CGPoint) -> CGPoint {
        guard isCalibrated else { return rawPoint }
        return CGPoint(
            x: rawPoint.x * calibrationData.scaleX + calibrationData.offsetX,
            y: rawPoint.y * calibrationData.scaleY + calibrationData.offsetY
        )
    }

    // MARK: - Persistence

    func save() {
        guard Self.isValid(calibrationData) else { return }
        if let calibrationPayload = try? JSONEncoder().encode(calibrationData) {
            UserDefaults.standard.set(calibrationPayload, forKey: calibrationStorageKey)
        }
    }

    func load() -> Bool {
        guard let calibrationPayload = UserDefaults.standard.data(forKey: calibrationStorageKey),
              let storedCalibration = try? JSONDecoder().decode(CalibrationData.self, from: calibrationPayload)
        else { return false }
        guard Self.isValid(storedCalibration) else {
            UserDefaults.standard.removeObject(forKey: calibrationStorageKey)
            return false
        }
        calibrationData = storedCalibration
        isCalibrated = true
        currentPhase = .complete
        return true
    }

    func reset() {
        currentPhase = .idle
        samples.removeAll()
        collectedPairs.removeAll()
        calibrationData = .init()
        isCalibrated = false
        validSampleCount = 0
        UserDefaults.standard.removeObject(forKey: calibrationStorageKey)
    }

    private static func isValid(_ calibrationData: CalibrationData) -> Bool {
        guard validScaleRange.contains(abs(calibrationData.scaleX)) else { return false }
        guard validScaleRange.contains(abs(calibrationData.scaleY)) else { return false }
        guard calibrationData.offsetX.isFinite else { return false }
        guard calibrationData.offsetY.isFinite else { return false }
        return true
    }

    private func trimmedMeanPoint(_ points: [CGPoint]) -> CGPoint {
        CGPoint(
            x: trimmedMean(points.map(\.x)),
            y: trimmedMean(points.map(\.y))
        )
    }

    private func trimmedMean(_ values: [CGFloat]) -> CGFloat {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let trimCount = values.count >= 10 ? values.count / 5 : 0
        let start = trimCount
        let end = max(start + 1, sorted.count - trimCount)
        let kept = sorted[start..<end]
        return kept.reduce(0, +) / CGFloat(kept.count)
    }

    private func linearFit(pairs: [CalibrationPair], axis: KeyPath<CGPoint, CGFloat>) -> (scale: CGFloat, offset: CGFloat)? {
        guard !pairs.isEmpty else { return nil }

        let n = CGFloat(pairs.count)
        let sumRaw = pairs.map { $0.gazeAverage[keyPath: axis] }.reduce(0, +)
        let sumScreen = pairs.map { $0.screenTarget[keyPath: axis] }.reduce(0, +)
        let sumRawScreen = pairs.map { $0.gazeAverage[keyPath: axis] * $0.screenTarget[keyPath: axis] }.reduce(0, +)
        let sumRawSquared = pairs.map { $0.gazeAverage[keyPath: axis] * $0.gazeAverage[keyPath: axis] }.reduce(0, +)

        let denominator = n * sumRawSquared - sumRaw * sumRaw
        guard abs(denominator) > 0.0001 else { return nil }

        let scale = (n * sumRawScreen - sumRaw * sumScreen) / denominator
        let offset = (sumScreen - scale * sumRaw) / n
        guard scale.isFinite, offset.isFinite else { return nil }
        return (scale, offset)
    }
}
