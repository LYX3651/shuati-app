import SwiftUI

/// iOS 14 counterpart to the main app's aurora and continuous glass surfaces.
struct LiteAurora: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        ZStack {
            Color(UIColor.systemGroupedBackground)
            LinearGradient(gradient: Gradient(colors: [
                LiteColor.accent.opacity(0.19), Color.pink.opacity(0.09),
                Color.blue.opacity(0.08), Color(UIColor.systemTeal).opacity(0.15)
            ]), startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(gradient: Gradient(colors: [Color.purple.opacity(scheme == .dark ? 0.21 : 0.13), .clear]),
                           center: .topTrailing, startRadius: 12, endRadius: 470)
        }.ignoresSafeArea()
    }
}

extension View {
    func liteGlass(_ radius: CGFloat = 21) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Color(UIColor.secondarySystemGroupedBackground).opacity(0.78)))
            .overlay(shape.stroke(Color.white.opacity(0.38), lineWidth: 0.8))
            .shadow(color: Color(red: 0.14, green: 0.16, blue: 0.40).opacity(0.065), radius: 10, y: 5)
    }
}
