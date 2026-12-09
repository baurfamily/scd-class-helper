import SwiftUI

struct PresentationAppearancePreview: View {
    let appearance: PresentationAppearance
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let height: CGFloat = horizontalSizeClass == .regular ? 190 : 118

        ZStack {
            PresentationBackgroundView(appearance: appearance)
            VStack(spacing: 8) {
                previewRow(title: "The List Title", isSelected: false)
                previewRow(title: "The Current Dance", isSelected: true)
                previewRow(title: "The Next Item", isSelected: false)
            }
            .padding(16)
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.separator, lineWidth: 0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LocalizedStringResource("Presentation appearance preview"))
    }

    private func previewRow(title: LocalizedStringKey, isSelected: Bool) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color.green)
                .frame(width: isSelected ? 10 : 7)
            Text(title)
                .font(.system(
                    size: horizontalSizeClass == .regular ? 22 : 15,
                    weight: isSelected ? .semibold : .regular,
                    design: .rounded
                ))
                .foregroundStyle(appearance.fontColor.color)
                .lineLimit(1)
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "figure.dance")
                    .foregroundStyle(appearance.fontColor.color)
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: isSelected ? 42 : 30)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    appearance.tileColor.color.opacity(
                        isSelected ? appearance.tileOpacity : appearance.tileOpacity * 0.36
                    )
                )
        }
        .opacity(isSelected ? 1 : 0.82)
    }
}
