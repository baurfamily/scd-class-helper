import PDFKit
import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DanceAttachmentRow: View {
    let danceID: Int

    @Environment(\.modelContext) private var modelContext
    @Query private var attachments: [DanceAttachment]
    @State private var isImporting = false
    @State private var selectedAttachment: AttachmentSelection?
    @State private var previewURL: URL?
    @State private var importError: String?

    init(danceID: Int) {
        self.danceID = danceID
        let id = danceID
        _attachments = Query(
            filter: #Predicate<DanceAttachment> { $0.danceID == id },
            sort: \DanceAttachment.createdAt
        )
    }

    private var attachment: DanceAttachment? { attachments.first }

    var body: some View {
        Group {
            if let attachment {
                Button {
                    open(attachment)
                } label: {
                    Label(attachment.filename, systemImage: "paperclip")
                        .lineLimit(1)
                }
                .contextMenu {
                    Button("Replace Attachment…", systemImage: "arrow.triangle.2.circlepath") {
                        isImporting = true
                    }
                    Button("Remove Attachment", systemImage: "trash", role: .destructive) {
                        removeAttachments()
                    }
                }
            } else {
                Button("Add Attachment", systemImage: "plus") {
                    isImporting = true
                }
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.item]) { result in
            importAttachment(result)
        }
        .alert("Attachment Error", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .sheet(item: $selectedAttachment) { selection in
            NavigationStack {
                DanceAttachmentReader(selection: selection)
            }
        }
        .quickLookPreview($previewURL)
        .onChange(of: previewURL) { oldURL, newURL in
            if newURL == nil, let oldURL {
                try? FileManager.default.removeItem(at: oldURL)
            }
        }
        .onDisappear {
            if let previewURL {
                try? FileManager.default.removeItem(at: previewURL)
            }
        }
        .id(danceID)
    }

    private func open(_ attachment: DanceAttachment) {
        if UTType(attachment.contentTypeIdentifier)?.conforms(to: .pdf) == true {
            selectedAttachment = AttachmentSelection(attachment)
        } else {
            do {
                let ext = UTType(attachment.contentTypeIdentifier)?.preferredFilenameExtension ?? "bin"
                let url = FileManager.default.temporaryDirectory
                    .appending(path: "\(UUID().uuidString).\(ext)")
                try attachment.pdfData.write(to: url, options: .atomic)
                previewURL = url
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    private func importAttachment(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard !data.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            let type = UTType(filenameExtension: url.pathExtension) ?? .data

            if let attachment {
                attachment.filename = url.lastPathComponent
                attachment.pdfData = data
                attachment.contentTypeIdentifier = type.identifier
                attachment.markupData = Data()
            } else {
                modelContext.insert(DanceAttachment(
                    danceID: danceID,
                    filename: url.lastPathComponent,
                    pdfData: data,
                    contentTypeIdentifier: type.identifier
                ))
            }

            for duplicate in attachments.dropFirst() {
                modelContext.delete(duplicate)
            }
            try modelContext.save()
        } catch {
            importError = error.localizedDescription
        }
    }

    private func removeAttachments() {
        for attachment in attachments {
            modelContext.delete(attachment)
        }
        try? modelContext.save()
    }
}

private struct AttachmentSelection: Identifiable {
    let danceID: Int
    let filename: String
    let data: Data
    let markupData: Data

    init(_ attachment: DanceAttachment) {
        danceID = attachment.danceID
        filename = attachment.filename
        data = attachment.pdfData
        markupData = attachment.markupData
    }

    var id: Int { danceID }
}

private struct DanceAttachmentReader: View {
    let selection: AttachmentSelection

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var penSize: CGFloat = 3
    @State private var penColor: MarkupColor = .red

    var body: some View {
        Group {
            if let document = PDFDocument(data: selection.data) {
                #if os(iOS)
                VStack(spacing: 8) {
                    HStack {
                        Picker("Pen size", selection: $penSize) {
                            Text("Fine").tag(CGFloat(2))
                            Text("Medium").tag(CGFloat(5))
                            Text("Broad").tag(CGFloat(9))
                        }
                        .pickerStyle(.segmented)
                        ForEach(MarkupColor.allCases) { color in
                            Button {
                                penColor = color
                            } label: {
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 22, height: 22)
                                    .overlay {
                                        if penColor == color {
                                            Circle().strokeBorder(.primary, lineWidth: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(color.rawValue.capitalized) pen")
                        }
                    }
                    .padding(.horizontal)
                    PDFMarkupView(
                        danceID: selection.danceID,
                        pdfData: selection.data,
                        markupData: selection.markupData,
                        modelContext: modelContext,
                        penColor: penColor.color,
                        penSize: penSize
                    )
                }
                #elseif os(macOS)
                PDFDocumentView(document: document)
                #else
                ContentUnavailableView("PDF Viewing Unavailable", systemImage: "doc.questionmark")
                #endif
            } else {
                ContentUnavailableView("PDF Unavailable", systemImage: "doc.questionmark")
            }
        }
        .navigationTitle(selection.filename)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }
}

private enum MarkupColor: String, CaseIterable, Identifiable {
    case black, red, blue, green

    var id: String { rawValue }
    var color: Color {
        switch self {
        case .black: .black
        case .red: .red
        case .blue: .blue
        case .green: .green
        }
    }
}

#if os(iOS)
import PencilKit
import UIKit

private struct PDFMarkupView: UIViewRepresentable {
    let danceID: Int
    let pdfData: Data
    let markupData: Data
    let modelContext: ModelContext
    let penColor: Color
    let penSize: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(danceID: danceID, markupData: markupData, modelContext: modelContext, penColor: penColor, penSize: penSize)
    }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.usePageViewController(false)
        view.isInMarkupMode = true
        view.pageOverlayViewProvider = context.coordinator
        context.coordinator.pdfView = view
        view.document = PDFDocument(data: pdfData)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        view.isInMarkupMode = true
        context.coordinator.updateTool(color: penColor, size: penSize)
    }

    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) {
        coordinator.flush()
        view.pageOverlayViewProvider = nil
    }

    @MainActor
    final class Coordinator: NSObject, PDFPageOverlayViewProvider, PKCanvasViewDelegate {
        let danceID: Int
        let modelContext: ModelContext
        weak var pdfView: PDFView?
        private var pageDrawings: [Int: Data]
        private var pageIndexes: [ObjectIdentifier: Int] = [:]
        private var canvases: [Int: PKCanvasView] = [:]
        private var saveWorkItem: DispatchWorkItem?
        private var penColor: Color
        private var penSize: CGFloat
        private var hasChanges = false

        init(danceID: Int, markupData: Data, modelContext: ModelContext, penColor: Color, penSize: CGFloat) {
            self.danceID = danceID
            self.modelContext = modelContext
            self.penColor = penColor
            self.penSize = penSize
            pageDrawings = (try? JSONDecoder().decode([PageDrawing].self, from: markupData))
                .map { Dictionary(uniqueKeysWithValues: $0.map { ($0.page, $0.data) }) } ?? [:]
        }

        func pdfView(_ pdfView: PDFView, overlayViewFor page: PDFPage) -> UIView? {
            let canvas = PKCanvasView()
            canvas.backgroundColor = .clear
            canvas.isOpaque = false
            canvas.isScrollEnabled = false
            canvas.drawingPolicy = .pencilOnly
            canvas.delegate = self
            let index = pdfView.document?.index(for: page) ?? NSNotFound
            if index != NSNotFound {
                pageIndexes[ObjectIdentifier(canvas)] = index
                canvases[index] = canvas
                if let data = pageDrawings[index], let drawing = try? PKDrawing(data: data) {
                    canvas.drawing = drawing
                }
            }
            updateTool(on: canvas)
            return canvas
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard let index = pageIndexes[ObjectIdentifier(canvasView)] else { return }
            if canvasView.drawing.strokes.isEmpty {
                pageDrawings[index] = nil
            } else {
                pageDrawings[index] = canvasView.drawing.dataRepresentation()
            }
            hasChanges = true
            saveWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in self?.flush() }
            saveWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
        }

        func updateTool(color: Color, size: CGFloat) {
            penColor = color
            penSize = size
            for canvas in canvases.values {
                updateTool(on: canvas)
            }
        }

        func flush() {
            saveWorkItem?.cancel()
            guard hasChanges else { return }
            let pages = pageDrawings.keys.sorted().map { PageDrawing(page: $0, data: pageDrawings[$0]!) }
            guard let data = try? JSONEncoder().encode(pages) else { return }
            let danceID = self.danceID
            let descriptor = FetchDescriptor<DanceAttachment>(
                predicate: #Predicate { $0.danceID == danceID },
                sortBy: [SortDescriptor(\.createdAt)]
            )
            guard let attachment = try? modelContext.fetch(descriptor).first else { return }
            attachment.markupData = data
            try? modelContext.save()
            hasChanges = false
        }

        private func updateTool(on canvas: PKCanvasView) {
            canvas.tool = PKInkingTool(.pen, color: UIColor(penColor), width: penSize)
        }
    }

    private struct PageDrawing: Codable {
        let page: Int
        let data: Data
    }
}
#elseif os(macOS)
import AppKit

private struct PDFDocumentView: NSViewRepresentable {
    let document: PDFDocument

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = document
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}
#endif
