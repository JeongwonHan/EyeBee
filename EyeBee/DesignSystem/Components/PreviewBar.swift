import SwiftUI

struct PreviewBar: View {
    let text: String

    var body: some View {
        HStack {
            Text(text.isEmpty ? " " : text)
                .font(DSFont.preview())
                .foregroundStyle(DSColor.textPrimary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, DSSpacing.screenPadding)
        .padding(.vertical, 12)
        .frame(minHeight: 56)
        .background(DSColor.cardDefault)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
        .padding(.horizontal, DSSpacing.screenPadding)
    }
}

#Preview("PreviewBar") {
    VStack(spacing: 16) {
        PreviewBar(text: "")
        PreviewBar(text: "불편해요 > 머리")
        PreviewBar(text: "배고파요 > 밥 > 죽이 먹고 싶어요")
    }
    .padding(.vertical)
    .background(DSColor.background)
}
