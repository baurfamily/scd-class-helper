import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
import PhotosUI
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
    @State private var showingAppDefaultsConfirmation = false
    #if os(iOS)
    @State private var photoSelection: PhotosPickerItem?
    #endif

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
                    ColorPicker(
                        LocalizedStringResource("Tile Color"),
                        selection: Binding(
                            get: { configuration.tileColor.color },
                            set: { configuration.tileColor = PresentationRGBA(color: $0) }
                        ),
                        supportsOpacity: false
                    )
                } header: {
                    Text(LocalizedStringResource("Colors"))
                }

                Section {
                    PresentationAppearancePreview(
                        appearance: resolvedAppearance,
                        mode: configuration.mode
                    )
                    .id(imageRevision)

                    Toggle(
                        LocalizedStringResource("Use Background Image"),
                        isOn: Binding(
                            get: { configuration.imageSource != .none },
                            set: { enabled in
                                if enabled {
                                    configuration.imageSource = appDefaults.backgroundImageURL == nil
                                        ? .custom
                                        : .appDefault
                                } else {
                                    configuration.imageSource = .none
                                }
                            }
                        )
                    )
                    #if os(iOS)
                    PhotosPicker(
                        selection: $photoSelection,
                        matching: .images,
                        photoLibrary: .shared()
                    ) {
                        Label(
                            LocalizedStringResource("Choose List Image"),
                            systemImage: "photo.badge.plus"
                        )
                    }
                    #else
                    Button(LocalizedStringResource("Choose List Image"), systemImage: "photo.badge.plus") {
                        showingImageImporter = true
                    }
                    #endif
                    if configuration.imageSource == .custom {
                        Button(LocalizedStringResource("Remove List Image"), systemImage: "trash", role: .destructive) {
                            try? store.removeBackgroundImage(for: listKey)
                            configuration.imageSource = .none
                            imageRevision += 1
                        }
                    }
                    Button(LocalizedStringResource("Use App Default Image"), systemImage: "arrow.counterclockwise") {
                        configuration.imageSource = appDefaults.backgroundImageURL == nil ? .none : .appDefault
                        imageRevision += 1
                    }
                    .disabled(
                        configuration.imageSource == .appDefault ||
                        appDefaults.backgroundImageURL == nil
                    )
                } header: {
                    Text(LocalizedStringResource("Background Image"))
                } footer: {
                    Text(LocalizedStringResource("Saved for this list only and never included when the list is shared or exported."))
                }

                Section {
                    LabeledContent(LocalizedStringResource("Tile Opacity")) {
                        Slider(
                            value: $configuration.tileOpacity,
                            in: 0...1
                        )
                        Text(
                            configuration.tileOpacity,
                            format: .percent.precision(.fractionLength(0))
                        )
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    }
                    LabeledContent(LocalizedStringResource("Secondary Tile Opacity")) {
                        Slider(
                            value: $configuration.secondaryTileOpacity,
                            in: 0...1
                        )
                        Text(
                            configuration.secondaryTileOpacity,
                            format: .percent.precision(.fractionLength(0))
                        )
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    }
                    if configuration.imageSource != .none {
                        LabeledContent(LocalizedStringResource("Image Opacity")) {
                            Slider(
                                value: $configuration.backgroundImageOpacity,
                                in: 0.1...1
                            )
                            Text(
                                configuration.backgroundImageOpacity,
                                format: .percent.precision(.fractionLength(0))
                            )
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                        }
                    }
                } header: {
                    Text(LocalizedStringResource("Opacity"))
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
                    Button(
                        LocalizedStringResource("Use This as App Defaults"),
                        systemImage: "square.and.arrow.down.on.square"
                    ) {
                        showingAppDefaultsConfirmation = true
                    }
                    .confirmationDialog(
                        LocalizedStringResource("Replace the app defaults with this list's settings?"),
                        isPresented: $showingAppDefaultsConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button(LocalizedStringResource("Use as App Defaults"), role: .destructive) {
                            do {
                                configuration = try store.useAsAppDefaults(configuration, for: listKey)
                                appearanceError = nil
                                imageRevision += 1
                            } catch {
                                appearanceError = .defaultsNotSaved
                            }
                        }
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
            #if os(iOS)
            .onChange(of: photoSelection) {
                guard let photoSelection else { return }
                Task { @MainActor in
                    do {
                        guard let data = try await photoSelection.loadTransferable(type: Data.self) else {
                            appearanceError = .invalidImage
                            return
                        }
                        try store.importBackgroundImage(data: data, for: listKey)
                        configuration.imageSource = .custom
                        imageRevision += 1
                        appearanceError = nil
                        commitConfiguration()
                    } catch {
                        appearanceError = .invalidImage
                    }
                }
            }
            #endif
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
        #if os(iOS)
        if externalDisplay.isAvailable {
            Section {
                Picker(
                    LocalizedStringResource("Destination"),
                    selection: $configuration.destination
                ) {
                    Text(LocalizedStringResource("This Device")).tag(PresentationDestination.thisDevice)
                    Text(LocalizedStringResource("External Display"))
                        .tag(PresentationDestination.externalDisplay)
                }
                .pickerStyle(.menu)
                .disabled(presentationSession.isActive(for: listKey))
            } header: {
                Text(LocalizedStringResource("Destination"))
            }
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
        configuration.destination != .externalDisplay || externalDisplay.isAvailable
    }

    private func updateBackgroundColor(_ color: Color) {
        configuration.backgroundColor = PresentationRGBA(color: color)
    }

    private func updateFontColor(_ color: Color) {
        configuration.fontColor = PresentationRGBA(color: color)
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
        guard canStartPresentation else { return }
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
    case invalidImage
    case defaultsNotSaved

    var message: LocalizedStringResource {
        switch self {
        case .invalidImage:
            "That image couldn't be used. Choose a valid image file; the current background has not changed."
        case .defaultsNotSaved:
            "The app defaults couldn't be updated from this list."
        }
    }
}
