import SwiftUI

nonisolated struct ListDisplayItem: Identifiable, Hashable {
    let id: String
    let title: String
    let details: String
    let compactDetails: String
    let kindLabel: String
    let symbolName: String
    let typeColor: DanceTypeColor?
    let isHeading: Bool

    enum DanceTypeColor: Hashable {
        case green, red, blue, purple, orange
    }

    init(
        id: String,
        title: String,
        details: String,
        compactDetails: String = "",
        kindLabel: String,
        symbolName: String,
        typeColor: DanceTypeColor?,
        isHeading: Bool = false
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.compactDetails = compactDetails
        self.kindLabel = kindLabel
        self.symbolName = symbolName
        self.typeColor = typeColor
        self.isHeading = isHeading
    }
}

nonisolated struct ListDisplaySnapshot: Equatable {
    let listName: String
    let items: [ListDisplayItem]
    let selectedItemID: String

    var selectedIndex: Int? {
        items.firstIndex { $0.id == selectedItemID }
    }

    var previous: ListDisplayItem? {
        guard let selectedIndex, selectedIndex > items.startIndex else { return nil }
        return items[items.index(before: selectedIndex)]
    }

    var current: ListDisplayItem? {
        selectedIndex.map { items[$0] }
    }

    func overviewItems(maximumCount: Int) -> [ListDisplayItem] {
        guard !items.isEmpty, let selectedIndex else { return [] }
        let count = min(max(1, maximumCount), items.count)
        let headingIndex = items[selectedIndex].isHeading
            ? selectedIndex
            : items[..<selectedIndex].lastIndex(where: \.isHeading)
        let nextHeadingIndex = items[(selectedIndex + 1)...].firstIndex(where: \.isHeading)
            ?? items.endIndex

        if let headingIndex {
            let section = Array(items[headingIndex..<nextHeadingIndex])
            guard section.count > count else { return section }
            let body = Array(section.dropFirst())
            let selectedBodyIndex = body.firstIndex { $0.id == selectedItemID } ?? 0
            let bodyCount = count - 1
            let bodyStart = min(
                max(0, selectedBodyIndex - bodyCount / 2),
                max(0, body.count - bodyCount)
            )
            return [section[0]] + body[bodyStart..<min(body.count, bodyStart + bodyCount)]
        }

        let sectionCount = nextHeadingIndex - items.startIndex
        let sectionMaximum = min(count, sectionCount)
        let desiredStart = selectedIndex - sectionMaximum / 2
        let start = min(max(0, desiredStart), nextHeadingIndex - sectionMaximum)
        return Array(items[start..<(start + sectionMaximum)])
    }

    var upcoming: [ListDisplayItem] {
        guard let selectedIndex else { return [] }
        let start = items.index(after: selectedIndex)
        return Array(items[start...].prefix(3))
    }

    func adjacentItemID(offset: Int) -> String? {
        guard let selectedIndex else { return nil }
        let adjacentIndex = selectedIndex + offset
        guard items.indices.contains(adjacentIndex) else { return nil }
        return items[adjacentIndex].id
    }
}

@MainActor
@Observable
final class ListDisplayState {
    static let shared = ListDisplayState()

    private(set) var snapshot: ListDisplaySnapshot?
    @ObservationIgnored private var selectionHandler: ((String) -> Void)?

    private init() {}

    func show(
        listName: String,
        items: [ListDisplayItem],
        selectedItemID: String?,
        onSelect: ((String) -> Void)? = nil
    ) {
        guard let selectedItemID, items.contains(where: { $0.id == selectedItemID }) else {
            snapshot = nil
            selectionHandler = onSelect
            return
        }
        snapshot = ListDisplaySnapshot(listName: listName, items: items, selectedItemID: selectedItemID)
        selectionHandler = onSelect
    }

    func select(itemID: String) {
        guard let snapshot,
              snapshot.items.contains(where: { $0.id == itemID }) else { return }
        self.snapshot = ListDisplaySnapshot(
            listName: snapshot.listName,
            items: snapshot.items,
            selectedItemID: itemID
        )
        selectionHandler?(itemID)
    }

    func clear() {
        snapshot = nil
        selectionHandler = nil
    }
}

extension DanceSummary {
    nonisolated var listDisplayColor: ListDisplayItem.DanceTypeColor? {
        switch kind {
        case .jig: .green
        case .reel, .other("Hornpipe"): .red
        case .strathspey: .blue
        case .medley: .purple
        case .other("Waltz"), .other("March"): .orange
        default: nil
        }
    }

    nonisolated var listDisplayDetails: String {
        let shape = shape.firstMatch(of: #/^L(\d+)$/#).map { "\($0.output.1)L" } ?? shape
        let values = [
            kind.fullName,
            bars > 0 ? "\(bars) bars" : "",
            shape,
            couples > 0 ? "\(couples) couples" : ""
        ]
        return values.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    nonisolated var listDisplayCompactDetails: String {
        formatCode
    }
}

extension ClassPlanItem {
    nonisolated var listDisplayItemID: String { "plan:\(itemKey)" }

    nonisolated var listDisplayItem: ListDisplayItem {
        if let dance = danceSummary {
            return ListDisplayItem(
                id: listDisplayItemID,
                title: dance.displayName,
                details: dance.listDisplayDetails,
                compactDetails: dance.listDisplayCompactDetails,
                kindLabel: kind == .extra ? kind.label : kind == .alternative ? kind.label : "",
                symbolName: kind == .extra || kind == .alternative ? kind.symbol : "",
                typeColor: dance.listDisplayColor
            )
        }
        return ListDisplayItem(
            id: listDisplayItemID,
            title: text,
            details: "",
            kindLabel: kind == .heading ? "" : kind.label,
            symbolName: kind == .heading ? "" : kind.symbol,
            typeColor: nil,
            isHeading: kind == .heading
        )
    }
}

extension DanceListItem {
    nonisolated var listDisplayItemID: String { "public:\(id)" }

    nonisolated var listDisplayItem: ListDisplayItem {
        if let dance = danceSummary {
            return ListDisplayItem(
                id: listDisplayItemID,
                title: dance.displayName,
                details: dance.listDisplayDetails,
                compactDetails: dance.listDisplayCompactDetails,
                kindLabel: kind.prefix.map { $0 == "Extra" ? "Extra" : "Alternative" } ?? "",
                symbolName: kind.prefix == nil ? "" : kind.symbol,
                typeColor: dance.listDisplayColor
            )
        }
        return ListDisplayItem(
            id: listDisplayItemID,
            title: title,
            details: "",
            kindLabel: kind == .heading ? "" : kind.label,
            symbolName: kind == .heading ? "" : kind.symbol,
            typeColor: nil,
            isHeading: kind == .heading
        )
    }
}

struct ListDisplayView: View {
    var sequenceProgress: CGFloat = 0
    @State private var state = ListDisplayState.shared
    @State private var session = ListPresentationSession.shared
    @State private var preferences = OverviewPresentationPreferences.shared
    @State private var focusedHeight: CGFloat = 0

    private var appearance: PresentationAppearance {
        session.appearance ?? preferences.presentationAppearance
    }

    var body: some View {
        Group {
            if let snapshot = state.snapshot {
                content(snapshot)
            } else {
                Color.black
            }
        }
        .ignoresSafeArea()
    }

    private func content(_ snapshot: ListDisplaySnapshot) -> some View {
        GeometryReader { geometry in
            let rowHeight = Self.rowHeight(for: geometry.size.height)
            let rowWidth = geometry.size.width * 0.88
            let stride = Self.rowStride(for: geometry.size.height)
            let selectedIndex = snapshot.selectedIndex ?? 0
            let rows = visibleRows(in: snapshot, selectedIndex: selectedIndex, progress: sequenceProgress)
            let centerY = geometry.size.height * 0.53

            ZStack(alignment: .topLeading) {
                Text(snapshot.listName)
                    .font(.system(size: min(geometry.size.height * 0.045, 42), weight: .medium))
                    .foregroundStyle(appearance.fontColor.color.opacity(0.72))
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, geometry.size.width * 0.055)
                    .padding(.top, geometry.size.height * 0.035)
                    .zIndex(2)

                ZStack {
                    ForEach(rows, id: \.item.id) { row in
                        let distance = CGFloat(row.index - selectedIndex) - sequenceProgress
                        let scale = scale(for: distance)
                        item(row.item, isCurrent: abs(distance) < 0.5, width: rowWidth, height: rowHeight, scale: scale)
                            .position(
                                x: geometry.size.width / 2,
                                y: centerY
                                    + verticalOffset(distance: distance, stride: stride)
                                    + focusedHeightAdjustment(distance: distance, rowHeight: rowHeight)
                            )
                            .zIndex(1 - Double(min(3, abs(distance))))
                    }
                    .onPreferenceChange(FocusedBillboardHeightKey.self) { focusedHeight = $0 }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PresentationBackgroundView(appearance: appearance) }
            .clipped()
        }
    }

    private func visibleRows(
        in snapshot: ListDisplaySnapshot,
        selectedIndex: Int,
        progress: CGFloat
    ) -> [DisplayRow] {
        snapshot.items.enumerated().compactMap { index, item in
            let distance = abs(CGFloat(index - selectedIndex) - progress)
            guard distance <= 4.5 else { return nil }
            return DisplayRow(item: item, index: index)
        }
    }

    private struct DisplayRow {
        let item: ListDisplayItem
        let index: Int
    }

    static func rowHeight(for screenHeight: CGFloat) -> CGFloat {
        min(260, max(190, screenHeight * 0.27))
    }

    static func rowStride(for screenHeight: CGFloat) -> CGFloat {
        rowHeight(for: screenHeight) * 0.9
    }

    private func scale(for distance: CGFloat) -> CGFloat {
        let absoluteDistance = abs(distance)
        if absoluteDistance <= 1 {
            return 1 - absoluteDistance * 0.5
        }
        return max(0.25, 0.5 - (absoluteDistance - 1) * 0.125)
    }

    private func verticalOffset(distance: CGFloat, stride: CGFloat) -> CGFloat {
        let direction: CGFloat = distance < 0 ? -1 : 1
        let absoluteDistance = abs(distance)
        guard absoluteDistance > 1 else { return distance * stride }
        let secondRowOffset = stride
        if absoluteDistance <= 2 {
            return direction * (secondRowOffset + (absoluteDistance - 1) * stride * 0.52)
        }
        let thirdRowOffset = secondRowOffset + stride * 0.52
        if absoluteDistance <= 3 {
            return direction * (thirdRowOffset + (absoluteDistance - 2) * stride * 0.4)
        }
        return direction * (thirdRowOffset + stride * 0.4 + (absoluteDistance - 3) * stride * 0.3)
    }

    private func focusedHeightAdjustment(distance: CGFloat, rowHeight: CGFloat) -> CGFloat {
        guard abs(distance) >= 0.5, focusedHeight > rowHeight else { return 0 }
        return (distance < 0 ? -1 : 1) * (focusedHeight - rowHeight) / 2
    }

    private func item(
        _ item: ListDisplayItem,
        isCurrent: Bool,
        width: CGFloat,
        height: CGFloat,
        scale: CGFloat
    ) -> some View {
        let prominence = min(1, scale)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                if !item.symbolName.isEmpty {
                    Image(systemName: item.symbolName)
                        .font(.system(size: 114, weight: isCurrent ? .bold : .semibold, design: .rounded))
                        .imageScale(.large)
                }
                Text(item.title)
                    .font(.system(
                        size: 114,
                        weight: item.isHeading ? .medium : (isCurrent ? .bold : .semibold),
                        design: .rounded
                    ))
                    .lineLimit(3)
                    .minimumScaleFactor(isCurrent ? 0.45 : 0.68)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !item.details.isEmpty {
                Text(item.details)
                    .font(.system(size: 32, weight: .regular, design: .rounded))
                    .foregroundStyle(appearance.fontColor.color.opacity(isCurrent ? 0.78 : 0.63))
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
            } else if !item.kindLabel.isEmpty {
                Text(item.kindLabel)
                    .font(.system(size: 27, weight: .regular, design: .rounded))
                    .foregroundStyle(appearance.fontColor.color.opacity(0.6))
            }
        }
        .padding(.leading, item.typeColor == nil ? 0 : (isCurrent ? 23 : 20))
        .padding(.horizontal, 30)
        .padding(.vertical, 18)
        .modifier(BillboardSize(width: width, height: height, flexibleHeight: isCurrent))
        .background {
            if isCurrent {
                GeometryReader { geometry in
                    Color.clear.preference(
                        key: FocusedBillboardHeightKey.self,
                        value: geometry.size.height
                    )
                }
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(isCurrent
                      ? AnyShapeStyle(appearance.tileColor.color.opacity(appearance.tileOpacity))
                      : AnyShapeStyle(appearance.tileColor.color.opacity(appearance.secondaryTileOpacity)))
                .overlay {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .stroke(
                            appearance.fontColor.color.opacity(isCurrent ? 0.22 : 0.1),
                            lineWidth: 1
                        )
                }
        }
        .overlay(alignment: .leading) {
            if let typeColor = item.typeColor {
                color(for: typeColor)
                    .frame(width: isCurrent ? 18 : 12)
                    .frame(maxHeight: .infinity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))

        .foregroundStyle(appearance.fontColor.color.opacity(0.45 + prominence * 0.55))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(for: item))
        .scaleEffect(scale)
    }

    private func color(for typeColor: ListDisplayItem.DanceTypeColor) -> Color {
        switch typeColor {
        case .green: .green
        case .red: .red
        case .blue: .blue
        case .purple: .purple
        case .orange: .orange
        }
    }

    private func accessibilityText(for item: ListDisplayItem) -> String {
        [item.kindLabel, item.title, item.details].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct PresentationBackgroundView: View {
    let appearance: PresentationAppearance

    var body: some View {
        ZStack {
            appearance.backgroundColor.color
            if let imageURL = appearance.backgroundImageURL {
                AsyncImage(url: imageURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    }
                }
                .id("\(imageURL.path)-\(appearance.backgroundImageRevision)")
                .opacity(appearance.backgroundImageOpacity)
                .transition(.opacity)
                Color.black.opacity(0.08)
            }
        }
        .clipped()
        .ignoresSafeArea()
    }
}

struct ListPresentationContentView: View {
    @State private var session = ListPresentationSession.shared

    var body: some View {
        switch session.mode {
        case .focused:
            ListDisplayView()
        case .overview:
            ListOverviewView()
        }
    }
}

private struct FocusedBillboardHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct BillboardSize: ViewModifier {
    let width: CGFloat
    let height: CGFloat
    let flexibleHeight: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if flexibleHeight {
            content.frame(
                minWidth: width,
                idealWidth: width,
                maxWidth: width,
                minHeight: height,
                alignment: .leading
            )
        } else {
            content.frame(width: width, height: height, alignment: .leading)
        }
    }
}

#if os(iOS)
struct ListPresentationOnDeviceView: View {
    let mode: PresentationMode
    let listName: String
    let items: [ListDisplayItem]
    @Binding var selectedItemID: String?

    var body: some View {
        switch mode {
        case .focused:
            ListDisplayPresentationView(
                listName: listName,
                items: items,
                selectedItemID: $selectedItemID
            )
        case .overview:
            ListOverviewPresentationView(
                listName: listName,
                items: items,
                selectedItemID: $selectedItemID
            )
        }
    }
}

struct ListDisplayPresentationView: View {
    let listName: String
    let items: [ListDisplayItem]
    @Binding var selectedItemID: String?
    @Environment(\.dismiss) private var dismiss
    @State private var dragProgress: CGFloat = 0
    @State private var movingForward = true
    @State private var isSettling = false
    @FocusState private var hasKeyboardFocus: Bool

    var body: some View {
        GeometryReader { geometry in
            ListDisplayView(sequenceProgress: dragProgress)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            guard !isSettling else { return }
                            let stride = ListDisplayView.rowStride(for: geometry.size.height)
                            dragProgress = min(1, max(-1, -value.translation.height / stride))
                        }
                        .onEnded { value in
                            guard !isSettling,
                                  abs(value.translation.height) > abs(value.translation.width),
                                  abs(value.translation.height) >= 60 else {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    dragProgress = 0
                                }
                                return
                            }
                            movingForward = value.translation.height < 0
                            settleSelection()
                        }
                )
                .accessibilityAction(named: LocalizedStringResource("Previous Item")) { move(by: -1) }
                .accessibilityAction(named: LocalizedStringResource("Next Item")) { move(by: 1) }
                .onKeyPress(.leftArrow) {
                    move(by: -1)
                    return .handled
                }
                .onKeyPress(.rightArrow) {
                    move(by: 1)
                    return .handled
                }
                .onKeyPress(.upArrow) {
                    move(by: -1)
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    move(by: 1)
                    return .handled
                }
                .temporaryDismissControl { dismiss() }
                .focusable()
                .focused($hasKeyboardFocus)
                .onAppear {
                    hasKeyboardFocus = true
                    publishSelection()
                }
                .task(id: selectedItemID) { publishSelection() }
        }
    }

    private func move(by offset: Int) {
        guard let selectedItemID else { return }
        let snapshot = ListDisplaySnapshot(
            listName: listName,
            items: items,
            selectedItemID: selectedItemID
        )
        guard let adjacentItemID = snapshot.adjacentItemID(offset: offset) else { return }
        self.selectedItemID = adjacentItemID
        publishSelection()
    }

    private func settleSelection() {
        let offset = movingForward ? 1 : -1
        guard canMove(by: offset) else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                dragProgress = 0
            }
            return
        }
        isSettling = true
        withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.82)) {
            dragProgress = movingForward ? 1 : -1
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(340))
            move(by: offset)
            let transaction = Transaction(animation: nil)
            withTransaction(transaction) {
                dragProgress = 0
            }
            isSettling = false
        }
    }

    private func canMove(by offset: Int) -> Bool {
        guard let selectedItemID else { return false }
        let snapshot = ListDisplaySnapshot(
            listName: listName,
            items: items,
            selectedItemID: selectedItemID
        )
        return snapshot.adjacentItemID(offset: offset) != nil
    }

    private func publishSelection() {
        ListDisplayState.shared.show(
            listName: listName,
            items: items,
            selectedItemID: selectedItemID,
            onSelect: { selectedItemID = $0 }
        )
    }
}

struct TemporaryDismissControl: ViewModifier {
    let onDismiss: () -> Void
    @State private var isVisible = false
    @State private var hideTask: Task<Void, Never>?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topTrailing) {
                if isVisible {
                    HStack(spacing: 0) {
                        Spacer()
                        Button(LocalizedStringResource("Done")) {
                            onDismiss()
                        }
                            .buttonStyle(.borderedProminent)
                            .tint(.accentColor)
                            .padding(.horizontal)
                            .padding(.vertical, 10)
                    }
                        .frame(maxWidth: .infinity)
                        .background(.regularMaterial)
                        .transition(.opacity)
                }
            }
            .simultaneousGesture(
                TapGesture().onEnded { showTemporarily() }
            )
            .onKeyPress(.escape) {
                onDismiss()
                return .handled
            }
            .accessibilityAction(.escape) { onDismiss() }
    }

    private func showTemporarily() {
        hideTask?.cancel()
        withAnimation(.easeInOut(duration: 0.18)) { isVisible = true }
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.18)) { isVisible = false }
        }
    }
}

extension View {
    func temporaryDismissControl(onDismiss: @escaping () -> Void) -> some View {
        modifier(TemporaryDismissControl(onDismiss: onDismiss))
    }
}
#endif
