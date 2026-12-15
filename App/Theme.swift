import SwiftUI

enum Theme {
    static let accent = Color(red: 0.40, green: 0.42, blue: 1.00)
    static let violet = Color(red: 0.62, green: 0.38, blue: 1.00)
    static let pink = Color(red: 1.00, green: 0.42, blue: 0.66)
    static let cyan = Color(red: 0.20, green: 0.78, blue: 0.95)
    static let correct = Color(red: 0.18, green: 0.80, blue: 0.52)
    static let wrong = Color(red: 1.00, green: 0.33, blue: 0.40)
    static let gold = Color(red: 1.00, green: 0.78, blue: 0.20)

    static let heroGradient = LinearGradient(colors: [accent, violet, pink],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)

    static func typeColor(_ t: QuestionType) -> Color {
        switch t {
        case .single: return accent
        case .multiple: return violet
        case .judge: return cyan
        case .fill: return Color(red: 0.16, green: 0.70, blue: 0.62)
        case .essay: return Color(red: 0.96, green: 0.52, blue: 0.22)
        }
    }
}

// MARK: - 动态极光背景

struct AuroraBackground: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var settings = SettingsStore.shared
    var speed: Double = 0.35

    var body: some View {
        // 用 overlay 承载：光斑比屏幕宽，不能让它参与布局，否则会把同层界面撑出屏幕
        Color.clear
            .overlay {
                if settings.animatedBackground {
                    // 背景移动缓慢，30 帧足够流畅；界面滚动与动画仍按 120Hz 刷新
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                        layer(ctx.date.timeIntervalSinceReferenceDate * speed)
                    }
                } else {
                    layer(0.8)
                }
            }
            .clipped()
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }

    /// 用径向渐变代替实时模糊（blur 每帧都要离屏渲染，开销很大），并合并为单个图层
    private func layer(_ t: Double) -> some View {
        MeshGradient(width: 3, height: 3, points: points(t), colors: colors)
            .overlay {
            Circle()
                .fill(RadialGradient(colors: [Theme.pink.opacity(scheme == .dark ? 0.32 : 0.28), Theme.pink.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 210))
                .frame(width: 420, height: 420)
                .offset(x: CGFloat(cos(t * 0.8)) * 120, y: CGFloat(sin(t * 0.6)) * 220 - 120)
            }
            .overlay {
            Circle()
                .fill(RadialGradient(colors: [Theme.cyan.opacity(scheme == .dark ? 0.28 : 0.26), Theme.cyan.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 240))
                .frame(width: 480, height: 480)
                .offset(x: CGFloat(sin(t * 0.5)) * 140, y: CGFloat(cos(t * 0.7)) * 240 + 180)
        }
            .clipped()
            .drawingGroup()
    }

    private var colors: [Color] {
        if scheme == .dark {
            return [
                Color(red: 0.06, green: 0.05, blue: 0.20), Color(red: 0.16, green: 0.08, blue: 0.36), Color(red: 0.05, green: 0.10, blue: 0.28),
                Color(red: 0.20, green: 0.06, blue: 0.32), Color(red: 0.10, green: 0.12, blue: 0.42), Color(red: 0.30, green: 0.08, blue: 0.30),
                Color(red: 0.04, green: 0.14, blue: 0.26), Color(red: 0.14, green: 0.06, blue: 0.30), Color(red: 0.06, green: 0.04, blue: 0.16)
            ]
        }
        return [
            Color(red: 0.80, green: 0.86, blue: 1.00), Color(red: 0.93, green: 0.84, blue: 1.00), Color(red: 0.78, green: 0.93, blue: 1.00),
            Color(red: 1.00, green: 0.86, blue: 0.93), Color(red: 0.90, green: 0.90, blue: 1.00), Color(red: 0.84, green: 0.82, blue: 1.00),
            Color(red: 0.80, green: 0.95, blue: 0.96), Color(red: 0.96, green: 0.88, blue: 1.00), Color(red: 0.86, green: 0.88, blue: 1.00)
        ]
    }

    private func points(_ t: Double) -> [SIMD2<Float>] {
        let a = Float(sin(t)) * 0.18
        let b = Float(cos(t * 1.3)) * 0.18
        let c = Float(sin(t * 0.7 + 1)) * 0.15
        let d = Float(cos(t * 0.9 + 2)) * 0.15
        return [
            SIMD2(0, 0), SIMD2(0.5 + c, 0), SIMD2(1, 0),
            SIMD2(0, 0.5 + a), SIMD2(0.5 + b, 0.5 + a), SIMD2(1, 0.5 + d),
            SIMD2(0, 1), SIMD2(0.5 + d, 1), SIMD2(1, 1)
        ]
    }
}

// MARK: - 玻璃修饰

extension View {
    func glassCard(_ radius: CGFloat = 26, tint: Color? = nil, interactive: Bool = false) -> some View {
        var g = Glass.regular
        if let tint = tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return self.glassEffect(g, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    func glassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        var g = Glass.regular
        if let tint = tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return self.glassEffect(g, in: Capsule())
    }

    /// 入场动画：从下方淡入
    func appearAnimation(delay: Double = 0) -> some View {
        modifier(AppearModifier(delay: delay))
    }
}

struct AppearModifier: ViewModifier {
    let delay: Double
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 24)
            .scaleEffect(shown ? 1 : 0.96)
            .onAppear {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(delay)) { shown = true }
            }
    }
}

/// 按压缩放按钮样式
struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// 圆形玻璃按钮：尺寸固定，不受系统玻璃按钮内边距影响，窄屏也不会溢出
struct CircleGlassButton: View {
    let icon: String
    var size: CGFloat = 44
    var color: Color = .primary
    var bounce: Int = 0
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: bounce)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: Circle())
        .opacity(isEnabled ? 1 : 0.4)
    }
}

// MARK: - 抖动效果

struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 10
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * shakes * 2), y: 0))
    }
}

// MARK: - 进度环

struct RingView: View {
    var progress: Double
    var lineWidth: CGFloat = 10
    var colors: [Color] = [Theme.cyan, Theme.accent, Theme.violet, Theme.pink, Theme.cyan]

    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(AngularGradient(colors: colors, center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.accent.opacity(0.35), radius: 6)
        }
        .animation(.spring(response: 1.0, dampingFraction: 0.8), value: progress)
    }
}

struct GradientProgressBar: View {
    var progress: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(Theme.heroGradient)
                    .frame(width: max(height, geo.size.width * CGFloat(min(max(progress, 0), 1))))
                    .shadow(color: Theme.violet.opacity(0.4), radius: 4)
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
    }
}

// MARK: - 简易 Markdown 渲染

struct MarkdownText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private enum Block {
        case heading(String, Int)
        case bullet(String)
        case numbered(String, String)
        case paragraph(String)
        case divider
    }

    private var blocks: [Block] {
        var result: [Block] = []
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if line == "---" || line == "***" { result.append(.divider); continue }
            if line.hasPrefix("#") {
                let level = line.prefix(while: { $0 == "#" }).count
                let content = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                result.append(.heading(content, level))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("• ") {
                result.append(.bullet(String(line.dropFirst(2))))
            } else if let dot = line.firstIndex(of: "."), line[line.startIndex..<dot].allSatisfy({ $0.isNumber }),
                      line.distance(from: line.startIndex, to: dot) > 0, line.distance(from: line.startIndex, to: dot) <= 3 {
                let num = String(line[line.startIndex..<dot])
                let rest = line[line.index(after: dot)...].trimmingCharacters(in: .whitespaces)
                result.append(.numbered(num, rest))
            } else {
                result.append(.paragraph(line))
            }
        }
        return result
    }

    @ViewBuilder
    private func blockView(_ block: Block) -> some View {
        switch block {
        case .heading(let s, let level):
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.heroGradient)
                    .frame(width: 4, height: level <= 2 ? 20 : 16)
                inline(s)
                    .font(level <= 2 ? .title3.weight(.bold) : .headline)
            }
            .padding(.top, 6)
        case .bullet(let s):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(Theme.violet).frame(width: 6, height: 6).offset(y: -2)
                inline(s)
            }
        case .numbered(let n, let s):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(n + ".").font(.body.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.accent)
                inline(s)
            }
        case .paragraph(let s):
            inline(s)
        case .divider:
            Divider()
        }
    }

    private func inline(_ s: String) -> Text {
        if let attr = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(attr)
        }
        return Text(s)
    }
}

// MARK: - 题型徽章

struct TypeBadge: View {
    let type: QuestionType
    var body: some View {
        Text(type.title)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.typeColor(type).gradient))
    }
}
