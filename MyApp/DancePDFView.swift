import PDFKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DanceAttachmentsSection: View {
    let danceID: Int

    @Environment(\.modelContext) private var modelContext
    @Query private var attachments: [DanceAttachment]
    @State private var isImporting = false
    @State private var selectedAttachment: DanceAttachment?
    @State private var importError: String?

    init(danceID: Int) {
        self.danceID = danceID
        let id = danceID
        _attachments = Query(
            filter: #Predicate<DanceAttachment> { $0.danceID == id },
            sort: \DanceAttachment.createdAt
        )
    }

    var body: some View {
        Section("PDF Instructions") {
            ForEach(attachments) { attachment in
                Button {
                    selectedAttachment = attachment
                } label: {
                    Label(attachment.filename, systemImage: "doc.richtext")
                }
                .contextMenu {
                    Button("Delete PDF", systemImage: "trash", role: .destructive) {
                        modelContext.delete(attachment)
                    }
                }
            }
            Button("Add PDF", systemImage: "plus") {
                isImporting = true
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.pdf]) { result in
            importPDF(result)
        }
        .alert("Couldn't Import PDF", isPresented: Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .sheet(item: $selectedAttachment) { attachment in
            NavigationStack {
                DancePDFReader(attachment: attachment)
            }
        }
        .id(danceID)
    }

    private func importPDF(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard PDFDocument(data: data) != nil else {
                throw CocoaError(.fileReadCorruptFile)
            }
            modelContext.insert(DanceAttachment(
                danceID: danceID,
                filename: url.lastPathComponent,
                pdfData: data
            ))
            try modelContext.save()
        } catch {
            importError = error.localizedDescription
        }
    }
}

private struct DancePDFReader: View {
    let attachment: DanceAttachment

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var penSize: CGFloat = 3
    @State private var penColor: MarkupColor = .red

    var body: some View {
        Group {
            if let document = PDFDocument(data: attachment.pdfData) {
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
                        attachment: attachment,
                        modelContext: modelContext,
                        penColor: penColor.color,
                        penSize: penSize
                    )
                }
                #else
                #if os(macOS)
                PDFDocumentView(document: document)
                #else
                ContentUnavailableView("PDF Viewing Unavailable", systemImage: "doc.questionmark")
                #endif
                #endif
            } else {
                ContentUnavailableView("PDF Unavailable", systemImage: "doc.questionmark")
            }
        }
        .navigationTitle(attachment.filename)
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
    let attachment: DanceAttachment
    let modelContext: ModelContext
    let penColor: Color
    let penSize: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(attachment: attachment, modelContext: modelContext, penColor: penColor, penSize: penSize)
    }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.usePageViewController(false)
        view.document = PDFDocument(data: attachment.pdfData)
        view.pageOverlayViewProvider = context.coordinator
        context.coordinator.pdfView = view
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        context.coordinator.updateTool(color: penColor, size: penSize)
    }

    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) {
        coordinator.flush()
        view.pageOverlayViewProvider = nil
    }

    @MainActor
    final class Coordinator: NSObject, PDFPageOverlayViewProvider, PKCanvasViewDelegate {
        let attachment: DanceAttachment
        let modelContext: ModelContext
        weak var pdfView: PDFView?
        private var pageDrawings: [Int: Data]
        private var pageIndexes: [ObjectIdentifier: Int] = [:]
        private var canvases: [Int: PKCanvasView] = [:]
        private var saveWorkItem: DispatchWorkItem?
        private var penColor: Color
        private var penSize: CGFloat

        init(attachment: DanceAttachment, modelContext: ModelContext, penColor: Color, penSize: CGFloat) {
            self.attachment = attachment
            self.modelContext = modelContext
            self.penColor = penColor
            self.penSize = penSize
            pageDrawings = (try? JSONDecoder().decode([PageDrawing].self, from: attachment.markupData))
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
            let pages = pageDrawings.keys.sorted().map { PageDrawing(page: $0, data: pageDrawings[$0]!) }
            guard let data = try? JSONEncoder().encode(pages) else { return }
            attachment.markupData = data
            try? modelContext.save()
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
