import SwiftUI

/// 彩纸 / 星光粒子爆发
struct ConfettiView: View {
    var trigger: Int
    var count: Int = 60
    var origin: UnitPoint = UnitPoint(x: 0.5, y: 0.35)
    var duration: Double = 2.2

    @State private var particles: [Particle] = []
    @State private var start = Date.distantPast
    @State private var active = false

    struct Particle {
        var angle: Double
        var speed: Double
        var spin: Double
        var size: CGSize
        var color: Color
        var shape: Int
    }

    private static let palette: [Color] = [Theme.accent, Theme.violet, Theme.pink, Theme.cyan, Theme.gold, Theme.correct]

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !active)) { ctx in
            Canvas { gc, size in
                let t = ctx.date.timeIntervalSince(start)
                guard t >= 0, t < duration else { return }
                let ox = size.width * origin.x
                let oy = size.height * origin.y
                let fade = max(0, 1 - t / duration)
                for p in particles {
                    let vx = cos(p.angle) * p.speed
                    let vy = sin(p.angle) * p.speed
                    let drag = 1 - min(t, 1.2) * 0.35
                    let x = ox + CGFloat(vx * t * drag)
                    let y = oy + CGFloat(vy * t * drag + 520 * t * t)
                    var g = gc
                    g.opacity = fade
                    g.translateBy(x: x, y: y)
                    g.rotate(by: .radians(p.spin * t))
                    let rect = CGRect(x: -p.size.width / 2, y: -p.size.height / 2, width: p.size.width, height: p.size.height)
                    switch p.shape {
                    case 0:
                        g.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(p.color))
                    case 1:
                        g.fill(Path(ellipseIn: rect), with: .color(p.color))
                    default:
                        g.fill(starPath(in: rect), with: .color(p.color))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in fire() }
    }

    private func fire() {
        particles = (0..<count).map { _ in
            Particle(angle: Double.random(in: -Double.pi...0) + Double.random(in: -0.3...0.3),
                     speed: Double.random(in: 260...720),
                     spin: Double.random(in: -10...10),
                     size: CGSize(width: Double.random(in: 6...12), height: Double.random(in: 8...16)),
                     color: ConfettiView.palette.randomElement() ?? .pink,
                     shape: Int.random(in: 0...2))
        }
        start = Date()
        active = true
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.1) {
            if Date().timeIntervalSince(start) >= duration { active = false }
        }
    }

    private func starPath(in rect: CGRect) -> Path {
        var path = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = max(rect.width, rect.height) / 1.4
        for i in 0..<10 {
            let radius = i.isMultiple(of: 2) ? r : r * 0.45
            let a = Double(i) * .pi / 5 - .pi / 2
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * radius, y: c.y + CGFloat(sin(a)) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

/// 顶部浮动提示（玻璃胶囊）
struct GlassToast: View {
    let notice: ImportNotice

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: notice.success ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(notice.success ? Theme.correct : Theme.wrong)
                .symbolEffect(.bounce, value: notice.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title).font(.headline)
                Text(notice.message).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .glassCard(22)
        .padding(.horizontal)
    }
}
