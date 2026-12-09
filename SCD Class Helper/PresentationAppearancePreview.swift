import SwiftUI

struct PresentationAppearancePreview: View {
    let appearance: PresentationAppearance
    let mode: PresentationMode
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let baseHeight: CGFloat = horizontalSizeClass == .regular ? 190 : 126
        let height = switch appearance.rowSize {
        case .compact: baseHeight - 20
        case .standard: baseHeight
        case .large: baseHeight + 28
        case .extraLarge: baseHeight + 56
        }

        ZStack {
            appearance.backgroundColor.color
            if let imageURL = appearance.backgroundImageURL {
                AsyncImage(url: imageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    }
                }
                .opacity(appearance.backgroundImageOpacity)
                Color.black.opacity(0.08)
            }
            VStack(spacing: 0) {
                Text("The List Title")
                    .font(.system(
                        size: horizontalSizeClass == .regular ? 21 : 14,
                        weight: .medium,
                        design: .rounded
                    ))
                    .foregroundStyle(appearance.fontColor.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .frame(height: horizontalSizeClass == .regular ? 38 : 28)
                    .background(appearance.tileColor.color.opacity(appearance.tileOpacity))

                VStack(spacing: spacing) {
                    previewRow(title: "The Next Item", isSelected: false)
                    previewRow(title: "The Current Dance", isSelected: true)
                }
                .padding(12)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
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
        .frame(maxWidth: .infinity, minHeight: rowHeight(isSelected: isSelected))
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    appearance.tileColor.color.opacity(
                        isSelected ? appearance.tileOpacity : appearance.secondaryTileOpacity
                    )
                )
        }
        .opacity(isSelected ? 1 : 0.82)
    }

    private var spacing: CGFloat {
        switch appearance.rowSize {
        case .compact: 5
        case .standard: 8
        case .large: 11
        case .extraLarge: 14
        }
    }

    private func rowHeight(isSelected: Bool) -> CGFloat {
        let base: CGFloat
        switch appearance.rowSize {
        case .compact: base = 25
        case .standard: base = 34
        case .large: base = 43
        case .extraLarge: base = 52
        }
        return isSelected ? base + 8 : base
    }
}
