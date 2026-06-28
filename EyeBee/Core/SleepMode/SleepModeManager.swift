import UIKit

@Observable
class SleepModeManager {

    private(set) var isSleeping: Bool = false

    private weak var engine: EyeTrackingEngine?

    init(engine: EyeTrackingEngine) {
        self.engine = engine
    }

    @MainActor
    func enterSleep() {
        engine?.pauseTracking()
        UIApplication.shared.isIdleTimerDisabled = false
        isSleeping = true
    }

    @MainActor
    func wakeUp() {
        engine?.resumeTracking()
        UIApplication.shared.isIdleTimerDisabled = true
        isSleeping = false
    }
}
