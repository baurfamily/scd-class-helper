import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#endif

nonisolated struct ListPresentationStart: Equatable {
    let mode: PresentationMode
    let destination: PresentationDestination
}

struct ListPresentationConfigurationView: View {
    let listName: String
    let listKey: String
    let onStart: (ListPresentationStart) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var presentationSession = ListPresentationSession.shared
    @State private var externalDisplay = ExternalDisplayManager.shared
    @State private var configuration: ListPresentationConfiguration
    @State private var showingImageImporter = false
    @State private var appearanceError: PresentationConfigurationError?
    @State private var imageRevision = 0

    private let store = ListPresentationConfigurationStore.shared
    private let appDefaults = OverviewPresentationPreferences.shared

    init(
        listName: String,
        listKey: String,
        onStart: @escaping (ListPresentationStart) -> Void
    ) {
        self.listName = listName
        self.listKey = listKey
        self.onStart = onStart
        let destination: PresentationDestination
        #if os(macOS)
        destination = .window
        #else
        destination = .thisDevice
        #endif
        var initialConfiguration = ListPresentationConfigurationStore.shared.configuration(
            for: listKey,
            destination: destination
        )
        if ListPresentationSession.shared.isActive(for: listKey),
           let activeDestination = ListPresentationSession.shared.destination {
            initialConfiguration.destination = activeDestination
        }
        _configuration = State(initialValue: initialConfiguration)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(
                        LocalizedStringResource("Presentation Mode"),
                        selection: $configuration.mode
                    ) {
                        ForEach(PresentationMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(LocalizedStringResource("Layout"))
                }

                destinationSection

                if configuration.mode == .overview {
                    Section {
                        Picker(
                            LocalizedStringResource("Row Size"),
                            selection: $configuration.rowSize
                        ) {
                            ForEach(OverviewRowSize.allCases) { size in
                                Text(size.label).tag(size)
                            }
                        }
                    } header: {
                        Text(LocalizedStringResource("List View"))
                    } footer: {
                        Text(LocalizedStringResource("Standard targets about four or five items. The presentation screen chooses the exact count for readability."))
                    }
                }

                Section {
                    ColorPicker(
                        LocalizedStringResource("Background Color"),
                        selection: Binding(
                            get: { configuration.backgroundColor.color },
                            set: { updateBackgroundColor($0) }
                        ),
                        supportsOpacity: false
                    )
                    ColorPicker(
                        LocalizedStringResource("Font Color"),
                        selection: Binding(
                            get: { configuration.fontColor.color },
                            set: { updateFontColor($0) }
                        ),
                        supportsOpacity: false
                    )
                } header: {
                    Text(LocalizedStringResource("Colors"))
                }

                Section {
                    if let imageURL = resolvedAppearance.backgroundImageURL {
                        AsyncImage(url: imageURL) { phase in
                            if let image = phase.image {
                                image
                                    .resizable()
                                    .scaledToFill()
                            } else if phase.error != nil {
                                ContentUnavailableView(
                                    LocalizedStringResource("Image Unavailable"),
                                    systemImage: "photo"
                                )
                            } else {
                                ProgressView()
                            }
                        }
                        .id("\(imageURL.path)-\(imageRevision)")
                        .frame(height: 160)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    Button(LocalizedStringResource("Choose List Image"), systemImage: "photo.badge.plus") {
                        showingImageImporter = true
                    }
                    if configuration.imageSource != .none {
                        Button(LocalizedStringResource("Remove List Image"), systemImage: "trash", role: .destructive) {
                            if configuration.imageSource == .custom {
                                try? store.removeBackgroundImage(for: listKey)
                            }
                            configuration.imageSource = .none
                            imageRevision += 1
                        }
                    }
                    Button(LocalizedStringResource("Use App Default Image"), systemImage: "arrow.counterclockwise") {
                        configuration.imageSource = appDefaults.backgroundImageURL == nil ? .none : .appDefault
                        imageRevision += 1
                    }
                    .disabled(configuration.imageSource == .appDefault)
                } header: {
                    Text(LocalizedStringResource("Background Image"))
                } footer: {
                    Text(LocalizedStringResource("Saved for this list only and never included when the list is shared or exported."))
                }

                if let appearanceError {
                    Section {
                        Text(appearanceError.message)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button(LocalizedStringResource("Reset to App Defaults"), systemImage: "arrow.counterclockwise") {
                        let destination = presentationSession.isActive(for: listKey)
                            ? presentationSession.destination ?? defaultDestination
                            : defaultDestination
                        configuration = store.resetDefaults(
                            for: listKey,
                            destination: destination
                        )
                        appearanceError = nil
                        imageRevision += 1
                    }
                    if presentationSession.isActive(for: listKey) {
                        Button(
                            LocalizedStringResource("Stop Presentation"),
                            systemImage: "stop.circle",
                            role: .destructive
                        ) {
                            presentationSession.stop()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(LocalizedStringResource("Present"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(LocalizedStringResource("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(
                        presentationSession.isActive(for: listKey)
                            ? LocalizedStringResource("Update Presentation")
                            : LocalizedStringResource("Start Presentation"),
                        systemImage: "tv"
                    ) {
                        startPresentation()
                    }
                    .disabled(!canStartPresentation)
                }
            }
            .fileImporter(
                isPresented: $showingImageImporter,
                allowedContentTypes: [.image]
            ) { result in
                switch result {
                case .success(let url):
                    do {
                        try store.importBackgroundImage(from: url, for: listKey)
                        guard isReadable(
                            font: configuration.fontColor,
                            background: configuration.backgroundColor,
                            hasImage: true
                        ) else {
                            try? store.removeBackgroundImage(for: listKey)
                            appearanceError = .contrast
                            return
                        }
                        configuration.imageSource = .custom
                        imageRevision += 1
                        appearanceError = nil
                        commitConfiguration()
                    } catch {
                        appearanceError = .invalidImage
                    }
                case .failure:
                    appearanceError = .invalidImage
                }
            }
            .onChange(of: configuration) { commitConfiguration() }
            .onChange(of: externalDisplay.isAvailable) {
                if !externalDisplay.isAvailable,
                   configuration.destination == .externalDisplay {
                    configuration.destination = .thisDevice
                }
            }
        }
    }

    @ViewBuilder
    private var destinationSection: some View {
        #if os(macOS)
        Section {
            LabeledContent(LocalizedStringResource("Destination")) {
                Text(LocalizedStringResource("Presentation Window"))
            }
        } header: {
            Text(LocalizedStringResource("Destination"))
        }
        #else
        Section {
            Picker(
                LocalizedStringResource("Destination"),
                selection: $configuration.destination
            ) {
                Text(LocalizedStringResource("This Device")).tag(PresentationDestination.thisDevice)
                if externalDisplay.isAvailable {
                    Text(LocalizedStringResource("External Display"))
                        .tag(PresentationDestination.externalDisplay)
                }
            }
            .pickerStyle(.menu)
            .disabled(presentationSession.isActive(for: listKey))
            if UIDevice.current.userInterfaceIdiom == .pad && !externalDisplay.isAvailable {
                Text(LocalizedStringResource("To use External Display, connect a compatible extended display in iPadOS. Until then, This Device remains available."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button(LocalizedStringResource("Check Display Setup"), systemImage: "arrow.clockwise") {
                    externalDisplay.refreshAvailability()
                }
            }
        } header: {
            Text(LocalizedStringResource("Destination"))
        }
        #endif
    }

    private var defaultDestination: PresentationDestination {
        #if os(macOS)
        .window
        #else
        .thisDevice
        #endif
    }

    private var resolvedAppearance: PresentationAppearance {
        store.appearance(for: configuration, listKey: listKey)
    }

    private var canStartPresentation: Bool {
        guard configuration.destination != .externalDisplay || externalDisplay.isAvailable else {
            return false
        }
        return isReadable(
            font: configuration.fontColor,
            background: configuration.backgroundColor,
            hasImage: resolvedAppearance.backgroundImageURL != nil
        )
    }

    private func updateBackgroundColor(_ color: Color) {
        let proposed = PresentationRGBA(color: color)
        guard isReadable(
            font: configuration.fontColor,
            background: proposed,
            hasImage: resolvedAppearance.backgroundImageURL != nil
        ) else {
            appearanceError = .contrast
            return
        }
        configuration.backgroundColor = proposed
        appearanceError = nil
    }

    private func updateFontColor(_ color: Color) {
        let proposed = PresentationRGBA(color: color)
        guard isReadable(
            font: proposed,
            background: configuration.backgroundColor,
            hasImage: resolvedAppearance.backgroundImageURL != nil
        ) else {
            appearanceError = .contrast
            return
        }
        configuration.fontColor = proposed
        appearanceError = nil
    }

    private func isReadable(
        font: PresentationRGBA,
        background: PresentationRGBA,
        hasImage: Bool
    ) -> Bool {
        let comparison = hasImage
            ? PresentationRGBA(red: 0.18, green: 0.18, blue: 0.18)
            : background
        return font.contrastRatio(against: comparison) >= 4.5
    }

    private func commitConfiguration() {
        store.save(configuration, for: listKey)
        guard presentationSession.isActive(for: listKey) else { return }
        presentationSession.update(
            mode: configuration.mode,
            appearance: resolvedAppearance
        )
    }

    private func startPresentation() {
        guard canStartPresentation else {
            appearanceError = .contrast
            return
        }
        store.save(configuration, for: listKey)
        let start = ListPresentationStart(
            mode: configuration.mode,
            destination: configuration.destination
        )
        presentationSession.start(
            listKey: listKey,
            mode: start.mode,
            destination: start.destination,
            appearance: resolvedAppearance
        )
        onStart(start)
        dismiss()
    }
}

private enum PresentationConfigurationError {
    case contrast
    case invalidImage

    var message: LocalizedStringResource {
        switch self {
        case .contrast:
            "These colors do not provide enough contrast for the presentation."
        case .invalidImage:
            "That image couldn't be used. Choose a valid image file; the current background has not changed."
        }
    }
}
