import SwiftUI
import UIKit

/// Frames are driven by the display clock, not by an artificial delay in app startup.
private final class LaunchClock: NSObject, ObservableObject {
    static let duration: CFTimeInterval = 0.75
    private static var played = false
    @Published private(set) var progress: Double = 0
    private var link: CADisplayLink?
    private var start: CFTimeInterval?

    func begin() {
        guard link == nil else { return }
        guard !Self.played else { finish(); return }
        Self.played = true
        let display = CADisplayLink(target: self, selector: #selector(frame(_:)))
        display.add(to: .main, forMode: .common)
        link = display
    }

    @objc private func frame(_ display: CADisplayLink) {
        if start == nil { start = display.timestamp }
        let elapsed = display.timestamp - (start ?? display.timestamp)
        if elapsed >= Self.duration { finish() }
        else { progress = elapsed / Self.duration }
    }

    func finish() {
        link?.invalidate()
        link = nil
        progress = 1
    }
}

struct OpeningAnimation: View {
    @StateObject private var clock = LaunchClock()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if clock.progress < 1 {
                LaunchArtwork(progress: clock.progress, reduced: reduceMotion)
                    .accessibilityHidden(true)
                    .onAppear { clock.begin() }
                    .onDisappear { if clock.progress < 1 { clock.finish() } }
            }
        }
    }
}

struct LaunchArtwork: View {
    let progress: Double
    var reduced = false
    @Environment(\.colorScheme) private var scheme
    private let violet = Color(red: 0.50, green: 0.31, blue: 0.98)

    private func phase(_ a: Double, _ b: Double) -> Double {
        let x = min(1, max(0, (progress - a) / (b - a)))
        return x * x * (3 - 2 * x)
    }

    var body: some View {
        let dark = scheme == .dark
        let base = dark ? Color(red: 0.055, green: 0.055, blue: 0.15) : Color(red: 0.96, green: 0.965, blue: 1)
        let enter = reduced ? 1 : phase(0, 0.42)
        let exit = phase(0.73, 1)
        ZStack {
            base
            RadialGradient(gradient: Gradient(colors: [Color.blue.opacity(0.28), .clear]),
                           center: .topLeading, startRadius: 0, endRadius: 540)
            RadialGradient(gradient: Gradient(colors: [Color.pink.opacity(0.21), .clear]),
                           center: .bottomTrailing, startRadius: 0, endRadius: 480)
            ZStack {
                Circle().fill(violet.opacity(0.12)).frame(width: 260, height: 260).blur(radius: 55)
                ForEach(0..<2, id: \.self) { i in
                    let diameter = CGFloat(212 + 66 * i)
                    Circle().stroke(violet.opacity(i == 0 ? 0.12 : 0.07), lineWidth: 1)
                        .frame(width: diameter, height: diameter)
                        .scaleEffect(CGFloat(0.76 + 0.24 * enter))
                }
                mark
                    .scaleEffect(CGFloat(0.8 + enter * 0.2))
                    .rotationEffect(.degrees(-7 * (1 - enter)))
                    .offset(y: CGFloat(12 * (1 - enter)))
                Text("刷题").tracking(4).font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundColor(dark ? .white : Color(red: 0.14, green: 0.13, blue: 0.29))
                    .offset(x: 2, y: CGFloat(184 - 12 * enter)).opacity(enter)
            }.offset(y: -40)
        }.ignoresSafeArea().compositingGroup().opacity(1 - exit)
    }

    private var mark: some View {
        let star = reduced ? 1 : phase(0.32, 0.62)
        let check = reduced ? 1 : phase(0.21, 0.52)
        let fill = LinearGradient(gradient: Gradient(colors: [Color(red: 0.34, green: 0.65, blue: 1),
                                      violet, Color(red: 0.85, green: 0.40, blue: 0.94)]),
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        return ZStack {
            RoundedRectangle(cornerRadius: 27, style: .continuous).fill(fill)
                .overlay(RoundedRectangle(cornerRadius: 27, style: .continuous).stroke(Color.white.opacity(0.68), lineWidth: 1.5))
                .frame(width: 108, height: 120).shadow(color: violet.opacity(0.33), radius: 19, y: 13)
            VStack(spacing: 9) {
                ForEach(0..<3, id: \.self) { i in
                    let reveal = reduced ? 1 : phase(0.04 + 0.06 * Double(i), 0.33 + 0.06 * Double(i))
                    Capsule().fill(Color.white.opacity(i == 1 ? 1 : 0.84)).frame(width: 76, height: 17)
                        .scaleEffect(x: CGFloat(0.4 + 0.6 * reveal), y: 1, anchor: .leading)
                        .opacity(0.25 + 0.75 * reveal)
                }
            }
            HStack(spacing: 5) {
                ZStack {
                    Circle().fill(Color(red: 0.11, green: 0.78, blue: 0.56))
                    Path { p in
                        p.move(to: CGPoint(x: 3, y: 6.2))
                        p.addLine(to: CGPoint(x: 5.3, y: 8.4))
                        p.addLine(to: CGPoint(x: 9, y: 3.7))
                    }.trim(from: 0, to: CGFloat(check))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 1.65, lineCap: .round, lineJoin: .round))
                }.frame(width: 12, height: 12)
                Capsule().fill(violet).frame(width: 43, height: 4)
                    .scaleEffect(x: CGFloat(check), y: 1, anchor: .leading)
            }.offset(x: -4).opacity(check)
            Image(systemName: "star.fill").font(.system(size: 32)).foregroundColor(Color(red: 1, green: 0.79, blue: 0.22))
                .shadow(color: .orange.opacity(0.25), radius: 5, y: 3)
                .rotationEffect(.degrees(-28 + 40 * star)).scaleEffect(CGFloat(star)).offset(x: 48, y: -53)
        }
    }
}
