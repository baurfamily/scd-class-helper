import SwiftUI

#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformImage = NSImage
#endif

extension Image {
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #else
        self.init(nsImage: platformImage)
        #endif
    }
}

/// Downloads diagram images one at a time and keeps them on disk, to go easy on the volunteer-run server.
actor DiagramStore {
    static let shared = DiagramStore()

    private let maxAge: TimeInterval = 30 * 24 * 60 * 60

    private var directory: URL {
        URL.cachesDirectory.appending(path: "diagrams", directoryHint: .isDirectory)
    }

    private var inFlight: [Int: Task<Data?, Never>] = [:]

    func imageData(for diagram: DanceDetail.Diagram) async -> Data? {
        if let existing = inFlight[diagram.danceID] { return await existing.value }
        let task = Task { await load(diagram) }
        inFlight[diagram.danceID] = task
        let data = await task.value
        inFlight[diagram.danceID] = nil
        return data
    }

    private func load(_ diagram: DanceDetail.Diagram) async -> Data? {
        #if DEBUG
        if TestMode.isUITesting { return TestFixture.diagramPNG }
        #endif
        let file = directory.appending(path: "\(diagram.danceID).png")
        if let cached = try? Data(contentsOf: file),
           let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
           Date.now.timeIntervalSince(modified) < maxAge {
            return cached
        }
        guard let url = diagram.pngURL,
              let (data, response) = try? await Telemetry.shared.http(url, { try await URLSession.shared.data(from: url) }),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.starts(with: [0x89, 0x50, 0x4E, 0x47]) else {
            return try? Data(contentsOf: file)
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: file)
        return data
    }
}

/// A dance's diagram, loaded by whoever owns it.
struct DiagramImageView: View {
    let image: PlatformImage?
    let failed: Bool

    var body: some View {
        if let image {
            Image(platformImage: image).resizable().scaledToFit()
        } else if failed {
            Text("Diagram unavailable").foregroundStyle(.secondary)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 80)
        }
    }
}
