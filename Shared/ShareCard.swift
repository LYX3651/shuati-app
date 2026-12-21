import SwiftUI
import UIKit
import Photos

/// 分享图可选的数据项；顺序即排版顺序，第一项放大为主卡片
enum ShareMetric: String, CaseIterable, Identifiable {
    case questions, duration, accuracy, streak, bank, exams, examAccuracy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .questions: return "今日刷题数"
        case .duration: return "今日学习时长"
        case .accuracy: return "今日正确率"
        case .streak: return "连续学习天数"
        case .bank: return "题库正确率进步（对比昨天）"
        case .exams: return "今日考试次数"
        case .examAccuracy: return "今日考试平均正确率"
        }
    }
}

enum ShareResolution: Int, CaseIterable, Identifiable {
    case low = 720, medium = 1080, high = 2160

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .low: return "低 720"
        case .medium: return "中 1080"
        case .high: return "高 2160"
        }
    }
}

struct ShareTile: Equatable {
    var label: String
    var value: String
    var unit: String
    var sub: String? = nil
    var wide = false
}

/// 在 1000×1000 的逻辑画布上排版，再按所选分辨率缩放输出，任何组合都按同一套网格对齐
enum ShareCard {
    static let canvas: CGFloat = 1000

    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    // MARK: 数据

    static func tiles(_ metrics: [ShareMetric], store: QuizStore, now: Date = Date()) -> [ShareTile] {
        let cal = Calendar.current
        let exams = store.exams.filter { cal.isDate($0.date, inSameDayAs: now) }
        return metrics.map { m -> ShareTile in
            switch m {
            case .questions:
                return ShareTile(label: "📝 今日刷题", value: "\(store.todayCount)", unit: "题")
            case .duration:
                let minutes = store.todayStudyMinutes
                if minutes < 60 { return ShareTile(label: "⏱️ 学习时长", value: "\(minutes)", unit: "分钟") }
                return ShareTile(label: "⏱️ 学习时长", value: String(format: "%.1f", Double(minutes) / 60), unit: "小时",
                                 sub: "\(minutes / 60) 小时 \(minutes % 60) 分")
            case .accuracy:
                let n = store.todayCount, c = store.todayCorrect
                if n == 0 { return ShareTile(label: "🎯 今日正确率", value: "—", unit: "", sub: "今天还没做题") }
                return ShareTile(label: "🎯 今日正确率", value: "\(Int((Double(c) / Double(n) * 100).rounded()))", unit: "%",
                                 sub: "答对 \(c) / \(n)")
            case .streak:
                return ShareTile(label: "🔥 连续学习", value: "\(store.streakDays)", unit: "天")
            case .bank:
                return bankTile(store.user.studyLog, now: now)
            case .exams:
                return ShareTile(label: "📋 今日考试", value: "\(exams.count)", unit: "次")
            case .examAccuracy:
                if exams.isEmpty { return ShareTile(label: "🏆 考试平均正确率", value: "—", unit: "", sub: "今天还没考试") }
                let avg = exams.reduce(0) { $0 + $1.accuracy } / Double(exams.count)
                let best = exams.map { $0.accuracy }.max() ?? 0
                return ShareTile(label: "🏆 考试平均正确率", value: "\(Int((avg * 100).rounded()))", unit: "%",
                                 sub: "共 \(exams.count) 次 · 最高 \(pct(best))")
            }
        }
    }

    /// 今天与昨天都练过的题库中，正确率提升最多的一本
    static func bankTile(_ log: [StudyLogEntry], now: Date) -> ShareTile {
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        var stats: [String: [Int]] = [:]   // 今日对、今日总、昨日对、昨日总
        for e in log where e.result == "right" || e.result == "wrong" {
            let d = Date(timeIntervalSince1970: Double(e.at) / 1000)
            let slot: Int
            if cal.isDate(d, inSameDayAs: now) { slot = 0 } else if cal.isDate(d, inSameDayAs: yesterday) { slot = 2 } else { continue }
            var s = stats[e.bank] ?? [0, 0, 0, 0]
            s[slot + 1] += 1
            if e.result == "right" { s[slot] += 1 }
            stats[e.bank] = s
        }
        let best = stats.compactMap { (bank, s) -> (String, Double, Double)? in
            guard s[1] > 0, s[3] > 0 else { return nil }
            return (bank, Double(s[0]) / Double(s[1]), Double(s[2]) / Double(s[3]))
        }.max { ($0.1 - $0.2) < ($1.1 - $1.2) }
        guard let b = best else {
            return ShareTile(label: "📈 题库进步", value: "—", unit: "", sub: "昨天和今天都练过同一题库后可对比", wide: true)
        }
        let delta = Int(((b.1 - b.2) * 100).rounded())
        return ShareTile(label: "📈 进步最大：\(b.0)", value: delta > 0 ? "+\(delta)" : "\(delta)", unit: "%",
                         sub: "正确率 昨天 \(pct(b.2)) → 今天 \(pct(b.1))", wide: true)
    }

    // MARK: 排版

    /// 第一项单独一行放大；其余普通项两两并排，落单的通栏；题库进步通栏放在最后。整体在内容区垂直居中。
    static func layout(_ tiles: [ShareTile]) -> [CGRect] {
        guard !tiles.isEmpty else { return [] }
        var rows: [[Int]] = [[0]]
        let rest = Array(1..<tiles.count)
        let normal = rest.filter { !tiles[$0].wide }
        var k = 0
        while k < normal.count {
            rows.append(Array(normal[k..<min(k + 2, normal.count)]))
            k += 2
        }
        for i in rest where tiles[i].wide { rows.append([i]) }

        let top: CGFloat = 180, bottom: CGFloat = 905, left: CGFloat = 60, right: CGFloat = 940, gap: CGFloat = 22
        let weights: [CGFloat] = rows.indices.map { $0 == 0 ? 1.45 : 1 }
        let gaps = gap * CGFloat(rows.count - 1)
        let unit = min((bottom - top - gaps) / weights.reduce(0, +), 240)
        let heights = weights.map { $0 * unit }
        var y = top + (bottom - top - heights.reduce(0, +) - gaps) / 2
        var rects = Array(repeating: CGRect.zero, count: tiles.count)
        for (r, row) in rows.enumerated() {
            let w = (right - left - gap * CGFloat(row.count - 1)) / CGFloat(row.count)
            for (c, i) in row.enumerated() {
                rects[i] = CGRect(x: left + CGFloat(c) * (w + gap), y: y, width: w, height: heights[r])
            }
            y += heights[r] + gap
        }
        return rects
    }

    // MARK: 绘制

    static func render(_ tiles: [ShareTile], size: Int, date: Date = Date()) -> UIImage {
        let px = CGFloat(size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: px, height: px), format: format).image { ctx in
            let cg = ctx.cgContext
            cg.scaleBy(x: px / canvas, y: px / canvas)
            drawBackground(cg)
            drawText("刷题 · 今日学习", font: font(44, .heavy, rounded: true), alpha: 1, at: CGPoint(x: 60, y: 58))
            drawText(dateFormatter.string(from: date), font: font(26, .medium), alpha: 0.85, at: CGPoint(x: 62, y: 116))
            if tiles.isEmpty {
                let f = font(34, .semibold)
                let s = "请至少选择一项数据"
                drawText(s, font: f, alpha: 0.9, at: CGPoint(x: (canvas - width(s, f)) / 2, y: 500 - f.lineHeight / 2))
            }
            let rects = layout(tiles)
            for (i, t) in tiles.enumerated() { drawTile(t, in: rects[i], hero: i == 0) }
            let foot = "每天进步一点点"
            let ff = font(22, .medium)
            drawText(foot, font: ff, alpha: 0.7, at: CGPoint(x: (canvas - width(foot, ff)) / 2, y: 940))
        }
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 EEEE"
        return f
    }()

    private static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        UIColor(red: r, green: g, blue: b, alpha: a).cgColor
    }

    private static func drawBackground(_ cg: CGContext) {
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [color(0.40, 0.42, 1.00), color(0.62, 0.38, 1.00), color(1.00, 0.42, 0.66)] as CFArray
        if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: canvas, y: canvas), options: [])
        }
        let glows: [(CGPoint, CGFloat)] = [(CGPoint(x: 860, y: 110), 340), (CGPoint(x: 110, y: 900), 300)]
        let glow = [color(1, 1, 1, 0.28), color(1, 1, 1, 0)] as CFArray
        if let g = CGGradient(colorsSpace: space, colors: glow, locations: [0, 1]) {
            for (c, r) in glows {
                cg.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
            }
        }
    }

    private static func font(_ size: CGFloat, _ weight: UIFont.Weight, rounded: Bool = false) -> UIFont {
        let f = UIFont.systemFont(ofSize: size, weight: weight)
        if rounded, let d = f.fontDescriptor.withDesign(.rounded) { return UIFont(descriptor: d, size: size) }
        return f
    }

    private static func width(_ s: String, _ f: UIFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: f]).width
    }

    private static func fit(_ s: String, _ f: UIFont, _ w: CGFloat) -> String {
        if width(s, f) <= w { return s }
        var t = s
        while !t.isEmpty && width(t + "…", f) > w { t.removeLast() }
        return t + "…"
    }

    private static func drawText(_ s: String, font: UIFont, alpha: CGFloat, at p: CGPoint) {
        (s as NSString).draw(at: p, withAttributes: [.font: font, .foregroundColor: UIColor.white.withAlphaComponent(alpha)])
    }

    private static func drawTile(_ t: ShareTile, in r: CGRect, hero: Bool) {
        let path = UIBezierPath(roundedRect: r, cornerRadius: min(40, r.height * 0.24))
        UIColor.white.withAlphaComponent(hero ? 0.26 : 0.17).setFill()
        path.fill()
        UIColor.white.withAlphaComponent(0.35).setStroke()
        path.lineWidth = 2
        path.stroke()

        let pad = min(36, r.height * 0.16)
        let inner = r.width - pad * 2
        let labelFont = font(max(18, min(hero ? 32 : 28, r.height * 0.14)), .semibold)
        drawText(fit(t.label, labelFont, inner), font: labelFont, alpha: 0.92, at: CGPoint(x: r.minX + pad, y: r.minY + pad))

        var bottom = r.maxY - pad
        if let sub = t.sub, r.height >= 150 {
            let f = font(labelFont.pointSize * 0.82, .medium)
            bottom -= f.lineHeight
            drawText(fit(sub, f, inner), font: f, alpha: 0.78, at: CGPoint(x: r.minX + pad, y: bottom))
            bottom -= 6
        }
        let top = r.minY + pad + labelFont.lineHeight

        // 数值字号随卡片高度变化，再按宽度收缩，保证不溢出
        var size: CGFloat = min((bottom - top) / 1.15, hero ? 180 : 130)
        var vf = font(size, .heavy, rounded: true)
        var uf = font(size * 0.36, .bold, rounded: true)
        func total() -> CGFloat { width(t.value, vf) + (t.unit.isEmpty ? 0 : size * 0.06 + width(t.unit, uf)) }
        while total() > inner && size > 20 {
            size *= 0.92
            vf = font(size, .heavy, rounded: true)
            uf = font(size * 0.36, .bold, rounded: true)
        }
        let vy = top + (bottom - top - vf.lineHeight) / 2
        drawText(t.value, font: vf, alpha: 1, at: CGPoint(x: r.minX + pad, y: vy))
        if !t.unit.isEmpty {
            let ux = r.minX + pad + width(t.value, vf) + size * 0.06
            drawText(t.unit, font: uf, alpha: 0.9, at: CGPoint(x: ux, y: vy + vf.ascender - uf.ascender))
        }
    }
}

enum PhotoSaver {
    /// 保存到系统相册，completion 在主线程回调，nil 表示成功
    static func save(_ image: UIImage, completion: @escaping (String?) -> Void) {
        guard let data = image.pngData() else { completion("图片生成失败"); return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion("没有相册权限，请在系统设置中允许「刷题」添加照片") }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }) { ok, error in
                DispatchQueue.main.async { completion(ok ? nil : (error?.localizedDescription ?? "保存失败")) }
            }
        }
    }
}

/// 两个 iOS 版本共用，仅使用 iOS 14 可用的 API
struct ShareCardView: View {
    @EnvironmentObject private var store: QuizStore
    @Environment(\.presentationMode) private var presentationMode
    @AppStorage("share.metrics") private var stored = ShareMetric.allCases.map { $0.rawValue }.joined(separator: ",")
    @AppStorage("share.resolution") private var resolution = ShareResolution.medium.rawValue
    @State private var preview: UIImage?
    @State private var saving = false
    @State private var message = ""
    @State private var showMessage = false

    private var selected: [ShareMetric] {
        let set = Set(stored.split(separator: ",").map(String.init))
        return ShareMetric.allCases.filter { set.contains($0.rawValue) }
    }

    private func binding(_ m: ShareMetric) -> Binding<Bool> {
        Binding(get: { selected.contains(m) }, set: { on in
            var s = Set(selected.map { $0.rawValue })
            if on { s.insert(m.rawValue) } else { s.remove(m.rawValue) }
            stored = ShareMetric.allCases.map { $0.rawValue }.filter { s.contains($0) }.joined(separator: ",")
        })
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack {
                        Spacer()
                        if let p = preview {
                            Image(uiImage: p)
                                .resizable()
                                .aspectRatio(1, contentMode: .fit)
                                .frame(maxWidth: 320)
                                .cornerRadius(18)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 6)
                }
                Section(header: Text("显示的数据"), footer: Text("第一项放大显示，其余自动排版。选择会被记住，下次可直接保存。")) {
                    ForEach(ShareMetric.allCases) { m in
                        Toggle(m.title, isOn: binding(m))
                    }
                }
                Section(header: Text("分辨率")) {
                    Picker("分辨率", selection: $resolution) {
                        ForEach(ShareResolution.allCases) { r in Text(r.title).tag(r.rawValue) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                Section {
                    Button(action: save) {
                        HStack {
                            Spacer()
                            if saving { ProgressView() } else { Label("保存到相册", systemImage: "square.and.arrow.down") }
                            Spacer()
                        }
                    }
                    .disabled(saving || selected.isEmpty)
                }
            }
            .navigationBarTitle("分享今日学习", displayMode: .inline)
            .navigationBarItems(trailing: Button("完成") { presentationMode.wrappedValue.dismiss() })
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear(perform: refresh)
        .onChange(of: stored) { _ in refresh() }
        .alert(isPresented: $showMessage) { Alert(title: Text(message)) }
    }

    private func refresh() {
        preview = ShareCard.render(ShareCard.tiles(selected, store: store), size: 600)
    }

    private func save() {
        let tiles = ShareCard.tiles(selected, store: store)
        let size = resolution
        saving = true
        DispatchQueue.global(qos: .userInitiated).async {
            let image = ShareCard.render(tiles, size: size)
            PhotoSaver.save(image) { error in
                saving = false
                message = error ?? "已保存到相册"
                showMessage = true
            }
        }
    }
}
