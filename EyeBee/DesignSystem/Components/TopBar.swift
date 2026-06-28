import SwiftUI

struct TopBar: View {
    let title: String
    let totalSteps: Int
    let currentStep: Int

    var body: some View {
        HStack {
            Spacer()
            VStack(spacing: 6) {
                Text(title)
                    .font(DSFont.stepTitle())
                    .foregroundStyle(DSColor.textPrimary)
                StepIndicator(totalSteps: totalSteps, currentStep: currentStep)
            }
            Spacer()
        }
        .frame(height: DSSpacing.topBarHeight)
        .padding(.horizontal, DSSpacing.screenPadding)
        .background(DSColor.background)
    }
}

#Preview("TopBar") {
    VStack {
        TopBar(title: "내 생각 전하기", totalSteps: 3, currentStep: 0)
        TopBar(title: "불편한 점 전하기?", totalSteps: 3, currentStep: 1)
    }
    .background(DSColor.background)
}
