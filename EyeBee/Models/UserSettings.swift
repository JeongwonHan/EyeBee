import Foundation

struct UserSettings: Codable {
    var dwellDuration: Double = 1.8            // 1,800ms default
    var dwellDurationBack: Double = 2.0        // 2,000ms for back button
    var ttsRate: Float = 0.45                  // Slower than default
    var gazeSmoothing: Int = 7                 // 7-frame weighted MA
    var iVTThreshold: Double = 30.0            // 30°/s saccade detection
    var gazeRangeMin: Float?                   // Personal gaze range (left extreme, Q1)
    var gazeRangeMax: Float?                   // Personal gaze range (right extreme, Q3)
    var hasCompletedOnboarding: Bool = false
}

@Observable
class UserSettingsStore {
    private(set) var settings: UserSettings
    private let storageKey = "userSettings"

    init() {
        if let storedSettingsPayload = UserDefaults.standard.data(forKey: storageKey),
           let storedSettings = try? JSONDecoder().decode(UserSettings.self, from: storedSettingsPayload) {
            self.settings = storedSettings
        } else {
            self.settings = UserSettings()
        }
    }

    func update(_ mutation: (inout UserSettings) -> Void) {
        mutation(&settings)
        save()
    }

    private func save() {
        if let settingsPayload = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(settingsPayload, forKey: storageKey)
        }
    }
}
