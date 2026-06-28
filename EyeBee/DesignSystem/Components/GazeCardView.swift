import SwiftUI

// MARK: - Card State

enum CardState: Equatable {
    case `default`
    case focused
    case dwelling(progress: CGFloat) // 0.0 ~ 1.0
    case confirmed
    case disabled
    case disabledFocused
}

// MARK: - GazeCardView

struct GazeCardView: View {
    let card: CardItem
    let state: CardState
    let onTap: () -> Void
    /// Override the default-state background color (e.g., amber for back card)
    var customBaseColor: Color? = nil
    /// When true: renders at 50% opacity and ignores tap/dwell (e.g., disabled emoji card)
    var isDisabled: Bool = false

    var body: some View {
        VStack(spacing: 8) {
            if let emoji = card.emoji {
                Text(emoji)
                    .font(.system(size: 40))
            }
            Text(card.label)
                .font(DSFont.cardText())
                .foregroundStyle(textColor)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(DSSpacing.cardPadding)
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: DSCard.cornerRadius))
        .overlay(cardBorderOverlay)
        .scaleEffect(scaleValue)
        .shadow(color: .black.opacity(shadowOpacity), radius: DSCard.shadowRadius, y: 1)
        .opacity(opacityValue)
        .animation(.easeInOut(duration: 0.2), value: state)
        .onTapGesture {
            guard !isInteractionDisabled else { return }
            onTap()
        }
        .accessibilityLabel(card.label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isInteractionDisabled ? .isStaticText : [])
    }
}

private struct DwellBorderShape: Shape {
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let radius = min(cornerRadius, min(rect.width, rect.height) / 2)
        let topLeft = CGPoint(x: rect.minX, y: rect.minY)
        let topRight = CGPoint(x: rect.maxX, y: rect.minY)
        let bottomRight = CGPoint(x: rect.maxX, y: rect.maxY)
        let bottomLeft = CGPoint(x: rect.minX, y: rect.maxY)

        var path = Path()
        path.move(to: CGPoint(x: topLeft.x + radius, y: topLeft.y))
        path.addLine(to: CGPoint(x: topRight.x - radius, y: topRight.y))
        path.addArc(
            center: CGPoint(x: topRight.x - radius, y: topRight.y + radius),
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: bottomRight.x, y: bottomRight.y - radius))
        path.addArc(
            center: CGPoint(x: bottomRight.x - radius, y: bottomRight.y - radius),
            radius: radius,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: bottomLeft.x + radius, y: bottomLeft.y))
        path.addArc(
            center: CGPoint(x: bottomLeft.x + radius, y: bottomLeft.y - radius),
            radius: radius,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: topLeft.x, y: topLeft.y + radius))
        path.addArc(
            center: CGPoint(x: topLeft.x + radius, y: topLeft.y + radius),
            radius: radius,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - State-based styling

private extension GazeCardView {
    @ViewBuilder
    var cardBorderOverlay: some View {
        switch state {
        case .default, .focused, .confirmed, .disabled, .disabledFocused:
            RoundedRectangle(cornerRadius: DSCard.cornerRadius)
                .stroke(borderColor, lineWidth: borderWidth)
        case .dwelling(let progress):
            ZStack {
                RoundedRectangle(cornerRadius: DSCard.cornerRadius)
                    .stroke(DSColor.focusBorder.opacity(0.35), lineWidth: borderWidth)

                DwellBorderShape(cornerRadius: DSCard.cornerRadius)
                    .trim(from: 0, to: progress)
                    .stroke(
                        DSColor.dwellProgress,
                        style: StrokeStyle(lineWidth: borderWidth, lineCap: .round, lineJoin: .round)
                    )
                    .animation(.linear(duration: 0.1), value: progress)
            }
        }
    }

    var backgroundColor: Color {
        switch state {
        case .default:
            customBaseColor ?? DSColor.cardDefault
        case .focused:
            DSColor.focus
        case .dwelling:
            DSColor.focus
        case .confirmed:
            DSColor.confirmed
        case .disabled:
            customBaseColor ?? DSColor.cardDefault
        case .disabledFocused:
            (customBaseColor ?? DSColor.cardDefault).opacity(0.75)
        }
    }

    var borderColor: Color {
        switch state {
        case .default:
            Color.gray.opacity(0.2)
        case .focused:
            DSColor.focusBorder
        case .dwelling:
            DSColor.focusBorder
        case .confirmed:
            DSColor.confirmed
        case .disabled:
            Color.gray.opacity(0.18)
        case .disabledFocused:
            DSColor.focusBorder.opacity(0.35)
        }
    }

    var borderWidth: CGFloat {
        switch state {
        case .default, .disabled:
            1
        case .focused, .dwelling, .confirmed:
            4
        case .disabledFocused:
            3
        }
    }

    var textColor: Color {
        switch state {
        case .default, .focused, .dwelling, .disabled, .disabledFocused:
            DSColor.textPrimary
        case .confirmed:
            DSColor.textOnConfirmed
        }
    }

    var scaleValue: CGFloat {
        switch state {
        case .default:
            1.0
        case .focused, .dwelling:
            DSCard.focusScale
        case .confirmed, .disabled:
            1.0
        case .disabledFocused:
            1.02
        }
    }

    var shadowOpacity: Double {
        switch state {
        case .default, .disabled:
            0.05
        case .focused, .dwelling:
            0.12
        case .confirmed:
            0.08
        case .disabledFocused:
            0.07
        }
    }

    var isInteractionDisabled: Bool {
        isDisabled || state == .disabled || state == .disabledFocused
    }

    var opacityValue: Double {
        isInteractionDisabled ? 0.5 : 1.0
    }
}

// MARK: - Preview

#Preview("Card States") {
    HStack(spacing: DSSpacing.cardGap) {
        GazeCardView(card: .previewSamples[0], state: .default) {
            print("default tapped")
        }
        GazeCardView(card: .previewSamples[1], state: .focused) {
            print("focused tapped")
        }
        GazeCardView(card: .previewSamples[2], state: .dwelling(progress: 0.6)) {
            print("dwelling tapped")
        }
        GazeCardView(card: .previewSamples[3], state: .confirmed) {
            print("confirmed tapped")
        }
        GazeCardView(card: .previewSamples[0], state: .disabledFocused) {
            print("disabled focused tapped")
        }
    }
    .frame(height: 160)
    .padding()
    .background(DSColor.background)
}
