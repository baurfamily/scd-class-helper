import SwiftUI

nonisolated struct ListDisplayItem: Identifiable, Hashable {
    let id: String
    let title: String
    let details: String
    let kindLabel: String
    let symbolName: String
    let typeColor: DanceTypeColor?

    enum DanceTypeColor: Hashable {
        case green, red, blue, purple, orange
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

    private init() {}

    func show(listName: String, items: [ListDisplayItem], selectedItemID: String?) {
        guard let selectedItemID, items.contains(where: { $0.id == selectedItemID }) else {
            snapshot = nil
            return
        }
        snapshot = ListDisplaySnapshot(listName: listName, items: items, selectedItemID: selectedItemID)
    }

    func clear() {
        snapshot = nil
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
}

extension ClassPlanItem {
    nonisolated var listDisplayItemID: String { "plan:\(itemKey)" }

    nonisolated var listDisplayItem: ListDisplayItem {
        if let dance = danceSummary {
            return ListDisplayItem(
                id: listDisplayItemID,
                title: dance.displayName,
                details: dance.listDisplayDetails,
                kindLabel: kind == .extra ? kind.label : kind == .alternative ? kind.label : "",
                symbolName: kind == .extra || kind == .alternative ? kind.symbol : "",
                typeColor: dance.listDisplayColor
            )
        }
        return ListDisplayItem(
            id: listDisplayItemID,
            title: text,
            details: "",
            kindLabel: kind.label,
            symbolName: kind.symbol,
            typeColor: nil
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
                kindLabel: kind.prefix.map { $0 == "Extra" ? "Extra" : "Alternative" } ?? "",
                symbolName: kind.prefix == nil ? "" : kind.symbol,
                typeColor: dance.listDisplayColor
            )
        }
        return ListDisplayItem(
            id: listDisplayItemID,
            title: title,
            details: "",
            kindLabel: kind.label,
            symbolName: kind.symbol,
            typeColor: nil
        )
    }
}

struct ListDisplayView: View {
    var sequenceOffset: CGFloat = 0
    @State private var state = ListDisplayState.shared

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
            let rows = visibleRows(in: snapshot)
            let currentIndex = rows.firstIndex { row in row.prominence == .current } ?? 0
            let precedingHeight = rows[..<currentIndex].reduce(CGFloat.zero) {
                $0 + displayHeight(for: $1.prominence, rowHeight: rowHeight) + 16
            }
            let startY = geometry.size.height / 2 - rowHeight / 2 - precedingHeight

            ZStack(alignment: .topLeading) {
                Text(snapshot.listName)
                    .font(.system(size: min(geometry.size.height * 0.045, 42), weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, geometry.size.width * 0.055)
                    .padding(.top, geometry.size.height * 0.035)
                    .zIndex(2)

                VStack(alignment: .leading, spacing: 16) {
                    ForEach(rows, id: \.item.id) { row in
                        item(row.item, prominence: row.prominence, width: rowWidth, height: rowHeight)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .offset(y: startY + sequenceOffset)
                .animation(.spring(response: 0.3, dampingFraction: 0.82), value: sequenceOffset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .clipped()
        }
    }

    private enum Prominence: Equatable {
        case previous, current, upcoming
    }

    private func visibleRows(in snapshot: ListDisplaySnapshot) -> [DisplayRow] {
        let previous = snapshot.previous.map { DisplayRow(item: $0, prominence: .previous) }
        let current = snapshot.current.map { DisplayRow(item: $0, prominence: .current) }
        let upcoming = snapshot.upcoming.map { DisplayRow(item: $0, prominence: .upcoming) }
        return (previous.map { [$0] } ?? []) + (current.map { [$0] } ?? []) + upcoming
    }

    private struct DisplayRow {
        let item: ListDisplayItem
        let prominence: Prominence
    }

    static func rowHeight(for screenHeight: CGFloat) -> CGFloat {
        min(230, max(176, screenHeight * 0.24))
    }

    static func rowStride(for screenHeight: CGFloat) -> CGFloat {
        rowHeight(for: screenHeight) * 0.75 + 16
    }

    private func displayHeight(for prominence: Prominence, rowHeight: CGFloat) -> CGFloat {
        prominence == .current ? rowHeight : rowHeight * 0.5
    }

    private func item(_ item: ListDisplayItem, prominence: Prominence, width: CGFloat, height: CGFloat) -> some View {
        let isCurrent = prominence == .current
        let scale = isCurrent ? 1.0 : 0.5
        return VStack(alignment: .leading, spacing: isCurrent ? 9 : 5) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                if !item.symbolName.isEmpty {
                    Image(systemName: item.symbolName)
                }
                Text(item.title)
                    .font(.system(size: titleSize(for: prominence), weight: isCurrent ? .bold : .semibold, design: .rounded))
                    .lineLimit(isCurrent ? 3 : 2)
                    .minimumScaleFactor(0.68)
            }
            if !item.details.isEmpty {
                Text(item.details)
                    .font(.system(size: isCurrent ? 32 : 20, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(isCurrent ? 0.78 : 0.63))
                    .lineLimit(isCurrent ? 3 : 2)
                    .minimumScaleFactor(0.7)
            } else if !item.kindLabel.isEmpty {
                Text(item.kindLabel)
                    .font(.system(size: isCurrent ? 27 : 18, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.leading, item.typeColor == nil ? 0 : (isCurrent ? 23 : 20))
        .background(alignment: .leading) {
            if let typeColor = item.typeColor {
                color(for: typeColor)
                    .frame(width: isCurrent ? 9 : 6)
                    .frame(maxHeight: .infinity)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 30)
        .padding(.vertical, verticalPadding(for: prominence))
        .frame(width: width, height: height, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: cornerRadius(for: prominence), style: .continuous)
                .fill(.regularMaterial.opacity(materialOpacity(for: prominence)))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius(for: prominence), style: .continuous)
                        .stroke(.white.opacity(isCurrent ? 0.17 : 0.1), lineWidth: 1)
                }
        }
        .foregroundStyle(.white.opacity(opacity(for: prominence)))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(for: item))
        .scaleEffect(scale)
        .frame(width: width, height: height * scale, alignment: .center)
    }

    private func titleSize(for prominence: Prominence) -> CGFloat {
        switch prominence {
        case .previous: 30
        case .current: 114
        case .upcoming: 34
        }
    }

    private func verticalPadding(for prominence: Prominence) -> CGFloat {
        switch prominence {
        case .previous: 13
        case .current: 18
        case .upcoming: 18
        }
    }

    private func cornerRadius(for prominence: Prominence) -> CGFloat {
        26
    }

    private func materialOpacity(for prominence: Prominence) -> Double {
        prominence == .current ? 0.24 : 0.16
    }

    private func opacity(for prominence: Prominence) -> Double {
        switch prominence {
        case .previous: 0.43
        case .current: 1
        case .upcoming: 0.8
        }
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

#if os(iOS)
struct ListDisplayPresentationView: View {
    let listName: String
    let items: [ListDisplayItem]
    @Binding var selectedItemID: String?
    @Environment(\.dismiss) private var dismiss
    @State private var dragOffset: CGFloat = 0
    @State private var movingForward = true
    @State private var isSettling = false

    var body: some View {
        GeometryReader { geometry in
            ListDisplayView(sequenceOffset: dragOffset)
                .overlay(alignment: .topTrailing) {
                    Button(LocalizedStringResource("Done")) { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(.white.opacity(0.18))
                        .foregroundStyle(.white)
                        .padding()
                }
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { value in
                            guard !isSettling else { return }
                            let stride = ListDisplayView.rowStride(for: geometry.size.height)
                            dragOffset = min(stride, max(-stride, value.translation.height))
                        }
                        .onEnded { value in
                            guard !isSettling,
                                  abs(value.translation.height) > abs(value.translation.width),
                                  abs(value.translation.height) >= 60 else {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                    dragOffset = 0
                                }
                                return
                            }
                            movingForward = value.translation.height < 0
                            settleSelection(in: geometry.size)
                        }
                )
                .accessibilityAction(.escape) { dismiss() }
                .accessibilityAction(named: LocalizedStringResource("Previous Item")) { move(by: -1) }
                .accessibilityAction(named: LocalizedStringResource("Next Item")) { move(by: 1) }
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

    private func settleSelection(in size: CGSize) {
        let offset = movingForward ? 1 : -1
        guard canMove(by: offset) else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                dragOffset = 0
            }
            return
        }
        isSettling = true
        let stride = ListDisplayView.rowStride(for: size.height)
        withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.82)) {
            dragOffset = movingForward ? -stride : stride
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(340))
            move(by: offset)
            var transaction = Transaction(animation: nil)
            withTransaction(transaction) {
                dragOffset = 0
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
            selectedItemID: selectedItemID
        )
    }
}
#endif
