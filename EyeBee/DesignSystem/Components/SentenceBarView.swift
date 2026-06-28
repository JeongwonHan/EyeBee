import SwiftUI

/// Display-only sentence area. Default shows the joined `outputs` (breadcrumb); when
/// `announcement` is non-nil it flashes amber with the just-spoken sentence until the
/// host clears it after `outputFlashDuration`.
struct SentenceBarView: View {
    let outputs: [String]
    var separator: String = " "        // " › " for the stage breadcrumb
    var placeholder: String = "선택한 문장이 여기에 표시됩니다"
    var announcement: String? = nil

    private var isAnnouncing: Bool { announcement != nil }

    var body: some View {
        HStack {
            Text(displayText)
                .font(DSFont.preview())
                .foregroundStyle(textColor)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, DSSpacing.screenPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isAnnouncing ? DSColor.accent : DSColor.cardDefault)
        .animation(.easeInOut(duration: 0.2), value: isAnnouncing)
        .accessibilityLabel(displayText)
        .accessibilityAddTraits(isAnnouncing ? .updatesFrequently : [])
    }

    private var displayText: String {
        if let announcement { return announcement }
        return sentence.isEmpty ? placeholder : sentence
    }

    private var textColor: Color {
        if isAnnouncing { return DSColor.textPrimary }
        return sentence.isEmpty ? DSColor.textPrimary.opacity(0.45) : DSColor.textPrimary
    }

    var sentence: String {
        outputs.joined(separator: separator)
    }
}

#Preview("Sentence Bar") {
    VStack(spacing: 16) {
        SentenceBarView(outputs: [])
        SentenceBarView(outputs: ["발화 목적", "한 마디 하기"], separator: " › ")
        SentenceBarView(outputs: [], announcement: "물 주세요")
    }
    .frame(height: 264)
    .background(DSColor.background)
}
