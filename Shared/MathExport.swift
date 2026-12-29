import UIKit
import PencilKit
import CoreText

struct MathExport: Identifiable {
    let id = UUID()
    let url: URL

    /// Always pair the original option order with the original explanation. Keep
    /// formulas as selectable TeX in the PDF, even when a template is unfinished.
    static func make(question: Question, image: UIImage?, revealed: Bool, formula: String,
                     drawing: PKDrawing, pins: [MathPin] = []) throws -> MathExport {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("数学演算.pdf")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let region = CGRect(x: 38, y: 64, width: 519, height: 732)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        try renderer.writePDF(to: file) { context in
            var number = 0
            func begin(_ title: String) {
                number += 1
                context.beginPage()
                let header = "刷题   /   \(title)      ·      \(number)"
                (header as NSString).draw(at: CGPoint(x: 38, y: 26), withAttributes: [
                    .font: UIFont.boldSystemFont(ofSize: 15), .foregroundColor: UIColor.systemIndigo
                ])
            }
            func prose(_ value: String, _ title: String) {
                let style = NSMutableParagraphStyle()
                style.lineSpacing = 6
                style.paragraphSpacing = 8
                style.lineBreakMode = .byCharWrapping
                let text = NSAttributedString(string: value, attributes: [
                    .font: UIFont.systemFont(ofSize: 15), .paragraphStyle: style, .foregroundColor: UIColor.black
                ])
                let setter = CTFramesetterCreateWithAttributedString(text)
                var offset = 0
                while offset < text.length {
                    begin(title)
                    let ctx = context.cgContext
                    ctx.saveGState()
                    ctx.translateBy(x: region.minX, y: region.maxY)
                    ctx.scaleBy(x: 1, y: -1)
                    ctx.textMatrix = .identity
                    let path = CGPath(rect: CGRect(origin: .zero, size: region.size), transform: nil)
                    let frame = CTFramesetterCreateFrame(setter, CFRange(location: offset, length: 0), path, nil)
                    CTFrameDraw(frame, ctx)
                    ctx.restoreGState()
                    let shown = CTFrameGetVisibleStringRange(frame).length
                    guard shown > 0 else { break }
                    offset += shown
                }
            }
            var parts = [question.stem] + question.options.map { "\($0.key).  \($0.text)" }
            if !formula.isEmpty { parts += ["\n我的公式（LaTeX）", formula] }
            if !pins.isEmpty { parts += ["\n圈画笔记"] + pins.map(\.text) }
            prose(parts.joined(separator: "\n"), "原题与公式")
            if let image = image, image.size.width > 0, image.size.height > 0 {
                begin("题图")
                let factor = min(region.width / image.size.width, region.height / image.size.height)
                image.draw(in: CGRect(origin: region.origin,
                                      size: CGSize(width: image.size.width * factor, height: image.size.height * factor)))
            }
            let bounds = drawing.bounds.insetBy(dx: -14, dy: -14)
            if !drawing.bounds.isNull && !bounds.isEmpty {
                let width = max(600, bounds.width)
                let height = width * region.height / region.width
                var y = bounds.minY
                while y < bounds.maxY {
                    autoreleasepool {
                        begin("手写演算")
                        let slice = CGRect(x: bounds.minX, y: y, width: width, height: height)
                        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
                            drawing.image(from: slice, scale: 1440 / width).draw(in: region)
                        }
                    }
                    y += height
                }
            }
            if revealed {
                let answer = question.type.isSubjective ? question.referenceAnswer : question.answerDisplay
                var notes = "参考答案：\(answer)"
                if let e = question.explanation, !e.isEmpty { notes += "\n\n解析\n\(e)" }
                prose(notes, "答案与解析")
            }
        }
        return MathExport(url: file)
    }

    func dispose() { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}
