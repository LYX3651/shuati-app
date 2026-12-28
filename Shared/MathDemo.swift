#if DEBUG
import SwiftUI
import PencilKit
import PDFKit

struct MathDemo<Content: View>: View {
    let name: String
    let content: (QuizSession) -> Content
    @StateObject private var session = QuizSession.mathFixture()

    var body: some View {
        if let width = Int(name.dropFirst(4)) {
            // Render the real SwiftUI view at the logical width first, then scale
            // for the screenshot. This is not iOS 14 runtime emulation.
            GeometryReader { g in
                let w = CGFloat(width)
                let h: CGFloat = width == 390 ? 780 : 980
                content(session).frame(width: w, height: h)
                    .scaleEffect(min(g.size.width / w, g.size.height / h))
                    .position(x: g.size.width / 2, y: g.size.height / 2)
            }
        } else {
            content(session)
        }
    }
}

extension Demo {
    @MainActor static func checkMath() -> Bool {
        let s = QuizSession.mathFixture()
        let ref = QRef(bankId: UUID().uuidString, questionId: "../same")
        let question = s.current
        let archive = MathArchive(ref, stem: question.stem)
        defer { MathArchive.remove(ref.bankId) }
        let source = "📐\\frac{□}{□}"
        guard MathKeys.slot(in: source, from: 0, wrap: false)?.location == 8,
              MathKeys.slot(in: source, from: 9, wrap: false)?.location == 11,
              MathKeys.slot(in: source, from: 14, wrap: true)?.location == 8,
              MathKeys.rows.allSatisfy({ $0.count == 10 }) else { return false }
        let points = [CGPoint(x: 20, y: 60), CGPoint(x: 120, y: 200)].map {
            PKStrokePoint(location: $0, timeOffset: 0, size: CGSize(width: 3, height: 3),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        let stroke = PKStroke(ink: PKInk(.pen, color: .black),
                              path: PKStrokePath(controlPoints: points, creationDate: Date()))
        let drawing = PKDrawing(strokes: [stroke])
        let first = MathNotebook(archive)
        first.canvas.drawing = drawing
        first.formula = source
        first.paper = .ruled
        first.flush()
        let second = MathNotebook(archive)
        guard second.canvas.drawing.strokes.count == 1, second.formula == source, second.paper == .ruled,
              !MathArchive(ref, stem: "replacement").exists,
              !MathArchive(QRef(bankId: ref.bankId, questionId: "two"), stem: question.stem).exists else { return false }
        second.formula = "x^2"
        second.flush()
        guard let old = second.history.first else { return false }
        second.restore(old)
        guard MathNotebook(archive).formula == source else { return false }
        do {
            for reveal in [false, true] {
                let file = try MathExport.make(question: question, image: nil, revealed: reveal,
                                               formula: source, drawing: drawing)
                defer { file.dispose() }
                guard let pdf = PDFDocument(url: file.url), pdf.pageCount == (reveal ? 3 : 2) else { return false }
            }
            for _ in 0..<8 {
                let book = MathNotebook(archive)
                book.formula = UUID().uuidString
                book.flush()
            }
            guard try archive.read().count == 6 else { return false }
            second.clear()
            return !archive.exists
        } catch { return false }
    }
}
#endif
