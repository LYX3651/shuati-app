#if DEBUG
import SwiftUI
import PencilKit
import PDFKit

struct MathDemo<Content: View>: View {
    let name: String
    let content: (QuizSession) -> Content
    @StateObject private var session = QuizSession.mathFixture()

    var body: some View {
        if let width = Int(name.drop(while: { $0.isLetter })) {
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
    // Both the lenient importer and the strict Codable backup path must preserve
    // the declaration. Identical question IDs and math-like text are not signals.
    private static func checkCalculationBanks() throws -> Bool {
        let item = #"{"id":"q","type":"fill","stem":"$1+2=$ ____","answer":"3","requiresCalculation":true}"#
        func bank(_ id: String, _ value: String?) throws -> QuestionBank {
            let flag = value.map { ",\"requiresCalculation\":\($0)" } ?? ""
            let json = "{\"id\":\"\(id)\",\"title\":\"数学\",\"items\":[\(item)]\(flag)}"
            let parsed = try BankParser.parse(data: Data(json.utf8), fallbackTitle: "测试")
            let saved = try BankParser.makeEncoder().encode(parsed)
            return try BankParser.makeDecoder().decode(QuestionBank.self, from: saved)
        }
        let legacy = try bank("legacy", nil)
        let enabled = try bank("enabled", "true")
        let plain = try bank("plain", "false")
        guard legacy.requiresCalculation == nil, enabled.requiresCalculation == true,
              plain.requiresCalculation == false else { return false }
        for invalid in ["1", "\"true\"", "null"] {
            let malformed = try bank("invalid", invalid)
            guard malformed.requiresCalculation != true else { return false }
        }
        let array = try BankParser.parse(data: Data("[\(item)]".utf8), fallbackTitle: "数学")
        guard array.requiresCalculation != true else { return false }

        let store = QuizStore(fixtureBanks: [legacy, enabled, plain])
        let refs = [enabled, legacy, plain].map { QRef(bankId: $0.id, questionId: "q") }
        guard let quiz = store.makeSession(bankId: nil, mode: .custom, refs: refs),
              quiz.allowsCalculation, !quiz.mathMode else { return false }
        quiz.mathMode = true
        guard quiz.mathMode, quiz.next(), !quiz.allowsCalculation, !quiz.mathMode else { return false }
        quiz.jump(to: 0)
        guard quiz.mathMode else { return false }
        quiz.restart(with: [refs[2]])
        quiz.mathMode = true
        return !quiz.allowsCalculation && !quiz.mathMode
    }

    static var magicDrawing: PKDrawing {
        // Real PencilKit strokes, including an unselected line below the expression.
        let paths: [[(Int, Int)]] = [
            [(38,52),(46,46),(52,42),(51,57),(50,78)],
            [(68,49),(69,41),(83,40),(91,49),(85,59),(66,78),(93,77)],
            [(109,60),(122,59),(137,59)], [(124,46),(123,60),(123,73)],
            [(155,42),(169,43),(187,42),(178,57),(169,79)],
            [(40,198),(100,198),(190,198)]
        ]
        return PKDrawing(strokes: paths.map { path in
            let points = path.enumerated().map { index, pair in
                PKStrokePoint(location: CGPoint(x: pair.0, y: pair.1), timeOffset: Double(index) * 0.05,
                              size: CGSize(width: 3, height: 3), opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
            }
            return PKStroke(ink: PKInk(.pen, color: .systemIndigo),
                            path: PKStrokePath(controlPoints: points, creationDate: Date()))
        })
    }

    @MainActor private static func checkMagic() -> Bool {
        for (source, expected) in [("(12+3)×4÷2=", "30"), ("-2^2", "-4"), ("2^3^2", "512"),
                                   ("√81+2³", "17"), ("50% × 6", "3"), ("１２＋７", "19"),
                                   ("sin(π/2)", "1"), ("2^-2", "0.25")] {
            guard (try? InkCalculation.solve(source).value) == expected else {
                log("failed calculation: " + source); return false
            }
        }
        for invalid in ["3/0", "sqrt(-4)", "2a+3", "3 4", "2=3", "1+",
                        String(repeating: "-", count: 100) + "1", String(repeating: "1", count: 4097)] {
            guard (try? InkCalculation.solve(invalid)) == nil else { return false }
        }
        let ink = magicDrawing
        let loop = [CGPoint(x: 10, y: 30), CGPoint(x: 390, y: 30),
                    CGPoint(x: 390, y: 180), CGPoint(x: 10, y: 180)]
        guard let pick = InkSelection.make(drawing: ink, points: loop, offset: CGPoint(x: 10, y: 10), zoom: 2),
              pick.anchor.y < 100, let png = pick.image.pngData() else { return false }
        // The triangular path's bounding box touches the top-left stroke; its interior does not.
        let empty = [CGPoint.zero, CGPoint(x: 60, y: 0), CGPoint(x: 0, y: 50)]
        guard InkSelection.make(drawing: ink, points: empty, offset: .zero, zoom: 1) == nil else { return false }
        return (try? checkVisionRequests(png)) == true
    }

    /// Decode the final HTTP bodies (not just pre-serialization message dictionaries).
    /// These checks never open a connection or use stored settings/credentials.
    private static func checkVisionRequests(_ png: Data) throws -> Bool {
        var provider = AIProvider(baseURL: "https://api.ikuncode.ai/v1/", model: "claude-opus-5-6", apiKey: "fixture")
        func build(_ channel: InkChannel, probe: Bool = false) throws -> URLRequest {
            try channel.request(provider: provider, png: png, prompt: .solve, question: "QUESTION",
                                temperature: 0.4, effort: "medium", probe: probe)
        }
        func parts(_ request: URLRequest) throws -> [[String: Any]]? {
            guard let body = request.httpBody,
                  let json = try JSONSerialization.jsonObject(with: body) as? [String: Any],
                  json["model"] as? String == provider.model,
                  let messages = json["messages"] as? [[String: Any]],
                  messages.last?["role"] as? String == "user" else { return nil }
            return messages.last?["content"] as? [[String: Any]]
        }
        let native = try build(.messages)
        guard InkChannel.preferred(for: provider) == .messages, native.httpMethod == "POST",
              native.url?.absoluteString == "https://api.ikuncode.ai/v1/messages",
              native.value(forHTTPHeaderField: "x-api-key") == "fixture",
              native.value(forHTTPHeaderField: "anthropic-version") != nil,
              let blocks = try parts(native), blocks.count == 2,
              blocks.first?["type"] as? String == "image",
              let source = blocks.first?["source"] as? [String: String],
              source["type"] == "base64", source["media_type"] == "image/png",
              let encoded = source["data"], Data(base64Encoded: encoded) == png,
              let instruction = blocks.last?["text"] as? String, instruction.contains("QUESTION"),
              let test = try parts(build(.messages, probe: true))?.last?["text"] as? String,
              !test.contains("QUESTION") else { return false }

        provider.baseURL = "https://example.org/proxy/v1"
        let chat = try build(.chat)
        let text = InkPrompt.read.messages(text: "typed", question: "")
        guard InkChannel.preferred(for: provider) == .chat,
              chat.url?.absoluteString == "https://example.org/proxy/v1/chat/completions",
              let openAI = try parts(chat), openAI.count == 2,
              let item = openAI.last?["image_url"] as? [String: String],
              item["url"] == "data:image/png;base64," + png.base64EncodedString(),
              let plain = text.last?["content"] as? String, plain.contains("typed"),
              !plain.contains("image_url") else { return false }
        provider.baseURL += "/chat/completions"
        guard try build(.messages).url?.path == "/proxy/v1/messages" else { return false }
        provider.baseURL = "https://api.ikuncode.ai/v1"
        provider.model = "another-model"
        guard InkChannel.preferred(for: provider) == .chat else { return false }
        let delta = InkChannel.visibleText(["type": "content_block_delta",
                                           "delta": ["type": "text_delta", "text": "19"]])
        let full = InkChannel.visibleText(["content": [["type": "thinking", "thinking": "hidden"],
                                                       ["type": "text", "text": "19"]]])
        let thought = InkChannel.visibleText(["type": "content_block_delta",
                                             "delta": ["type": "thinking_delta", "thinking": "hidden"]])
        return delta == "19" && full == "19" && thought == nil &&
            InkChannel.reportsMissingImage("我没有收到需要辨认的学习材料，这条消息里没有图片。") &&
            InkChannel.reportsMissingImage("NO_IMAGE") &&
            !InkChannel.reportsMissingImage("图片里的算式是 12+7，结果为 19。")
    }

    @MainActor static func checkMath() -> Bool {
        guard checkMagic() else { return false }
        guard (try? checkCalculationBanks()) == true else { return false }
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
        first.pin("19", below: CGPoint(x: 110, y: 80))
        first.formula = source
        first.paper = .ruled
        first.flush()
        let second = MathNotebook(archive)
        guard second.pins.first?.text == "19", second.canvas.drawing.strokes.count == 1, second.formula == source, second.paper == .ruled,
              !MathArchive(ref, stem: "replacement").exists,
              !MathArchive(QRef(bankId: ref.bankId, questionId: "two"), stem: question.stem).exists else { return false }
        second.replacePins([])
        second.formula = "x^2"
        second.flush()
        guard let old = second.history.first else { return false }
        second.restore(old)
        guard MathNotebook(archive).formula == source, MathNotebook(archive).pins.first?.text == "19" else { return false }
        do {
            for reveal in [false, true] {
                let file = try MathExport.make(question: question, image: nil, revealed: reveal,
                                               formula: source, drawing: drawing, pins: second.pins)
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
