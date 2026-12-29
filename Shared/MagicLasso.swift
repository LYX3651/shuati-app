import SwiftUI
import PencilKit

struct MagicLasso: View {
    let book: MathNotebook
    @Binding var isActive: Bool
    @Binding var formulaMode: Bool
    let didSend: () -> Void
    @State private var points: [CGPoint] = []
    @State private var selection: InkSelection?
    @State private var missed = false
    @State private var intent: InkIntent?
    @State private var showFormula = false

    private var outline: Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
            if selection != nil { path.closeSubpath() }
        }
    }

    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            if selection != nil || points.isEmpty {
                                selection = nil
                                missed = false
                                points = [value.startLocation]
                            }
                            if let p = points.last, hypot(p.x - value.location.x, p.y - value.location.y) > 1 {
                                points.append(value.location)
                            }
                        }
                        .onEnded { value in finish(points + [value.location]) })
                if !points.isEmpty {
                    outline.fill(Color.accentColor.opacity(0.09), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)
                    outline.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.3, lineCap: .round,
                                                                        lineJoin: .round, dash: [5, 5]))
                        .allowsHitTesting(false)
                }
                if selection != nil {
                    actions(in: g.size)
                } else if points.isEmpty {
                    Text(missed ? "圈内没有笔迹，请重新圈选" : "圈住算式或文字，松手后选择操作")
                        .font(.subheadline).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundColor(.white).padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Capsule().fill(Color.black.opacity(0.73)))
                        .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 12)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: g.size) { _ in
                if intent == nil { points = []; selection = nil }
            }
            #if DEBUG
            .onAppear {
                if Demo.name?.hasPrefix("magic") == true {
                    finish((0...64).map { i -> CGPoint in
                        let a = CGFloat(i) * .pi / 32
                        return CGPoint(x: 115 + 99 * cos(a), y: 59 + 45 * sin(a))
                    })
                }
            }
            #endif
        }
        .sheet(item: $intent, onDismiss: {
            isActive = false
            if showFormula { formulaMode = true }
        }) { item in
            if let selection = selection {
                MagicWorkbench(image: selection.image, mode: item, didSend: didSend,
                    pin: { book.pin($0, below: selection.anchor) },
                    insert: { source in
                        book.formula += (book.formula.isEmpty ? "" : "\\qquad ") + source
                        showFormula = true
                    })
            }
        }
    }

    private func finish(_ loop: [CGPoint]) {
        let canvas = book.canvas
        selection = InkSelection.make(drawing: canvas.drawing, points: loop,
                                      offset: canvas.contentOffset, zoom: canvas.zoomScale)
        missed = selection == nil
        points = missed ? [] : loop
    }

    private func actions(in size: CGSize) -> some View {
        let bounds = outline.boundingRect
        let width = max(1, min(size.width - 12, 300))
        let x = min(max(6 + width / 2, bounds.midX), size.width - width / 2 - 6)
        let below = bounds.maxY + 39
        let y = below <= size.height - 30 || bounds.minY < 70 ? below : bounds.minY - 39
        return HStack(spacing: 0) {
            ForEach(InkIntent.allCases) { action in
                Button(action: { intent = action }) {
                    HStack(spacing: 5) {
                        Image(systemName: action.icon)
                        Text(action.rawValue)
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundColor(action == .solve ? .white : .accentColor)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Capsule().fill(action == .solve ? Color.accentColor : Color.clear))
                    .contentShape(Rectangle())
                }.accessibilityLabel(Text(action.rawValue))
            }
        }
        .padding(4).frame(width: width)
        .background(Capsule().fill(Color(UIColor.systemBackground)))
        .overlay(Capsule().stroke(Color.accentColor.opacity(0.2)))
        .shadow(color: Color.black.opacity(0.17), radius: 9, y: 4)
        .position(x: x, y: max(30, min(y, size.height - 30)))
    }
}

struct MagicPins: View {
    @ObservedObject var book: MathNotebook
    @State private var opened: MathPin?

    var body: some View {
        GeometryReader { _ in
            ForEach(book.pins) { pin in
                PinCard(book: book, pin: pin).onTapGesture { opened = pin }
            }
        }
        .sheet(item: $opened) { pin in
            NavigationView {
                ScrollView { RichText(text: pin.text).padding() }
                    .navigationBarTitle("圈画笔记", displayMode: .inline)
                    .navigationBarItems(leading: Button("复制") { UIPasteboard.general.string = pin.text },
                                        trailing: Button("完成") { opened = nil })
            }.navigationViewStyle(StackNavigationViewStyle())
        }
    }
}

private struct PinCard: View {
    let book: MathNotebook
    let pin: MathPin
    @GestureState private var moving: CGSize = .zero

    private func update(_ edit: (inout MathPin) -> Void) {
        var next = book.pins
        guard let index = next.firstIndex(where: { $0.id == pin.id }) else { return }
        edit(&next[index])
        book.replacePins(next)
    }

    var body: some View {
        let offset = book.canvas.contentOffset
        let z = book.canvas.zoomScale
        return HStack(spacing: 7) {
            Image(systemName: "pin.fill").foregroundColor(.accentColor)
            Text(pin.text).font(.system(size: 15, weight: .medium)).lineLimit(3)
        }
        .padding(10).frame(maxWidth: 184)
        .background(RoundedRectangle(cornerRadius: 13).fill(Color(UIColor.systemBackground)))
        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.accentColor.opacity(0.28)))
        .shadow(color: Color.black.opacity(0.1), radius: 4, y: 2)
        .scaleEffect(pin.scale)
        .contextMenu {
            Button("放大") { update { $0.scale = min(1.5, $0.scale + 0.15) } }
            Button("缩小") { update { $0.scale = max(0.7, $0.scale - 0.15) } }
            Button("复制") { UIPasteboard.general.string = pin.text }
            Button("移除笔记") { book.replacePins(book.pins.filter { $0.id != pin.id }) }
        }
        .gesture(DragGesture(coordinateSpace: .global)
            .updating($moving) { v, state, _ in state = v.translation }
            .onEnded { v in
                update {
                    $0.point.x = max(10, $0.point.x + v.translation.width / z)
                    $0.point.y = max(10, $0.point.y + v.translation.height / z)
                }
            })
        .position(x: pin.point.x * z - offset.x + moving.width, y: pin.point.y * z - offset.y + moving.height)
    }
}
