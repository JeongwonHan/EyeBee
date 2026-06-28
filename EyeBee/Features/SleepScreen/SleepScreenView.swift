import SwiftUI

struct SleepScreenView: View {
    let sleepManager: SleepModeManager
    let engine: EyeTrackingEngine

    /// Tracks how long eyes have been open (blendShape < 0.3) to trigger wake
    @State private var eyeOpenStartTime: TimeInterval?

    private let wakeThreshold: TimeInterval = 0.5  // 0.5s sustained eye-open to wake

    var body: some View {
        ZStack {
            Color.black.opacity(0.9)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.white.opacity(0.6))

                Text("화면을 터치해주세요")
                    .font(DSFont.cardText())
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .allowsHitTesting(true)
        .onTapGesture {
            sleepManager.wakeUp()
        }
        .onChange(of: engine.leftEyeBlink) { _, _ in
            checkEyeOpen()
        }
        .onChange(of: engine.rightEyeBlink) { _, _ in
            checkEyeOpen()
        }
    }

    private func checkEyeOpen() {
        let isOpen = engine.leftEyeBlink < 0.3 && engine.rightEyeBlink < 0.3
        let now = CACurrentMediaTime()

        if isOpen {
            if eyeOpenStartTime == nil {
                eyeOpenStartTime = now
            } else if let start = eyeOpenStartTime, now - start >= wakeThreshold {
                sleepManager.wakeUp()
                eyeOpenStartTime = nil
            }
        } else {
            eyeOpenStartTime = nil
        }
    }
}

#Preview("SleepScreenView") {
    SleepScreenView(
        sleepManager: SleepModeManager(engine: EyeTrackingEngine()),
        engine: EyeTrackingEngine()
    )
}
