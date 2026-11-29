import SwiftUI

/// Whole-dance intensity bands, from the database's 0–100 scale.
nonisolated enum IntensityLevel: String, CaseIterable, Identifiable, Hashable {
    case low, medium, high, veryHigh

    var id: Self { self }

    var label: String {
        switch self {
        case .low: "Low (0–49)"
        case .medium: "Medium (50–59)"
        case .high: "High (60–75)"
        case .veryHigh: "Very High (76–100)"
        }
    }

    var range: ClosedRange<Int> {
        switch self {
        case .low: 0...49
        case .medium: 50...59
        case .high: 60...75
        case .veryHigh: 76...100
        }
    }
}

/// The extra criteria the Dances tab can narrow its results by.
nonisolated struct DanceFilter: Hashable {
    var type: String?
    var formation: String?
    var shape: String?
    var intensity: IntensityLevel?
    var bars: Int?

    /// The `shape` value that matches every "Longwise - N" set.
    static let anyLongwise = "Longwise"

    var isActive: Bool { type != nil || formation != nil || shape != nil || intensity != nil || bars != nil }
}

/// The values the filter menus offer, loaded once from the database.
nonisolated struct DanceFilterOptions {
    var types: [String] = []
    var formations: [String] = []
    var shapes: [String] = []
    var bars: [Int] = []
}

/// A toolbar menu with the shared filter icon, which fills in while a filter is applied.
struct FilterMenu<Content: View>: View {
    let isActive: Bool
    @ViewBuilder var content: Content

    var body: some View {
        Menu(.filter, systemImage: isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") {
            content
        }
    }
}

/// A submenu that shows its current choice, e.g. "Type: Reel".
struct FilterSubmenu<Value: Hashable, Content: View>: View {
    let title: String
    let selection: Binding<Value?>
    let valueLabel: (Value) -> String
    @ViewBuilder var content: Content

    var body: some View {
        Menu(selection.wrappedValue.map { "\(title): \(valueLabel($0))" } ?? title) {
            Picker(title, selection: selection) {
                Text(.anyTextValue).tag(Value?.none)
                content
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }
}
