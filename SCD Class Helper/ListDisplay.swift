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
            VStack(alignment: .leading, spacing: 0) {
                Text(snapshot.listName)
                    .font(.system(size: min(geometry.size.height * 0.045, 42), weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, geometry.size.width * 0.055)
                    .padding(.top, geometry.size.height * 0.035)

                Spacer(minLength: geometry.size.height * 0.025)

                if let previous = snapshot.previous {
                    item(previous, prominence: .previous)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, geometry.size.width * 0.08)
                }

                if let current = snapshot.current {
                    item(current, prominence: .current)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: geometry.size.height * 0.22)
                        .padding(.horizontal, geometry.size.width * 0.06)
                }

                Spacer(minLength: geometry.size.height * 0.025)

                VStack(alignment: .leading, spacing: geometry.size.height * 0.025) {
                    ForEach(snapshot.upcoming) { upcoming in
                        item(upcoming, prominence: .upcoming)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, geometry.size.width * 0.075)
                .padding(.bottom, geometry.size.height * 0.04)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
        }
    }

    private enum Prominence {
        case previous, current, upcoming
    }

    private func item(_ item: ListDisplayItem, prominence: Prominence) -> some View {
        let isCurrent = prominence == .current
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
        .padding(.horizontal, isCurrent ? 30 : 24)
        .padding(.vertical, verticalPadding(for: prominence))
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
    }

    private func titleSize(for prominence: Prominence) -> CGFloat {
        switch prominence {
        case .previous: 30
        case .current: 76
        case .upcoming: 34
        }
    }

    private func verticalPadding(for prominence: Prominence) -> CGFloat {
        switch prominence {
        case .previous: 13
        case .current: 25
        case .upcoming: 18
        }
    }

    private func cornerRadius(for prominence: Prominence) -> CGFloat {
        prominence == .current ? 30 : 23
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

    var body: some View {
        ListDisplayView()
            .id(selectedItemID)
            .offset(y: dragOffset)
            .transition(.asymmetric(
                insertion: .move(edge: movingForward ? .bottom : .top),
                removal: .move(edge: movingForward ? .top : .bottom)
            ))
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
                        dragOffset = value.translation.height * 0.32
                    }
                    .onEnded { value in
                        guard abs(value.translation.height) > abs(value.translation.width),
                              abs(value.translation.height) >= 60 else {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                dragOffset = 0
                            }
                            return
                        }
                        movingForward = value.translation.height < 0
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                            move(by: movingForward ? 1 : -1)
                            dragOffset = 0
                        }
                    }
            )
            .accessibilityAction(.escape) { dismiss() }
            .accessibilityAction(named: LocalizedStringResource("Previous Item")) { move(by: -1) }
            .accessibilityAction(named: LocalizedStringResource("Next Item")) { move(by: 1) }
            .task(id: selectedItemID) { publishSelection() }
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

    private func publishSelection() {
        ListDisplayState.shared.show(
            listName: listName,
            items: items,
            selectedItemID: selectedItemID
        )
    }
}
#endif
