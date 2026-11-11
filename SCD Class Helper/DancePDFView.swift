import PDFKit
import QuickLook
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)
import UIKit
#endif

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
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Replace Attachment…", systemImage: "arrow.triangle.2.circlepath") {
                        isImporting = true
                    }
                    Button("Remove Attachment", systemImage: "trash", role: .destructive) {
                        removeAttachments()
                    }
                }
            } else {
                Button {
                    isImporting = true
                } label: {
                    Label("Add Attachment", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
        #if os(macOS)
        .sheet(item: $selectedAttachment) { selection in
            NavigationStack {
                DanceAttachmentReader(selection: selection)
            }
            .frame(minWidth: 600, minHeight: 700)
        }
        #else
        .fullScreenCover(item: $selectedAttachment) { selection in
            NavigationStack {
                DanceAttachmentReader(selection: selection)
            }
        }
        #endif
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
                Telemetry.shared.error("attachment.preview.failed", error)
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
            Telemetry.shared.error("attachment.import.failed", error)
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
    @State private var inkStyle: InkStyle = .pen
    @State private var markupHistory = MarkupHistory()

    var body: some View {
        Group {
            if let document = PDFDocument(data: selection.data) {
                #if os(iOS)
                VStack(spacing: 0) {
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        AttachmentMarkupToolbar(
                            penSize: $penSize,
                            penColor: $penColor,
                            inkStyle: $inkStyle,
                            history: markupHistory
                        )
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .background(.bar)
                    }
                    PDFMarkupView(
                        danceID: selection.danceID,
                        pdfData: selection.data,
                        markupData: selection.markupData,
                        modelContext: modelContext,
                        penColor: penColor,
                        penSize: penSize,
                        inkStyle: inkStyle,
                        history: markupHistory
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

private struct AttachmentMarkupToolbar: View {
    @Binding var penSize: CGFloat
    @Binding var penColor: MarkupColor
    @Binding var inkStyle: InkStyle
    let history: MarkupHistory

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: $penSize, in: 1...35, step: 1)
                .frame(width: 120)
                .accessibilityLabel("Brush size")
            Capsule()
                .fill(Color.primary)
                .frame(width: 30, height: min(max(penSize, 2), 24))
                .frame(width: 32, height: 36)

            Divider().frame(height: 28)

            ForEach(InkStyle.allCases) { style in
                Button {
                    inkStyle = style
                } label: {
                    Image(systemName: style.symbol)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(inkStyle == style ? Color.accentColor : Color.primary)
                        .frame(width: 34, height: 36)
                        .background {
                            if inkStyle == style {
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(Color.accentColor.opacity(0.12))
                            }
                        }
                    }
                .buttonStyle(.plain)
                .accessibilityLabel(style.label)
            }

            Divider().frame(height: 28)

            ForEach(MarkupColor.allCases) { color in
                Button {
                    penColor = color
                } label: {
                    Circle()
                        .fill(color.color)
                        .frame(width: 22, height: 22)
                        .overlay {
                            Circle().strokeBorder(
                                penColor == color ? Color.accentColor : (color == .white ? .gray : .clear),
                                lineWidth: penColor == color ? 2 : 1
                            )
                        }
                        .frame(width: 30, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(color.rawValue.capitalized) ink")
            }

            Divider().frame(height: 28)

            Button {
                history.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .frame(width: 30, height: 36)
            }
            .disabled(!history.canUndo)
            .accessibilityLabel("Undo")

            Button {
                history.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
                    .frame(width: 30, height: 36)
            }
            .disabled(!history.canRedo)
            .accessibilityLabel("Redo")
        }
        .frame(maxWidth: .infinity)
    }
}

private enum InkStyle: String, CaseIterable, Identifiable {
    case pen, highlighter

    var id: String { rawValue }
    var label: String { self == .pen ? "Pen" : "Highlighter" }
    var symbol: String { self == .pen ? "pencil.tip" : "highlighter" }
}

private enum MarkupColor: String, CaseIterable, Identifiable {
    case black, white, red, blue, green, yellow

    var id: String { rawValue }
    var rgb: (Double, Double, Double) {
        switch self {
        case .black: (0, 0, 0)
        case .white: (1, 1, 1)
        case .red: (1, 0.23, 0.19)
        case .blue: (0, 0.48, 1)
        case .green: (0.20, 0.78, 0.35)
        case .yellow: (1, 0.80, 0)
        }
    }

    var color: Color {
        let (red, green, blue) = rgb
        return Color(red: red, green: green, blue: blue)
    }
}

@Observable
@MainActor
private final class MarkupHistory {
    private(set) var canUndo = false
    private(set) var canRedo = false
    var performUndo: (() -> Void)?
    var performRedo: (() -> Void)?

    func undo() { performUndo?() }
    func redo() { performRedo?() }

    func update(canUndo: Bool, canRedo: Bool) {
        self.canUndo = canUndo
        self.canRedo = canRedo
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
    let penColor: MarkupColor
    let penSize: CGFloat
    let inkStyle: InkStyle
    let history: MarkupHistory

    func makeCoordinator() -> Coordinator {
        Coordinator(
            danceID: danceID,
            markupData: markupData,
            modelContext: modelContext,
            penColor: penColor,
            penSize: penSize,
            inkStyle: inkStyle,
            history: history
        )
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
        context.coordinator.updateTool(color: penColor, size: penSize, style: inkStyle)
    }

    static func dismantleUIView(_ view: PDFView, coordinator: Coordinator) {
        coordinator.flush()
        view.pageOverlayViewProvider = nil
        coordinator.history.performUndo = nil
        coordinator.history.performRedo = nil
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
        private var penColor: MarkupColor
        private var penSize: CGFloat
        private var inkStyle: InkStyle
        let history: MarkupHistory
        private var hasChanges = false

        init(
            danceID: Int,
            markupData: Data,
            modelContext: ModelContext,
            penColor: MarkupColor,
            penSize: CGFloat,
            inkStyle: InkStyle,
            history: MarkupHistory
        ) {
            self.danceID = danceID
            self.modelContext = modelContext
            self.penColor = penColor
            self.penSize = penSize
            self.inkStyle = inkStyle
            self.history = history
            pageDrawings = (try? JSONDecoder().decode([PageDrawing].self, from: markupData))
                .map { Dictionary(uniqueKeysWithValues: $0.map { ($0.page, $0.data) }) } ?? [:]
            super.init()
            history.performUndo = { [weak self] in self?.undo() }
            history.performRedo = { [weak self] in self?.redo() }
        }

        func pdfView(_ pdfView: PDFView, overlayViewFor page: PDFPage) -> UIView? {
            let canvas = PKCanvasView()
            canvas.backgroundColor = .clear
            canvas.isOpaque = false
            canvas.isScrollEnabled = false
            canvas.overrideUserInterfaceStyle = .light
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
            activeCanvas = canvasView
            refreshHistory()
            hasChanges = true
            saveWorkItem?.cancel()
            let workItem = DispatchWorkItem { [weak self] in self?.flush() }
            saveWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
        }

        func updateTool(color: MarkupColor, size: CGFloat, style: InkStyle) {
            penColor = color
            penSize = size
            inkStyle = style
            for canvas in canvases.values {
                updateTool(on: canvas)
            }
        }

        private weak var activeCanvas: PKCanvasView?

        private func undo() {
            activeCanvas?.undoManager?.undo()
            refreshHistory()
        }

        private func redo() {
            activeCanvas?.undoManager?.redo()
            refreshHistory()
        }

        private func refreshHistory() {
            history.update(
                canUndo: activeCanvas?.undoManager?.canUndo ?? false,
                canRedo: activeCanvas?.undoManager?.canRedo ?? false
            )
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
            let (red, green, blue) = penColor.rgb
            let color = UIColor(
                red: CGFloat(red),
                green: CGFloat(green),
                blue: CGFloat(blue),
                alpha: inkStyle == .highlighter ? 0.35 : 1
            )
            let type: PKInkingTool.InkType = inkStyle == .highlighter ? .marker : .pen
            canvas.tool = PKInkingTool(type, color: color, width: penSize)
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
