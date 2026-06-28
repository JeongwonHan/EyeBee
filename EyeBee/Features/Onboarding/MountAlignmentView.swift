import SwiftUI

/// Caregiver-facing mount alignment guide: uses the running face tracking to coach the
/// device into the ~50 cm "sweet spot" (correct distance, centered face). Display-only,
/// direction-agnostic ("center the dot"), callable anytime via `onClose`.
struct MountAlignmentView: View {
    let engine: EyeTrackingEngine
    var onClose: () -> Void = {}

    // Sweet spot ≈ 50 cm bedside mount.
    private let targetMinMeters: Float = 0.42
    private let targetMaxMeters: Float = 0.58
    private let centerTolerance: CGFloat = 0.07     // |faceOffset| treated as centered
    private let reticleScale: CGFloat = 650          // faceOffset → points
    private let reticleRadius: CGFloat = 70

    private var hasFace: Bool { engine.isTracking && engine.faceDistanceMeters > 0.05 }
    private var distanceCM: Int { Int((engine.faceDistanceMeters * 100).rounded()) }
    private var distanceOK: Bool {
        engine.faceDistanceMeters >= targetMinMeters && engine.faceDistanceMeters <= targetMaxMeters
    }
    private var centerOK: Bool {
        hypot(engine.faceOffset.x, engine.faceOffset.y) <= centerTolerance
    }
    private var isAligned: Bool { hasFace && distanceOK && centerOK }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DSColor.background.ignoresSafeArea()

                reticle(in: geo.size)

                VStack(spacing: DSSpacing.screenPadding) {
                    Text("거치 정렬")
                        .font(DSFont.stepTitle())
                        .foregroundStyle(DSColor.textPrimary)

                    statusCard

                    Spacer()

                    Button(action: onClose) {
                        Text("닫기")
                            .font(DSFont.cardText())
                            .foregroundStyle(DSColor.textPrimary)
                            .padding(.horizontal, 40)
                            .padding(.vertical, 16)
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(DSColor.cardDefault)
                            )
                    }
                }
                .padding(DSSpacing.screenPadding * 1.5)
            }
        }
    }

    // MARK: - Reticle

    @ViewBuilder
    private func reticle(in size: CGSize) -> some View {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let ringColor = centerOK ? DSColor.dwellProgress : DSColor.textPrimary.opacity(0.4)

        Circle()
            .stroke(ringColor, style: StrokeStyle(lineWidth: 4, dash: centerOK ? [] : [8, 8]))
            .frame(width: reticleRadius * 2, height: reticleRadius * 2)
            .position(center)

        // Live face dot (only when a face is present).
        if hasFace {
            Circle()
                .fill(DSColor.focus)
                .frame(width: 28, height: 28)
                .position(
                    x: center.x + engine.faceOffset.x * reticleScale,
                    y: center.y - engine.faceOffset.y * reticleScale
                )
                .animation(.easeOut(duration: 0.1), value: engine.faceOffset)
        }
    }

    // MARK: - Status

    @ViewBuilder
    private var statusCard: some View {
        VStack(spacing: 14) {
            if isAligned {
                Label("정렬 완료", systemImage: "checkmark.circle.fill")
                    .font(DSFont.cardText())
                    .foregroundStyle(DSColor.dwellProgress)
            } else if !hasFace {
                Text("얼굴이 보이지 않아요\n카메라 앞으로 오세요")
                    .multilineTextAlignment(.center)
                    .font(DSFont.cardText())
                    .foregroundStyle(DSColor.textPrimary)
            } else {
                Text("원 안에 점을 맞추고, 거리를 맞춰 주세요")
                    .multilineTextAlignment(.center)
                    .font(DSFont.cardText())
                    .foregroundStyle(DSColor.textPrimary)
            }

            if hasFace {
                HStack(spacing: 8) {
                    Image(systemName: distanceOK ? "checkmark.circle.fill" : "arrow.up.arrow.down.circle")
                    Text(distanceGuidance)
                }
                .font(DSFont.caption())
                .foregroundStyle(distanceOK ? DSColor.dwellProgress : DSColor.textPrimary.opacity(0.7))
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(DSColor.cardDefault.opacity(0.96))
        )
    }

    private var distanceGuidance: String {
        guard hasFace else { return "" }
        if engine.faceDistanceMeters < targetMinMeters { return "조금 멀리 (약 \(distanceCM)cm)" }
        if engine.faceDistanceMeters > targetMaxMeters { return "조금 가까이 (약 \(distanceCM)cm)" }
        return "거리 좋음 (약 \(distanceCM)cm)"
    }
}
