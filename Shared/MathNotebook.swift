import SwiftUI
import PencilKit
import CryptoKit

enum PaperStyle: String, CaseIterable, Codable {
    case grid = "方格", ruled = "横线", blank = "白纸"
}

struct MathPage: Codable, Equatable {
    var ink: Data
    var formula: String
    var paper: PaperStyle
    var date: Date

    func matches(_ other: MathPage) -> Bool {
        ink == other.ink && formula == other.formula && paper == other.paper
    }
}

/// Local only. A replaced question with a reused ID must not inherit unrelated work.
struct MathArchive {
    private let url: URL

    private static func token(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func folder(_ bank: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MathNotes", isDirectory: true)
            .appendingPathComponent(token(bank), isDirectory: true)
    }

    init(_ ref: QRef, stem: String) {
        url = Self.folder(ref.bankId).appendingPathComponent(Self.token(ref.questionId + "\0" + stem) + ".plist")
    }

    static func remove(_ bank: String) { try? FileManager.default.removeItem(at: folder(bank)) }
    var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    func read() throws -> [MathPage] {
        guard exists else { return [] }
        return try PropertyListDecoder().decode([MathPage].self, from: Data(contentsOf: url))
    }

    func save(_ pages: [MathPage]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(Array(pages.prefix(6))).write(to: url, options: .atomic)
    }

    func clear() throws { if exists { try FileManager.default.removeItem(at: url) } }
}

private final class GridPaper: UIView {
    var offset = CGPoint.zero
    var zoom: CGFloat = 1
    var style: PaperStyle = .grid

    override func draw(_ rect: CGRect) {
        guard style != .blank, let ctx = UIGraphicsGetCurrentContext() else { return }
        let step = (style == .grid ? 24 : 32) * zoom
        guard step > 0 else { return }
        ctx.setStrokeColor(UIColor(red: 0.75, green: 0.81, blue: 0.92, alpha: 0.62).cgColor)
        ctx.setLineWidth(0.5)
        if style == .grid {
            for x in stride(from: -offset.x.truncatingRemainder(dividingBy: step), through: bounds.width, by: step) {
                ctx.move(to: CGPoint(x: x, y: 0))
                ctx.addLine(to: CGPoint(x: x, y: bounds.height))
            }
        }
        for y in stride(from: -offset.y.truncatingRemainder(dividingBy: step), through: bounds.height, by: step) {
            ctx.move(to: CGPoint(x: 0, y: y))
            ctx.addLine(to: CGPoint(x: bounds.width, y: y))
        }
        ctx.strokePath()
    }
}

private final class NoteCanvas: PKCanvasView {
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }
}

@MainActor
final class MathNotebook: NSObject, ObservableObject, PKCanvasViewDelegate {
    let surface = UIView()
    private let paperView = GridPaper()
    let canvas: PKCanvasView = NoteCanvas()
    private let archive: MathArchive
    private var baseline: [MathPage] = []
    private var pending: DispatchWorkItem?
    private var dirty = false
    private var unreadable = false
    private var paperHeight: CGFloat = 2400
    @Published var formula = "" { didSet { if formula != oldValue { changed() } } }
    @Published var paper = PaperStyle.grid {
        didSet {
            paperView.style = paper
            paperView.setNeedsDisplay()
            if paper != oldValue { changed() }
        }
    }
    @Published var message: String?
    @Published var erasing = false { didSet { applyTool() } }
    @Published var colorIndex = 0 { didSet { erasing = false } }
    @Published var thickness: CGFloat = 2.5 { didSet { erasing = false } }
    @Published var pencilOnly = false {
        didSet { canvas.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput }
    }
    @Published private(set) var history: [MathPage] = []
    static let inks: [UIColor] = [
        UIColor(red: 0.10, green: 0.14, blue: 0.24, alpha: 1),
        UIColor(red: 0.20, green: 0.34, blue: 0.94, alpha: 1),
        UIColor(red: 0.88, green: 0.19, blue: 0.31, alpha: 1)
    ]

    init(_ archive: MathArchive) {
        self.archive = archive
        super.init()
        surface.overrideUserInterfaceStyle = .light
        surface.backgroundColor = .white
        for view in [paperView as UIView, canvas] {
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.frame = surface.bounds
            view.isOpaque = false
            view.backgroundColor = .clear
            surface.addSubview(view)
        }
        paperView.contentMode = .redraw
        canvas.accessibilityLabel = "手写草稿纸"
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.drawingPolicy = .anyInput
        canvas.minimumZoomScale = 0.5
        canvas.maximumZoomScale = 4
        canvas.alwaysBounceVertical = true
        canvas.undoManager?.levelsOfUndo = 50
        applyTool()
        do {
            baseline = try archive.read()
            if let current = baseline.first {
                try load(current)
                history = Array(baseline.dropFirst())
            }
        } catch {
            unreadable = true
            message = "草稿读取失败，原文件已保留。清除本题演算后可重新保存。"
        }
        updateSize()
        canvas.delegate = self
    }

    private func load(_ page: MathPage) throws {
        let drawing = try PKDrawing(data: page.ink)
        canvas.drawing = drawing
        canvas.undoManager?.removeAllActions()
        formula = page.formula
        paper = page.paper
        paperView.style = page.paper
        canvas.setZoomScale(1, animated: false)
        canvas.setContentOffset(.zero, animated: false)
        updateSize()
    }

    private func applyTool() {
        if erasing {
            canvas.tool = PKEraserTool(.vector)
        } else {
            canvas.tool = PKInkingTool(.pen, color: Self.inks[colorIndex], width: thickness)
        }
    }

    // PencilKit's scroll area uses scaled coordinates. Extend it before reaching the edge.
    private func updateSize() {
        let z = max(canvas.zoomScale, 0.5)
        let ink = canvas.drawing.bounds
        let extent = ink.isNull ? .zero : CGPoint(x: ink.maxX, y: ink.maxY)
        paperHeight = max(paperHeight, extent.y + 800)
        let size = CGSize(width: max(1024, extent.x + 50) * z, height: paperHeight * z)
        if canvas.contentSize != size { canvas.contentSize = size }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        paperView.offset = scrollView.contentOffset
        paperView.setNeedsDisplay()
        if !scrollView.isZooming && scrollView.bounds.maxY > paperHeight * scrollView.zoomScale - 250 {
            paperHeight += 1600
            updateSize()
        }
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        paperView.zoom = scrollView.zoomScale
        paperView.offset = scrollView.contentOffset
        paperView.setNeedsDisplay()
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) { changed() }
    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) { changed() }

    private func changed() {
        guard canvas.delegate != nil else { return }
        dirty = true
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.flush() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work)
    }

    func flush() {
        pending?.cancel()
        pending = nil
        guard dirty, !unreadable else { return }
        updateSize()
        let drawing = canvas.drawing
        if baseline.isEmpty && drawing.bounds.isNull && formula.isEmpty && paper == .grid {
            dirty = false
            return
        }
        let page = MathPage(ink: drawing.dataRepresentation(), formula: formula, paper: paper, date: Date())
        // One previous version per visit, not one per pen stroke.
        let same = baseline.first.map { page.matches($0) } ?? false
        let pages = same ? baseline : [page] + Array(baseline.prefix(5))
        do {
            try archive.save(pages)
            history = Array(pages.dropFirst())
            dirty = false
        } catch { message = "演算保存失败：\(error.localizedDescription)" }
    }

    func restore(_ page: MathPage) {
        flush()
        guard !dirty else { return }
        do {
            baseline = try archive.read()
            try load(page)
            changed()
            flush()
        } catch { message = "这个版本无法读取。" }
    }

    func clear() {
        do {
            try archive.clear()
            baseline = []
            history = []
            unreadable = false
            canvas.drawing = PKDrawing()
            canvas.undoManager?.removeAllActions()
            canvas.setContentOffset(.zero, animated: false)
            formula = ""
            paper = .grid
            dirty = false
            pending?.cancel()
        } catch { message = error.localizedDescription }
    }
}

struct MathCanvas: UIViewRepresentable {
    let book: MathNotebook
    func makeUIView(context: Context) -> UIView { book.surface }
    func updateUIView(_ view: UIView, context: Context) {}
}
