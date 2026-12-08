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

nonisolated enum OverviewRowSize: String, CaseIterable, Identifiable {
    case compact
    case standard
    case large

    var id: String { rawValue }

    var label: LocalizedStringResource {
        switch self {
        case .compact: "Compact"
        case .standard: "Standard"
        case .large: "Large"
        }
    }

    var maximumRows: Int {
        switch self {
        case .compact: 7
        case .standard: 5
        case .large: 4
        }
    }

    var minimumRowHeight: CGFloat {
        switch self {
        case .compact: 76
        case .standard: 105
        case .large: 140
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
}

nonisolated struct PresentationRGBA: Hashable {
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

@MainActor
@Observable
final class OverviewPresentationPreferences {
    static let shared = OverviewPresentationPreferences()

    static let rowSizeKey = "overviewPresentation.rowSize"
    static let backgroundColorKey = "overviewPresentation.backgroundColor"
    static let fontColorKey = "overviewPresentation.fontColor"

    private(set) var rowSize: OverviewRowSize
    private(set) var backgroundColor: PresentationRGBA
    private(set) var fontColor: PresentationRGBA
    private(set) var backgroundImageRevision = 0

    private init(defaults: UserDefaults = .standard) {
        let storedSize = defaults.string(forKey: Self.rowSizeKey)
        rowSize = storedSize.flatMap(OverviewRowSize.init(rawValue:)) ?? .standard
        backgroundColor = defaults.string(forKey: Self.backgroundColorKey)
            .flatMap(PresentationRGBA.init(storageValue:)) ?? .black
        fontColor = defaults.string(forKey: Self.fontColorKey)
            .flatMap(PresentationRGBA.init(storageValue:)) ?? .white
    }

    var backgroundImageURL: URL? {
        FileManager.default.fileExists(atPath: Self.backgroundImageURL.path(percentEncoded: false))
            ? Self.backgroundImageURL
            : nil
    }

    func setRowSize(_ size: OverviewRowSize) {
        rowSize = size
        UserDefaults.standard.set(size.rawValue, forKey: Self.rowSizeKey)
    }

    func setBackgroundColor(_ color: Color) -> Bool {
        let proposed = PresentationRGBA(color: color)
        guard hasReadableContrast(font: fontColor, background: proposed) else { return false }
        backgroundColor = proposed
        UserDefaults.standard.set(proposed.storageValue, forKey: Self.backgroundColorKey)
        return true
    }

    func setFontColor(_ color: Color) -> Bool {
        let proposed = PresentationRGBA(color: color)
        guard hasReadableContrast(font: proposed, background: backgroundColor) else { return false }
        fontColor = proposed
        UserDefaults.standard.set(proposed.storageValue, forKey: Self.fontColorKey)
        return true
    }

    func importBackgroundImage(from url: URL) throws {
        let brightestAfterScrim = PresentationRGBA(red: 0.18, green: 0.18, blue: 0.18)
        guard fontColor.contrastRatio(against: brightestAfterScrim) >= 4.5 else {
            throw OverviewImageError.lowContrast
        }
        let securityAccess = url.startAccessingSecurityScopedResource()
        defer { if securityAccess { url.stopAccessingSecurityScopedResource() } }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(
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

        let directory = Self.backgroundImageURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let temporary = directory.appending(path: "overview-background-\(UUID().uuidString).jpg")
        defer { try? FileManager.default.removeItem(at: temporary) }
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
        if FileManager.default.fileExists(atPath: Self.backgroundImageURL.path(percentEncoded: false)) {
            _ = try FileManager.default.replaceItemAt(Self.backgroundImageURL, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: Self.backgroundImageURL)
        }
        backgroundImageRevision += 1
    }

    func removeBackgroundImage() throws {
        guard fontColor.contrastRatio(against: backgroundColor) >= 4.5 else {
            throw OverviewImageError.lowContrast
        }
        if FileManager.default.fileExists(atPath: Self.backgroundImageURL.path(percentEncoded: false)) {
            try FileManager.default.removeItem(at: Self.backgroundImageURL)
        }
        backgroundImageRevision += 1
    }

    func reset() {
        rowSize = .standard
        backgroundColor = .black
        fontColor = .white
        UserDefaults.standard.set(rowSize.rawValue, forKey: Self.rowSizeKey)
        UserDefaults.standard.set(backgroundColor.storageValue, forKey: Self.backgroundColorKey)
        UserDefaults.standard.set(fontColor.storageValue, forKey: Self.fontColorKey)
        if let backgroundImageURL {
            try? FileManager.default.removeItem(at: backgroundImageURL)
            backgroundImageRevision += 1
        }
    }

    private func hasReadableContrast(font: PresentationRGBA, background: PresentationRGBA) -> Bool {
        if backgroundImageURL != nil {
            let brightestAfterScrim = PresentationRGBA(
                red: 0.18,
                green: 0.18,
                blue: 0.18
            )
            return font.contrastRatio(against: brightestAfterScrim) >= 4.5
        }
        return font.contrastRatio(against: background) >= 4.5
    }

    private static var backgroundImageURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "SCDClassHelper/Presentation/overview-background.jpg")
    }
}

nonisolated enum OverviewImageError: Error {
    case invalidImage
    case lowContrast
}
