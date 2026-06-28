import SwiftUI

/// Top-row back affordance for the previous depth; dwell (backDwell) or tap pops one
/// depth. Driven by the grid's active `GazeCardInteractionController`.
struct TopPeekView: View {
    let title: String
    var systemImage: String = "chevron.up"
    var accessibilityLabel: String? = nil
    var isFocused: Bool = false
    var progress: Double = 0
    var onTap: () -> Void = {}

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: DSCard.cornerRadius)
                .fill(isFocused ? DSColor.focus : DSColor.cardDefault)

            if isFocused, progress > 0 {
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: DSCard.cornerRadius)
                        .fill(DSColor.dwellProgress.opacity(0.30))
                        .frame(width: geo.size.width * progress)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: systemImage)
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(DSFont.preview())
            .foregroundStyle(isFocused ? DSColor.textOnFocus : DSColor.textPrimary)
            .padding(.horizontal, DSSpacing.screenPadding)
        }
        .overlay(
            RoundedRectangle(cornerRadius: DSCard.cornerRadius)
                .strokeBorder(DSColor.amber, lineWidth: isFocused ? DSCard.borderWidth : 0)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityLabel(accessibilityLabel ?? "뒤로: \(title)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }
}

#Preview("Top Peek") {
    VStack(spacing: 16) {
        TopPeekView(title: "어떤 말을 하고 싶으세요?")
        TopPeekView(title: "요청", isFocused: true, progress: 0.4)
    }
    .frame(height: 200)
    .padding()
    .background(DSColor.background)
}
