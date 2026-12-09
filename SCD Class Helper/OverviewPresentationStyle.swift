import Foundation
import ImageIO
import Observation
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

nonisolated enum PresentationMode: String, CaseIterable, Codable, Identifiable {
    case focused
    case overview

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .focused: "Focused View"
        case .overview: "List View"
        }
    }
}

nonisolated enum PresentationDestination: String, Codable, Identifiable {
    case thisDevice
    case externalDisplay
    case window

    var id: String { rawValue }
}

nonisolated enum PresentationImageSource: String, Codable {
    case appDefault
    case custom
    case none
}

nonisolated enum OverviewRowSize: String, CaseIterable, Codable, Identifiable {
    case compact
    case standard
    case large
    case extraLarge

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .compact: "Compact"
        case .standard: "Standard"
        case .large: "Large"
        case .extraLarge: "Extra Large"
        }
    }

    var maximumRows: Int {
        switch self {
        case .compact: 7
        case .standard: 5
        case .large: 5
        case .extraLarge: 3
        }
    }

    var minimumRowHeight: CGFloat {
        switch self {
        case .compact: 76
        case .standard: 105
        case .large: 140
        case .extraLarge: 200
        }
    }

    static func visibleRowCount(
        availableHeight: CGFloat,
        size: OverviewRowSize,
        usesAccessibilitySizes: Bool
    ) -> Int {
        let minimumHeight = size.minimumRowHeight * (usesAccessibilitySizes ? 1.35 : 1)
        let fittingRows = Int((availableHeight / minimumHeight).rounded(.down))
        return max(1, min(size.maximumRows, fittingRows))
    }

    func preferredRowHeight(for availableHeight: CGFloat) -> CGFloat {
        let fraction: CGFloat
        let minimum: CGFloat
        let maximum: CGFloat
        switch self {
        case .compact:
            fraction = 0.14
            minimum = 72
            maximum = 108
        case .standard:
            fraction = 0.19
            minimum = 100
            maximum = 154
        case .large:
            fraction = 0.25
            minimum = 138
            maximum = 220
        case .extraLarge:
            fraction = 0.33
            minimum = 190
            maximum = 320
        }
        return min(max(availableHeight * fraction, minimum), maximum)
    }
}

nonisolated struct PresentationRGBA: Hashable, Codable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    static let black = PresentationRGBA(red: 0, green: 0, blue: 0, alpha: 1)
    static let white = PresentationRGBA(red: 1, green: 1, blue: 1, alpha: 1)

    var color: Color {
        Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    var storageValue: String {
        let values = [red, green, blue, alpha].map {
            let clamped = min(max(($0 * 255).rounded(), 0), 255)
            return String(format: "%02X", Int(clamped))
        }
        return values.joined()
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
        self.alpha = min(max(alpha, 0), 1)
    }

    init?(storageValue: String) {
        let value = storageValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count == 8, let integer = UInt32(value, radix: 16) else { return nil }
        self.init(
            red: Double((integer >> 24) & 0xFF) / 255,
            green: Double((integer >> 16) & 0xFF) / 255,
            blue: Double((integer >> 8) & 0xFF) / 255,
            alpha: Double(integer & 0xFF) / 255
        )
    }

    init(color: Color) {
        #if os(macOS)
        let native = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.black
        self.init(
            red: Double(native.redComponent),
            green: Double(native.greenComponent),
            blue: Double(native.blueComponent),
            alpha: Double(native.alphaComponent)
        )
        #else
        let native = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        native.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(
            red: Double(red),
            green: Double(green),
            blue: Double(blue),
            alpha: Double(alpha)
        )
        #endif
    }

    func contrastRatio(against other: PresentationRGBA) -> Double {
        let lighter = max(luminance, other.luminance)
        let darker = min(luminance, other.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045
                ? value / 12.92
                : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

nonisolated struct ListPresentationConfiguration: Codable, Hashable, Equatable {
    var mode: PresentationMode
    var destination: PresentationDestination
    var rowSize: OverviewRowSize
    var backgroundColor: PresentationRGBA
    var fontColor: PresentationRGBA
    var tileColor: PresentationRGBA
    var imageSource: PresentationImageSource
    var backgroundImageOpacity: Double
    var tileOpacity: Double
    var secondaryTileOpacity: Double

    enum CodingKeys: CodingKey {
        case mode
        case destination
        case rowSize
        case backgroundColor
        case fontColor
        case tileColor
        case imageSource
        case backgroundImageOpacity
        case tileOpacity
        case secondaryTileOpacity
    }

    init(
        mode: PresentationMode,
        destination: PresentationDestination,
        rowSize: OverviewRowSize,
        backgroundColor: PresentationRGBA,
        fontColor: PresentationRGBA,
        tileColor: PresentationRGBA? = nil,
        imageSource: PresentationImageSource,
        backgroundImageOpacity: Double = 0.65,
        tileOpacity: Double = 0.15,
        secondaryTileOpacity: Double = 0.055
    ) {
        self.mode = mode
        self.destination = destination
        self.rowSize = rowSize
        self.backgroundColor = backgroundColor
        self.fontColor = fontColor
        self.tileColor = tileColor ?? fontColor
        self.imageSource = imageSource
        self.backgroundImageOpacity = min(max(backgroundImageOpacity, 0.1), 1)
        self.tileOpacity = min(max(tileOpacity, 0), 1)
        self.secondaryTileOpacity = min(max(secondaryTileOpacity, 0), 1)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        mode = try container.decode(PresentationMode.self, forKey: .mode)
        destination = try container.decode(PresentationDestination.self, forKey: .destination)
        rowSize = try container.decode(OverviewRowSize.self, forKey: .rowSize)
        backgroundColor = try container.decode(PresentationRGBA.self, forKey: .backgroundColor)
        fontColor = try container.decode(PresentationRGBA.self, forKey: .fontColor)
        tileColor = try container.decodeIfPresent(PresentationRGBA.self, forKey: .tileColor) ?? fontColor
        imageSource = try container.decode(PresentationImageSource.self, forKey: .imageSource)
        backgroundImageOpacity = min(
            max(try container.decodeIfPresent(Double.self, forKey: .backgroundImageOpacity) ?? 0.65, 0.1),
            1
        )
        tileOpacity = min(
            max(try container.decodeIfPresent(Double.self, forKey: .tileOpacity) ?? 0.15, 0),
            1
        )
        secondaryTileOpacity = min(
            max(try container.decodeIfPresent(Double.self, forKey: .secondaryTileOpacity) ?? 0.055, 0),
            1
        )
    }

    @MainActor static func defaults(
        from preferences: OverviewPresentationPreferences,
        destination: PresentationDestination
    ) -> ListPresentationConfiguration {
        ListPresentationConfiguration(
            mode: preferences.mode,
            destination: destination,
            rowSize: preferences.rowSize,
            backgroundColor: preferences.backgroundColor,
            fontColor: preferences.fontColor,
            tileColor: preferences.tileColor,
            imageSource: preferences.backgroundImageURL == nil ? .none : .appDefault,
            backgroundImageOpacity: preferences.backgroundImageOpacity,
            tileOpacity: preferences.tileOpacity,
            secondaryTileOpacity: preferences.secondaryTileOpacity
        )
    }
}

nonisolated struct PresentationAppearance: Equatable {
    let rowSize: OverviewRowSize
    let backgroundColor: PresentationRGBA
    let fontColor: PresentationRGBA
    let tileColor: PresentationRGBA
    let backgroundImageURL: URL?
    let backgroundImageRevision: Int
    let backgroundImageOpacity: Double
    let tileOpacity: Double
    let secondaryTileOpacity: Double

    init(
        rowSize: OverviewRowSize,
        backgroundColor: PresentationRGBA,
        fontColor: PresentationRGBA,
        tileColor: PresentationRGBA? = nil,
        backgroundImageURL: URL?,
        backgroundImageRevision: Int,
        backgroundImageOpacity: Double = 0.65,
        tileOpacity: Double = 0.15,
        secondaryTileOpacity: Double = 0.055
    ) {
        self.rowSize = rowSize
        self.backgroundColor = backgroundColor
        self.fontColor = fontColor
        self.tileColor = tileColor ?? fontColor
        self.backgroundImageURL = backgroundImageURL
        self.backgroundImageRevision = backgroundImageRevision
        self.backgroundImageOpacity = min(max(backgroundImageOpacity, 0.1), 1)
        self.tileOpacity = min(max(tileOpacity, 0), 1)
        self.secondaryTileOpacity = min(max(secondaryTileOpacity, 0), 1)
    }
}

@MainActor
@Observable
final class OverviewPresentationPreferences {
    static let shared = OverviewPresentationPreferences()

    static let rowSizeKey = "overviewPresentation.rowSize"
    static let modeKey = "overviewPresentation.mode"
    static let backgroundColorKey = "overviewPresentation.backgroundColor"
    static let fontColorKey = "overviewPresentation.fontColor"
    static let tileColorKey = "overviewPresentation.tileColor"
    static let backgroundImageOpacityKey = "overviewPresentation.backgroundImageOpacity"
    static let tileOpacityKey = "overviewPresentation.tileOpacity"
    static let secondaryTileOpacityKey = "overviewPresentation.secondaryTileOpacity"

    private(set) var mode: PresentationMode
    private(set) var rowSize: OverviewRowSize
    private(set) var backgroundColor: PresentationRGBA
    private(set) var fontColor: PresentationRGBA
    private(set) var tileColor: PresentationRGBA
    private(set) var backgroundImageOpacity: Double
    private(set) var tileOpacity: Double
    private(set) var secondaryTileOpacity: Double
    private(set) var backgroundImageRevision = 0

    private init(defaults: UserDefaults = .standard) {
        let storedSize = defaults.string(forKey: Self.rowSizeKey)
        mode = defaults.string(forKey: Self.modeKey)
            .flatMap(PresentationMode.init(rawValue:)) ?? .focused
        rowSize = storedSize.flatMap(OverviewRowSize.init(rawValue:)) ?? .standard
        backgroundColor = defaults.string(forKey: Self.backgroundColorKey)
            .flatMap(PresentationRGBA.init(storageValue:)) ?? .black
        let initialFontColor = defaults.string(forKey: Self.fontColorKey)
            .flatMap(PresentationRGBA.init(storageValue:)) ?? .white
        fontColor = initialFontColor
        tileColor = defaults.string(forKey: Self.tileColorKey)
            .flatMap(PresentationRGBA.init(storageValue:)) ?? initialFontColor
        let storedOpacity = defaults.object(forKey: Self.backgroundImageOpacityKey) as? Double
        backgroundImageOpacity = min(max(storedOpacity ?? 0.65, 0.1), 1)
        let storedTileOpacity = defaults.object(forKey: Self.tileOpacityKey) as? Double
        tileOpacity = min(max(storedTileOpacity ?? 0.15, 0), 1)
        let storedSecondaryOpacity = defaults.object(forKey: Self.secondaryTileOpacityKey) as? Double
        secondaryTileOpacity = min(max(storedSecondaryOpacity ?? 0.055, 0), 1)
    }

    var backgroundImageURL: URL? {
        FileManager.default.fileExists(atPath: Self.backgroundImageURL.path(percentEncoded: false))
            ? Self.backgroundImageURL
            : nil
    }

    var presentationAppearance: PresentationAppearance {
        PresentationAppearance(
            rowSize: rowSize,
            backgroundColor: backgroundColor,
            fontColor: fontColor,
            tileColor: tileColor,
            backgroundImageURL: backgroundImageURL,
            backgroundImageRevision: backgroundImageRevision,
            backgroundImageOpacity: backgroundImageOpacity,
            tileOpacity: tileOpacity,
            secondaryTileOpacity: secondaryTileOpacity
        )
    }

    func setRowSize(_ size: OverviewRowSize) {
        rowSize = size
        UserDefaults.standard.set(size.rawValue, forKey: Self.rowSizeKey)
    }

    func setMode(_ mode: PresentationMode) {
        self.mode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
    }

    func setBackgroundColor(_ color: Color) {
        backgroundColor = PresentationRGBA(color: color)
        UserDefaults.standard.set(backgroundColor.storageValue, forKey: Self.backgroundColorKey)
    }

    func setFontColor(_ color: Color) {
        fontColor = PresentationRGBA(color: color)
        UserDefaults.standard.set(fontColor.storageValue, forKey: Self.fontColorKey)
    }

    func setTileColor(_ color: Color) {
        tileColor = PresentationRGBA(color: color)
        UserDefaults.standard.set(tileColor.storageValue, forKey: Self.tileColorKey)
    }

    func setBackgroundImageOpacity(_ opacity: Double) {
        backgroundImageOpacity = min(max(opacity, 0.1), 1)
        UserDefaults.standard.set(backgroundImageOpacity, forKey: Self.backgroundImageOpacityKey)
    }

    func setTileOpacity(_ opacity: Double) {
        tileOpacity = min(max(opacity, 0), 1)
        UserDefaults.standard.set(tileOpacity, forKey: Self.tileOpacityKey)
    }

    func setSecondaryTileOpacity(_ opacity: Double) {
        secondaryTileOpacity = min(max(opacity, 0), 1)
        UserDefaults.standard.set(secondaryTileOpacity, forKey: Self.secondaryTileOpacityKey)
    }

    func importBackgroundImage(from url: URL) throws {
        try writePresentationImage(from: url, to: Self.backgroundImageURL)
        backgroundImageRevision += 1
    }

    func importBackgroundImage(data: Data) throws {
        try writePresentationImage(data: data, to: Self.backgroundImageURL)
        backgroundImageRevision += 1
    }

    func removeBackgroundImage() throws {
        if FileManager.default.fileExists(atPath: Self.backgroundImageURL.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: Self.backgroundImageURL)
        }
        backgroundImageRevision += 1
    }

    /// Replaces the app defaults with a list's configuration. `customImageURL` is the list's
    /// custom image, copied to become the default image when the list uses one.
    func apply(_ configuration: ListPresentationConfiguration, customImageURL: URL?) throws {
        let fileManager = FileManager.default
        switch configuration.imageSource {
        case .appDefault:
            break
        case .none:
            try removeBackgroundImage()
        case .custom:
            if let customImageURL {
                let destination = Self.backgroundImageURL
                try fileManager.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fileManager.fileExists(atPath: destination.path(percentEncoded: false)) {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.copyItem(at: customImageURL, to: destination)
                backgroundImageRevision += 1
            }
        }
        setMode(configuration.mode)
        setRowSize(configuration.rowSize)
        backgroundColor = configuration.backgroundColor
        fontColor = configuration.fontColor
        tileColor = configuration.tileColor
        UserDefaults.standard.set(backgroundColor.storageValue, forKey: Self.backgroundColorKey)
        UserDefaults.standard.set(fontColor.storageValue, forKey: Self.fontColorKey)
        UserDefaults.standard.set(tileColor.storageValue, forKey: Self.tileColorKey)
        setBackgroundImageOpacity(configuration.backgroundImageOpacity)
        setTileOpacity(configuration.tileOpacity)
        setSecondaryTileOpacity(configuration.secondaryTileOpacity)
    }

    func reset() {
        mode = .focused
        rowSize = .standard
        backgroundColor = .black
        fontColor = .white
        tileColor = .white
        backgroundImageOpacity = 0.65
        tileOpacity = 0.15
        secondaryTileOpacity = 0.055
        UserDefaults.standard.set(rowSize.rawValue, forKey: Self.rowSizeKey)
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
        UserDefaults.standard.set(backgroundColor.storageValue, forKey: Self.backgroundColorKey)
        UserDefaults.standard.set(fontColor.storageValue, forKey: Self.fontColorKey)
        UserDefaults.standard.set(tileColor.storageValue, forKey: Self.tileColorKey)
        UserDefaults.standard.set(backgroundImageOpacity, forKey: Self.backgroundImageOpacityKey)
        UserDefaults.standard.set(tileOpacity, forKey: Self.tileOpacityKey)
        UserDefaults.standard.set(secondaryTileOpacity, forKey: Self.secondaryTileOpacityKey)
        if let backgroundImageURL {
            try? FileManager.default.removeItem(at: backgroundImageURL)
            backgroundImageRevision += 1
        }
    }

    private static var backgroundImageURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SCDClassHelper/Presentation/overview-background.jpg")
    }
}

@MainActor
final class ListPresentationConfigurationStore {
    static let shared = ListPresentationConfigurationStore()

    private let defaults = UserDefaults.standard
    private let fileManager = FileManager.default

    private init() {}

    func configuration(
        for listKey: String,
        destination: PresentationDestination
    ) -> ListPresentationConfiguration {
        guard let data = defaults.data(forKey: defaultsKey(for: listKey)),
              var configuration = try? JSONDecoder().decode(ListPresentationConfiguration.self, from: data) else {
            return .defaults(from: OverviewPresentationPreferences.shared, destination: destination)
        }
        #if os(macOS)
        configuration.destination = .window
        #else
        if configuration.destination == .window {
            configuration.destination = .thisDevice
        }
        #endif
        if configuration.destination == .externalDisplay,
           !ExternalDisplayManager.shared.isAvailable {
            configuration.destination = destination
        }
        return configuration
    }

    func save(_ configuration: ListPresentationConfiguration, for listKey: String) {
        guard let data = try? JSONEncoder().encode(configuration) else { return }
        defaults.set(data, forKey: defaultsKey(for: listKey))
    }

    func removeConfiguration(for listKey: String) {
        defaults.removeObject(forKey: defaultsKey(for: listKey))
        try? removeBackgroundImage(for: listKey)
    }

    func appearance(
        for configuration: ListPresentationConfiguration,
        listKey: String
    ) -> PresentationAppearance {
        let imageURL: URL?
        let imageRevision: Int
        switch configuration.imageSource {
        case .appDefault:
            imageURL = OverviewPresentationPreferences.shared.backgroundImageURL
            imageRevision = OverviewPresentationPreferences.shared.backgroundImageRevision
        case .custom:
            let customURL = customImageURL(for: listKey)
            imageURL = fileManager.fileExists(atPath: customURL.path(percentEncoded: false))
                ? customImageURL(for: listKey)
                : nil
            imageRevision = imageURL
                .flatMap { try? $0.resourceValues(forKeys: [.contentModificationDateKey]) }
                .flatMap(\.contentModificationDate)
                .map { Int($0.timeIntervalSinceReferenceDate) } ?? 0
        case .none:
            imageURL = nil
            imageRevision = 0
        }
        return PresentationAppearance(
            rowSize: configuration.rowSize,
            backgroundColor: configuration.backgroundColor,
            fontColor: configuration.fontColor,
            tileColor: configuration.tileColor,
            backgroundImageURL: imageURL,
            backgroundImageRevision: imageRevision,
            backgroundImageOpacity: configuration.backgroundImageOpacity,
            tileOpacity: configuration.tileOpacity,
            secondaryTileOpacity: configuration.secondaryTileOpacity
        )
    }

    func importBackgroundImage(from url: URL, for listKey: String) throws {
        try writePresentationImage(from: url, to: customImageURL(for: listKey))
    }

    func importBackgroundImage(data: Data, for listKey: String) throws {
        try writePresentationImage(data: data, to: customImageURL(for: listKey))
    }
    func removeBackgroundImage(for listKey: String) throws {
        let url = customImageURL(for: listKey)
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
            try fileManager.removeItem(at: url)
        }
    }

    func useAsAppDefaults(
        _ configuration: ListPresentationConfiguration,
        for listKey: String
    ) throws -> ListPresentationConfiguration {
        let customURL = customImageURL(for: listKey)
        let hasCustomImage = fileManager.fileExists(atPath: customURL.path(percentEncoded: false))
        try OverviewPresentationPreferences.shared.apply(
            configuration,
            customImageURL: hasCustomImage ? customURL : nil
        )
        var updated = configuration
        if configuration.imageSource == .custom, hasCustomImage {
            try removeBackgroundImage(for: listKey)
            updated.imageSource = .appDefault
        }
        save(updated, for: listKey)
        return updated
    }

    func resetDefaults(
        for listKey: String,
        destination: PresentationDestination
    ) -> ListPresentationConfiguration {
        try? removeBackgroundImage(for: listKey)
        let configuration = ListPresentationConfiguration.defaults(
            from: OverviewPresentationPreferences.shared,
            destination: destination
        )
        save(configuration, for: listKey)
        return configuration
    }

    private func defaultsKey(for listKey: String) -> String {
        "listPresentation.configuration.\(listKey)"
    }

    private func customImageURL(for listKey: String) -> URL {
        let encoded = Data(listKey.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
        return presentationDirectory
            .appending(path: encoded.isEmpty ? "list" : encoded)
            .appendingPathExtension("jpg")
    }

    private var presentationDirectory: URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SCDClassHelper/Presentation/Lists", directoryHint: .isDirectory)
    }
}

@MainActor
@Observable
final class ListPresentationSession {
    static let shared = ListPresentationSession()

    private(set) var listKey: String?
    private(set) var mode = PresentationMode.focused
    private(set) var destination: PresentationDestination?
    private(set) var appearance: PresentationAppearance?
    #if os(iOS)
    @ObservationIgnored private var previousIdleTimerDisabled = false
    @ObservationIgnored private var managesIdleTimer = false
    #endif

    private init() {}

    func start(
        listKey: String,
        mode: PresentationMode,
        destination: PresentationDestination,
        appearance: PresentationAppearance
    ) {
        self.listKey = listKey
        self.mode = mode
        self.destination = destination
        self.appearance = appearance
        #if os(iOS)
        if !managesIdleTimer {
            previousIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            managesIdleTimer = true
        }
        UIApplication.shared.isIdleTimerDisabled = true
        #endif
        ExternalDisplayManager.shared.setPresenting(destination == .externalDisplay)
    }

    func update(
        mode: PresentationMode,
        appearance: PresentationAppearance
    ) {
        self.mode = mode
        self.appearance = appearance
    }

    func followIfActive(listKey: String) {
        guard let destination,
              destination == .externalDisplay || destination == .window,
              self.listKey != listKey else { return }
        let configuration = ListPresentationConfigurationStore.shared.configuration(
            for: listKey,
            destination: destination
        )
        self.listKey = listKey
        mode = configuration.mode
        appearance = ListPresentationConfigurationStore.shared.appearance(
            for: configuration,
            listKey: listKey
        )
    }

    func isActive(for listKey: String) -> Bool {
        self.listKey == listKey && destination != nil
    }

    var isActive: Bool { destination != nil }

    func stop() {
        destination = nil
        listKey = nil
        appearance = nil
        #if os(iOS)
        if managesIdleTimer {
            UIApplication.shared.isIdleTimerDisabled = previousIdleTimerDisabled
            managesIdleTimer = false
        }
        #endif
        ExternalDisplayManager.shared.setPresenting(false)
    }
}

@MainActor
private func writePresentationImage(from sourceURL: URL, to destinationURL: URL) throws {
    let securityAccess = sourceURL.startAccessingSecurityScopedResource()
    defer { if securityAccess { sourceURL.stopAccessingSecurityScopedResource() } }

    guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
        throw OverviewImageError.invalidImage
    }
    try writePresentationImage(from: source, to: destinationURL)
}

@MainActor
private func writePresentationImage(data: Data, to destinationURL: URL) throws {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
        throw OverviewImageError.invalidImage
    }
    try writePresentationImage(from: source, to: destinationURL)
}

@MainActor
private func writePresentationImage(from source: CGImageSource, to destinationURL: URL) throws {
    guard let image = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 3840,
                kCGImageSourceCreateThumbnailWithTransform: true
            ] as CFDictionary
          ) else {
        throw OverviewImageError.invalidImage
    }

    let fileManager = FileManager.default
    let directory = destinationURL.deletingLastPathComponent()
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
    let temporary = directory.appending(path: "overview-background-\(UUID().uuidString).jpg")
    defer { try? fileManager.removeItem(at: temporary) }
    guard let destination = CGImageDestinationCreateWithURL(
        temporary as CFURL,
        UTType.jpeg.identifier as CFString,
        1,
        nil
    ) else {
        throw OverviewImageError.invalidImage
    }
    CGImageDestinationAddImage(
        destination,
        image,
        [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary
    )
    guard CGImageDestinationFinalize(destination) else {
        throw OverviewImageError.invalidImage
    }
    if fileManager.fileExists(atPath: destinationURL.path(percentEncoded: false)) {
        _ = try fileManager.replaceItemAt(destinationURL, withItemAt: temporary)
    } else {
        try fileManager.moveItem(at: temporary, to: destinationURL)
    }
}

nonisolated enum OverviewImageError: Error {
    case invalidImage
}
