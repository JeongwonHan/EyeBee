import SwiftUI
import Combine

struct CalibrationView: View {
    let engine: EyeTrackingEngine
    let calibrationManager: GazeCalibrationManager

    let tickTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    @State private var countdownRemaining: TimeInterval = 3.0
    @State private var phaseStartTime: Date = .now
    private let phaseDuration: TimeInterval = 3.0
    private let sampleCollectionDelay: TimeInterval = 0.5

    private let phaseLabels: [GazeCalibrationManager.Phase: String] = [
        .center: "화면 가운데를 보세요",
        .left: "왼쪽을 보세요",
        .right: "오른쪽을 보세요",
        .top: "위쪽을 보세요",
        .bottom: "아래쪽을 보세요",
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DSColor.background
                    .ignoresSafeArea()

                // Target circle at phase position
                if isCollectingPhase {
                    pulsingTarget()
                        .position(
                            x: targetNormalized.x * geo.size.width,
                            y: targetNormalized.y * geo.size.height
                        )
                        .animation(.easeInOut(duration: 0.4), value: calibrationManager.currentPhase)
                }

                // Info card
                VStack(spacing: 0) {
                    Spacer(minLength: 32)

                    phaseCard(maxWidth: min(geo.size.width * 0.42, 420))

                    Spacer(minLength: 24)

                    if isCollectingPhase {
                        StepIndicator(
                            totalSteps: 5,
                            currentStep: phaseStepIndex
                        )
                        .padding(.bottom, max(24, geo.safeAreaInsets.bottom + 12))
                    }
                }
            }
            .onReceive(tickTimer) { _ in
                guard engine.isTracking else { return }
                guard isCollectingPhase else { return }

                let elapsed = Date().timeIntervalSince(phaseStartTime)

                // Blink rejection
                if elapsed >= sampleCollectionDelay,
                   engine.leftEyeBlink <= 0.15,
                   engine.rightEyeBlink <= 0.15 {
                    calibrationManager.addSample(engine.gazeScreenPoint)
                }

                if calibrationManager.canAdvance {
                    calibrationManager.advancePhase(screenSize: geo.size)
                    resetCountdown()
                    return
                }

                // Countdown
                countdownRemaining = max(0, phaseDuration - elapsed)

                if elapsed >= phaseDuration {
                    if calibrationManager.canAdvance {
                        calibrationManager.advancePhase(screenSize: geo.size)
                        resetCountdown()
                    } else {
                        // Not enough valid samples — restart countdown for same phase
                        resetCountdown()
                    }
                }
            }
            .onAppear {
                if calibrationManager.currentPhase == .idle {
                    calibrationManager.startCalibration()
                }
                resetCountdown()
            }
        }
    }

    // MARK: - Subviews

    private func pulsingTarget() -> some View {
        Circle()
            .fill(DSColor.focus)
            .frame(width: 80, height: 80)
            .overlay(
                Circle()
                    .stroke(DSColor.focusBorder, lineWidth: 3)
            )
            .overlay(
                Circle()
                    .fill(DSColor.focusBorder)
                    .frame(width: 12, height: 12)
            )
            .modifier(PulseModifier())
    }

    @ViewBuilder
    private func phaseCard(maxWidth: CGFloat) -> some View {
        VStack(spacing: 18) {
            Group {
                if calibrationManager.currentPhase == .complete {
                    Text("보정 완료!")
                } else if let label = phaseLabels[calibrationManager.currentPhase] {
                    Text(label)
                } else {
                    Text("보정 준비 중...")
                }
            }
            .font(DSFont.cardText())
            .foregroundStyle(DSColor.textPrimary)

            Text("원 안을 바라보세요")
                .font(DSFont.caption())
                .foregroundStyle(DSColor.textPrimary.opacity(0.7))
                .multilineTextAlignment(.center)
                .opacity(isCollectingPhase ? 1 : 0)

            if isCollectingPhase {
                Text("\(Int(ceil(countdownRemaining)))")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(DSColor.dwellProgress)
                    .contentTransition(.numericText())
                    .animation(.easeInOut(duration: 0.3), value: Int(ceil(countdownRemaining)))

                Text("샘플: \(calibrationManager.validSampleCount)/\(GazeCalibrationManager.minSamplesPerPhase)")
                    .font(DSFont.caption())
                    .foregroundStyle(DSColor.textPrimary.opacity(0.4))
            }
        }
        .frame(maxWidth: maxWidth)
        .padding(.horizontal, 32)
        .padding(.vertical, 28)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(DSColor.cardDefault.opacity(0.96))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(DSColor.dwellProgress.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.06), radius: 18, y: 8)
        .transition(.opacity)
    }

    // MARK: - Helpers

    private func resetCountdown() {
        phaseStartTime = .now
        countdownRemaining = phaseDuration
    }

    private var targetNormalized: CGPoint {
        guard let target = GazeCalibrationManager.targets.first(where: { $0.phase == calibrationManager.currentPhase }) else { return CGPoint(x: 0.5, y: 0.5) }
        return target.normalized
    }

    private var isCollectingPhase: Bool {
        GazeCalibrationManager.isCollectingPhase(calibrationManager.currentPhase)
    }

    private var phaseStepIndex: Int {
        switch calibrationManager.currentPhase {
        case .center: return 0
        case .left: return 1
        case .right: return 2
        case .top: return 3
        case .bottom: return 4
        default: return 4
        }
    }
}

// MARK: - Pulse Animation Modifier

private struct PulseModifier: ViewModifier {
    @State private var isPulsing = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPulsing ? 1.08 : 0.95)
            .opacity(isPulsing ? 1.0 : 0.85)
            .animation(
                .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                value: isPulsing
            )
            .onAppear { isPulsing = true }
    }
}

#Preview("CalibrationView", traits: .fixedLayout(width: 1194, height: 834), .landscapeLeft) {
    CalibrationView(
        engine: EyeTrackingEngine(),
        calibrationManager: GazeCalibrationManager()
    )
}
