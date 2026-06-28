import SwiftUI

struct StepIndicator: View {
    let totalSteps: Int
    let currentStep: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<totalSteps, id: \.self) { index in
                Circle()
                    .fill(index <= currentStep ? DSColor.dwellProgress : Color.gray.opacity(0.3))
                    .frame(width: 10, height: 10)
                    .animation(.easeInOut(duration: 0.2), value: currentStep)
            }
        }
    }
}

#Preview("StepIndicator") {
    VStack(spacing: 20) {
        StepIndicator(totalSteps: 3, currentStep: 0)
        StepIndicator(totalSteps: 3, currentStep: 1)
        StepIndicator(totalSteps: 3, currentStep: 2)
    }
    .padding()
    .background(DSColor.background)
}
