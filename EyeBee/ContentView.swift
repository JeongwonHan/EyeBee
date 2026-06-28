import SwiftUI

/// ContentView is no longer the primary navigation owner.
/// Navigation is managed by AppCoordinator via EyeBeeApp.
/// This file is retained for backward compatibility with Xcode project references.
struct ContentView: View {
    var body: some View {
        Text("EyeBee")
            .font(DSFont.cardText())
            .foregroundStyle(DSColor.textPrimary)
    }
}

#Preview {
    ContentView()
}
