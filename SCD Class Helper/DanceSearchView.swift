import SwiftUI
import SwiftData

struct DanceSearchView: View {
    @Environment(DatabaseUpdater.self) private var updater
    @State private var text = ""
    @State private var filter = DanceFilter()
    @State private var options = DanceFilterOptions()
    @State private var results: [DanceSummary] = []
    @State private var errorMessage: String?
    @State private var totalDanceCount = 0
    @State private var selection: DanceSummary?
    @State private var detailPage: DanceDetailView.Page?
    @Query(filter: #Predicate<BookCollection> { $0.isActive }) private var activeCollections: [BookCollection]
    @AppStorage("onlyMyBooks") private var onlyMyBooks = false
    @AppStorage(BookTracking.key) private var trackBooks = true
    @AppStorage("last.dances.dance") private var lastDanceID = 0

    var body: some View {
        Group {
            if updater.isReady {
                NavigationSplitView {
                    sidebar
                        .wideListColumn()
                } detail: {
                    if let selection {
                        NavigationStack {
                            DanceDetailView(summary: selection, page: $detailPage, siblings: results, onSelect: { self.selection = $0 })
                        }
                    } else {
                        ContentUnavailableView(.selectADance, systemImage: "figure.dance")
                    }
                }
            } else {
                DatabaseReadinessView()
            }
        }
        .onChange(of: selection) { lastDanceID = selection?.id ?? 0 }
        .task(id: updater.isReady) {
            guard updater.isReady, selection == nil, lastDanceID != 0 else { return }
            selection = try? await DanceDatabase.shared.danceSummary(id: lastDanceID)
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            } else if results.isEmpty {
                Text(.noDancesFound).foregroundStyle(.secondary)
            }
            ForEach(results) { dance in
                NavigationLink(value: dance) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(dance.displayName).font(.headline)
                        Text(subtitle(for: dance)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .danceTypeStripe(dance)
                }
                .selectionHighlight(selection == dance)
            }
        }
        .navigationTitle(.dances)
        .navigationSubtitle(countSubtitle)
        .searchable(text: $text, prompt: .danceName)
        .toolbar {
            if trackBooks {
                ToolbarItem {
                    Toggle(.myBooksOnly, systemImage: "books.vertical", isOn: $onlyMyBooks)
                }
            }
            ToolbarItem {
                FilterMenu(isActive: filter.isActive) {
                    FilterSubmenu(title: "Type", selection: $filter.type, valueLabel: { $0 }) {
                        ForEach(options.types, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    FilterSubmenu(title: "Formation", selection: $filter.formation, valueLabel: { $0 }) {
                        ForEach(options.formations, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    FilterSubmenu(title: "Set Type", selection: $filter.shape, valueLabel: { $0 }) {
                        ForEach(options.shapes, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    FilterSubmenu(title: "Intensity", selection: $filter.intensity, valueLabel: { $0.label }) {
                        ForEach(IntensityLevel.allCases) { Text($0.label).tag(Optional($0)) }
                    }
                    FilterSubmenu(title: "Bars", selection: $filter.bars, valueLabel: { String($0) }) {
                        ForEach(options.bars, id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }
                    if filter.isActive {
                        Divider()
                        Button(.clearFilters, systemImage: "xmark.circle") { filter = DanceFilter() }
                    }
                }
            }
        }
        .task(id: updater.isReady) {
            guard updater.isReady else { return }
            options = (try? await DanceDatabase.shared.filterOptions()) ?? DanceFilterOptions()
            totalDanceCount = (try? await DanceDatabase.shared.danceCount()) ?? 0
        }
        .task(id: SearchKey(text: text, filter: filter, publicationIDs: publicationFilter, isDatabaseReady: updater.isReady)) {
            // Debounce typing; the task is cancelled when the key changes.
            guard updater.isReady else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            do {
                results = try await DanceDatabase.shared.search(text: text, filter: filter, publicationIDs: publicationFilter)
                errorMessage = nil
                Telemetry.shared.event("search.dances", attributes: ["search.result_count": results.count, "search.has_text": !text.isEmpty])
            } catch {
                Telemetry.shared.error("search.dances.failed", error)
                errorMessage = error.localizedDescription
            }
        }
    }

    private var publicationFilter: [Int]? {
        trackBooks && onlyMyBooks ? activeCollections.first.map { $0.publicationIDs.sorted() } ?? [] : nil
    }

    private var countSubtitle: String {
        DanceSearchCount.subtitle(
            resultCount: results.count,
            totalCount: totalDanceCount,
            isBookFiltered: publicationFilter != nil
        )
    }

    private struct SearchKey: Hashable {
        let text: String
        let filter: DanceFilter
        let publicationIDs: [Int]?
        let isDatabaseReady: Bool
    }

    nonisolated enum DanceSearchCount {
        static func subtitle(resultCount: Int, totalCount: Int, isBookFiltered: Bool) -> String {
            let count = resultCount.formatted()
            return isBookFiltered
                ? "\(count) (out of \(totalCount.formatted())) dances"
                : "\(count) dances"
        }
    }

    private func subtitle(for dance: DanceSummary) -> String {
        let format = dance.bars > 0 ? "\(dance.shape.isEmpty ? "" : dance.shape + " ")\(dance.bars)" : dance.shape
        return [dance.type, format, dance.devisor].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
