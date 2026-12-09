import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ListOverviewView: View {
    var verticalOffset: CGFloat = 0
    @State private var state = ListDisplayState.shared
    @State private var preferences = OverviewPresentationPreferences.shared
    @State private var session = ListPresentationSession.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var appearance: PresentationAppearance {
        session.appearance ?? preferences.presentationAppearance
    }

    var body: some View {
        GeometryReader { geometry in
            if let snapshot = state.snapshot {
                content(snapshot, size: geometry.size)
            } else {
                appearance.backgroundColor.color
                    .ignoresSafeArea()
            }
        }
    }

    @ViewBuilder
    private func content(_ snapshot: ListDisplaySnapshot, size: CGSize) -> some View {
        let horizontalInset = min(max(size.width * 0.075, 32), 120)
        let headerHeight = min(max(size.height * 0.1, 72), 112)
        let rowAreaHeight = max(180, size.height - headerHeight - 72)
        let preferredRowHeight = appearance.rowSize.preferredRowHeight(for: rowAreaHeight)
            * (dynamicTypeSize.isAccessibilitySize ? 1.35 : 1)
        let slot = preferredRowHeight + 16
        let slots = (rowAreaHeight + 16) / slot
        // Show a clipped partial tile rather than leaving blank space below the last full one.
        let wholeSlots = slots.rounded(.down)
        let visibleCount = max(1, Int(slots - wholeSlots > 0.2 ? wholeSlots + 1 : wholeSlots))
        let visibleItems = snapshot.overviewItems(maximumCount: visibleCount)
        let rowHeight = preferredRowHeight

        ZStack {
            PresentationBackgroundView(appearance: appearance)

            VStack(alignment: .leading, spacing: 0) {
                Text(headerTitle(for: snapshot))
                    .font(.system(size: min(max(size.height * 0.04, 28), 42), weight: .medium, design: .rounded))
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(appearance.fontColor.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: headerHeight, alignment: .leading)
                    .padding(.horizontal, horizontalInset)
                    .background(appearance.tileColor.color.opacity(appearance.tileOpacity))

                VStack(spacing: 16) {
                    ForEach(visibleItems) { item in
                        Button {
                            state.select(itemID: item.id)
                        } label: {
                            itemRow(
                                item,
                                isSelected: item.id == snapshot.selectedItemID,
                                rowHeight: rowHeight,
                                isLandscape: size.width > size.height
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 24)
                .padding(.bottom, 36)
                .padding(.horizontal, horizontalInset)
                .frame(maxHeight: .infinity, alignment: .top)
                .clipped()
                .offset(y: verticalOffset)
                .animation(.interactiveSpring(response: 0.3, dampingFraction: 0.82), value: snapshot.selectedItemID)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .foregroundStyle(appearance.fontColor.color)
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
    }

    private func headerTitle(for snapshot: ListDisplaySnapshot) -> String {
        guard let heading = snapshot.overviewHeading, !heading.title.isEmpty else {
            return snapshot.listName
        }
        return "\(snapshot.listName): \(heading.title)"
    }

    private func itemRow(
        _ item: ListDisplayItem,
        isSelected: Bool,
        rowHeight: CGFloat,
        isLandscape: Bool
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            if !item.symbolName.isEmpty {
                Image(systemName: item.symbolName)
                    .font(.system(size: max(24, min(rowHeight * 0.34, 42)), weight: isSelected ? .bold : .semibold))
                    .frame(minWidth: 38, alignment: .center)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .font(.system(
                        size: max(26, min(rowHeight * 0.33, 48)),
                        weight: item.isHeading ? .medium : (isSelected ? .bold : .semibold),
                        design: .rounded
                    ))
                    .lineLimit(isLandscape ? 1 : 2)
                    .minimumScaleFactor(isLandscape ? 0.35 : 0.55)
                    .fixedSize(horizontal: false, vertical: true)
                if !item.details.isEmpty && !(isLandscape && !item.compactDetails.isEmpty) {
                    Text(item.details)
                        .font(.system(size: max(16, min(rowHeight * 0.18, 25)), weight: .regular, design: .rounded))
                        .minimumScaleFactor(0.7)
                        .opacity(0.72)
                } else if !item.kindLabel.isEmpty {
                    Text(LocalizedStringResource(stringLiteral: item.kindLabel))
                        .font(.system(size: max(15, min(rowHeight * 0.17, 23)), weight: .regular, design: .rounded))
                        .opacity(0.68)
                }
            }
            Spacer(minLength: 0)
            if isLandscape, !item.compactDetails.isEmpty {
                Text(item.compactDetails)
                    .font(.system(
                        size: max(28, min(rowHeight * 0.52, 64)),
                        weight: .semibold,
                        design: .rounded
                    ))
                    .multilineTextAlignment(.trailing)
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                    .lineSpacing(-2)
                    .frame(
                        width: max(180, min(rowHeight * 2.35, 360)),
                        alignment: .trailing
                    )
                    .opacity(0.88)
            }
        }
        .padding(.horizontal, max(22, min(rowHeight * 0.22, 32)))
        .padding(.vertical, max(12, min(rowHeight * 0.1, 20)))
        .frame(maxWidth: .infinity, minHeight: rowHeight, maxHeight: rowHeight, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    appearance.tileColor.color.opacity(
                        isSelected ? appearance.tileOpacity : appearance.secondaryTileOpacity
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(
                            appearance.fontColor.color.opacity(isSelected ? 0.78 : 0.1),
                            lineWidth: isSelected ? 2.5 : 1
                        )
                }
        }
        .overlay(alignment: .leading) {
            if let typeColor = item.typeColor {
                color(for: typeColor)
                    .frame(width: isSelected ? 14 : 10)
                    .frame(maxHeight: .infinity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(for: item))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        [item.kindLabel, item.title, item.details]
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

#if os(iOS)
struct ListOverviewPresentationView: View {
    let listName: String
    let items: [ListDisplayItem]
    @Binding var selectedItemID: String?
    @Environment(\.dismiss) private var dismiss
    @State private var dragOffset: CGFloat = 0
    @State private var isSettling = false
    @FocusState private var hasKeyboardFocus: Bool

    var body: some View {
        ListOverviewView(verticalOffset: dragOffset)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        guard !isSettling else { return }
                        dragOffset = min(110, max(-110, value.translation.height))
                    }
                    .onEnded { value in
                        guard !isSettling else { return }
                        guard abs(value.translation.height) > abs(value.translation.width),
                              abs(value.translation.height) >= 48 else {
                            resetDrag()
                            return
                        }
                        settleSelection(by: value.translation.height < 0 ? 1 : -1)
                    }
            )
            .temporaryDismissControl { dismiss() }
            .accessibilityAction(named: LocalizedStringResource("Previous Item")) { move(by: -1) }
            .accessibilityAction(named: LocalizedStringResource("Next Item")) { move(by: 1) }
            .onKeyPress(.upArrow) {
                move(by: -1)
                return .handled
            }
            .onKeyPress(.downArrow) {
                move(by: 1)
                return .handled
            }
            .onKeyPress(.leftArrow) {
                move(by: -1)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                move(by: 1)
                return .handled
            }
            .onKeyPress(.leftArrow) {
                move(by: -1)
                return .handled
            }
            .onKeyPress(.rightArrow) {
                move(by: 1)
                return .handled
            }
            .focusable()
            .focused($hasKeyboardFocus)
            .onAppear {
                hasKeyboardFocus = true
                publishSelection()
            }
            .task(id: selectedItemID) { publishSelection() }
    }

    private func settleSelection(by offset: Int) {
        guard canMove(by: offset) else {
            resetDrag()
            return
        }
        isSettling = true
        withAnimation(.interactiveSpring(response: 0.24, dampingFraction: 0.82)) {
            dragOffset = offset > 0 ? -110 : 110
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            move(by: offset)
            let transaction = Transaction(animation: nil)
            withTransaction(transaction) { dragOffset = 0 }
            isSettling = false
        }
    }

    private func resetDrag() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            dragOffset = 0
        }
    }

    private func move(by offset: Int) {
        guard let adjacent = adjacentItemID(offset: offset) else { return }
        selectedItemID = adjacent
        publishSelection()
    }

    private func canMove(by offset: Int) -> Bool {
        adjacentItemID(offset: offset) != nil
    }

    private func adjacentItemID(offset: Int) -> String? {
        guard let selectedItemID else { return nil }
        return ListDisplaySnapshot(
            listName: listName,
            items: items,
            selectedItemID: selectedItemID
        ).adjacentItemID(offset: offset)
    }

    private func publishSelection() {
        let selected = selectedItemID
            ?? items.first?.id
        if selectedItemID == nil { selectedItemID = selected }
        ListDisplayState.shared.show(
            listName: listName,
            items: items,
            selectedItemID: selected,
            onSelect: { selectedItemID = $0 }
        )
    }
}
#endif

#if os(macOS)
struct ListPresentationWindowView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var state = ListDisplayState.shared
    @State private var wheelMonitor = OverviewWheelMonitor()
    @FocusState private var hasKeyboardFocus: Bool

    var body: some View {
        ListPresentationContentView()
            .background {
                OverviewWindowReader { wheelMonitor.window = $0 }
            }
            .onKeyPress(.upArrow) {
                move(by: -1)
                return .handled
            }
            .onKeyPress(.downArrow) {
                move(by: 1)
                return .handled
            }
            .onKeyPress(.escape) {
                dismiss()
                return .handled
            }
            .accessibilityAction(named: LocalizedStringResource("Previous Item")) { move(by: -1) }
            .accessibilityAction(named: LocalizedStringResource("Next Item")) { move(by: 1) }
            .focusable()
            .focused($hasKeyboardFocus)
            .onAppear {
                hasKeyboardFocus = true
                wheelMonitor.start { offset in move(by: offset) }
            }
            .onDisappear {
                wheelMonitor.stop()
                if ListPresentationSession.shared.destination == .window {
                    ListPresentationSession.shared.stop()
                }
            }
    }

    private func move(by offset: Int) {
        guard let snapshot = state.snapshot,
              let itemID = snapshot.adjacentItemID(offset: offset) else { return }
        state.select(itemID: itemID)
    }
}

@MainActor
private final class OverviewWheelMonitor {
    weak var window: NSWindow?
    private var monitor: Any?
    private var accumulatedDelta: CGFloat = 0
    private var lastStepTime: TimeInterval = 0
    private var steppedThisGesture = false

    func start(onStep: @escaping @MainActor (Int) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self,
                  event.window === window,
                  window?.isKeyWindow == true,
                  abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX) else {
                return event
            }

            if event.phase.contains(.began) ||
                (!event.phase.isEmpty && event.phase.contains(.ended)) ||
                (event.phase.isEmpty && event.timestamp - lastStepTime > 0.35) {
                accumulatedDelta = 0
                steppedThisGesture = false
            }
            if !event.momentumPhase.isEmpty || steppedThisGesture { return event }
            accumulatedDelta += event.scrollingDeltaY
            guard abs(accumulatedDelta) >= 28 else { return event }

            onStep(accumulatedDelta > 0 ? -1 : 1)
            accumulatedDelta = 0
            lastStepTime = event.timestamp
            steppedThisGesture = true
            return nil
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        accumulatedDelta = 0
        steppedThisGesture = false
    }
}

private struct OverviewWindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> OverviewWindowReadingView {
        OverviewWindowReadingView(onWindow: onWindow)
    }

    func updateNSView(_ view: OverviewWindowReadingView, context: Context) {
        view.onWindow = onWindow
        onWindow(view.window)
    }
}

private final class OverviewWindowReadingView: NSView {
    var onWindow: (NSWindow?) -> Void

    init(onWindow: @escaping (NSWindow?) -> Void) {
        self.onWindow = onWindow
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindow(window)
    }
}
#endif
