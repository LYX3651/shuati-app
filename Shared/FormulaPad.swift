import SwiftUI

// Default closed: a new screen must supply the source bank's declaration.
private struct CalculationEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

private struct FormulaBankKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    var formulaBank: String? {
        get { self[FormulaBankKey.self] }
        set { self[FormulaBankKey.self] = newValue }
    }
    var calculationEnabled: Bool {
        get { self[CalculationEnabledKey.self] }
        set { self[CalculationEnabledKey.self] = newValue }
    }
}

extension View {
    func mathBank(_ ref: QRef, enabled: Bool) -> some View {
        environment(\.calculationEnabled, enabled).environment(\.formulaBank, enabled ? ref.bankId : nil)
    }
}

// Only question stems and options opt in. Explanations and grading data never
// look up a formatting overlay, even if their text happens to match a stem.
struct FormulaFieldText: View {
    @Environment(\.formulaBank) private var bank
    @ObservedObject private var library = FormulaLibrary.shared
    let original: String
    let size: CGFloat

    init(_ original: String, size: CGFloat = 17) {
        self.original = original
        self.size = size
    }

    var body: some View {
        let formatted = bank.flatMap { library.layouts($0)[original] }
        MathText(formatted ?? original, size: size, literal: formatted != nil)
    }
}

/// Ordinary banks stay native; only math-marked fields start the offline KaTeX renderer.
struct MathText: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.calculationEnabled) private var enabled
    @State private var height: CGFloat = 1
    let source: String
    var size: CGFloat = 17
    var literal: Bool
    init(_ source: String, size: CGFloat = 17, literal: Bool = false) {
        self.literal = literal
        self.source = source
        self.size = size
    }

    var body: some View {
        if enabled && (source.contains("\\(") || source.contains("\\[") || source.contains("\\begin{")
            || source.filter({ $0 == "$" }).count >= 2) {
            ZStack(alignment: .topLeading) {
                if height <= 1 { Text(verbatim: source) }
                RichTextWebView(text: source, streaming: false, fontSize: size, dark: scheme == .dark, height: $height, literal: literal)
                    .frame(height: max(1, height)).opacity(height > 1 ? 1 : 0)
            }.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(verbatim: source)
        }
    }
}

enum MathKeys {
    static let titles = ["常用", "函数", "微积分", "矩阵"]
    static let rows: [[(String, String)]] = [
        [("分数", "\\frac{□}{□}"), ("√", "\\sqrt{□}"), ("x²", "^{2}"), ("xⁿ", "^{□}"), ("xₙ", "_{□}"),
         ("π", "\\pi "), ("±", "\\pm "), ("×", "\\times "), ("÷", "\\div "), ("( )", "\\left(□\\right)")],
        [("sin", "\\sin(□)"), ("cos", "\\cos(□)"), ("tan", "\\tan(□)"), ("ln", "\\ln(□)"), ("log", "\\log_{□}(□)"),
         ("θ", "\\theta "), ("α", "\\alpha "), ("β", "\\beta "), ("eˣ", "e^{□}"), ("|x|", "\\left|□\\right|")],
        [("∫", "\\int_{□}^{□} □\\,dx"), ("∑", "\\sum_{□}^{□} □"), ("lim", "\\lim_{x\\to □} □"),
         ("d/dx", "\\frac{d}{dx} □"), ("∂", "\\partial "), ("∞", "\\infty "), ("→", "\\to "),
         ("≤", "\\le "), ("≥", "\\ge "), ("≠", "\\ne ")],
        [("2×2", "\\begin{pmatrix}□&□\\\\□&□\\end{pmatrix}"),
         ("3×3", "\\begin{pmatrix}□&□&□\\\\□&□&□\\\\□&□&□\\end{pmatrix}"),
         ("行列式", "\\begin{vmatrix}□&□\\\\□&□\\end{vmatrix}"),
         ("列向量", "\\begin{pmatrix}□\\\\□\\end{pmatrix}"), ("向量", "\\vec{□}"),
         ("转置", "^{\\mathsf T}"), ("逆", "^{-1}"), ("λ", "\\lambda "), ("∈", "\\in "), ("·", "\\cdot ")]
    ]
    static let numbers = ["7","8","9","x","+","4","5","6","y","−","1","2","3","z","=","0",".",",","(",")"]

    static func preview(_ value: String) -> String {
        "$$" + value.replacingOccurrences(of: "□", with: "\\square ") + "$$"
    }

    // UITextView uses UTF-16 for selections, including when a pasted string contains emoji.
    static func slot(in source: String, from start: Int, wrap: Bool) -> NSRange? {
        let text = source as NSString
        let i = min(max(0, start), text.length)
        let range = text.range(of: "□", options: [], range: NSRange(location: i, length: text.length - i))
        if range.location != NSNotFound { return range }
        let first = text.range(of: "□")
        return wrap && first.location != NSNotFound ? first : nil
    }
}

private struct FormulaSource: UIViewRepresentable {
    @Binding var source: String
    let field: UITextView
    let native: Bool
    func makeCoordinator() -> Coordinator { Coordinator($source) }
    func makeUIView(context: Context) -> UITextView {
        field.font = .monospacedSystemFont(ofSize: 16, weight: .medium)
        field.textColor = .label
        field.backgroundColor = .clear
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.smartDashesType = .no
        field.smartQuotesType = .no
        field.accessibilityLabel = "我的公式"
        field.delegate = context.coordinator
        return field
    }
    func updateUIView(_ view: UITextView, context: Context) {
        if view.text != source { view.text = source }
        if (view.inputView == nil) != native {
            view.inputView = native ? nil : UIView(frame: .zero)
            view.reloadInputViews()
        }
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        let source: Binding<String>
        init(_ source: Binding<String>) { self.source = source }
        func textViewDidChange(_ view: UITextView) { source.wrappedValue = view.text }
    }
}

struct FormulaPad: View {
    @Binding var formula: String
    @State private var field = UITextView()
    @State private var category = 0
    @State private var native = false
    @State private var copied = false
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    var body: some View {
        ScrollView {
            VStack(spacing: 9) {
                HStack {
                    Text("我的公式").font(.subheadline).bold()
                    Spacer()
                    Button(action: {
                        UIPasteboard.general.string = formula
                        copied = true
                    }) { Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 40, height: 36) }
                    .disabled(formula.isEmpty).accessibilityLabel("复制 LaTeX")
                    Button(native ? "公式键盘" : "系统键盘") {
                        native.toggle()
                        if native { field.becomeFirstResponder() } else { field.resignFirstResponder() }
                    }
                }.font(.subheadline)
                // WebKit reports formula height asynchronously. A fraction or a matrix
                // must never move a key while the user is tapping it.
                ScrollView {
                    if formula.isEmpty {
                        Text("选一个模板，填入方框即可预览").foregroundColor(.secondary)
                            .font(.subheadline).frame(maxWidth: .infinity, minHeight: 90)
                    } else {
                        RichText(text: MathKeys.preview(formula), fontSize: 19).frame(minHeight: 90)
                    }
                }.frame(height: 90)
                FormulaSource(source: $formula, field: field, native: native)
                    .frame(height: 66).padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(UIColor.tertiarySystemFill)))
                if !native { keypad }
            }
            .padding(.horizontal, 12).padding(.bottom, 14)
        }
        .onChange(of: formula) { _ in copied = false }
        .onDisappear { field.resignFirstResponder() }
    }

    private var keypad: some View {
        VStack(spacing: 8) {
            HStack {
                Button(action: { move(-1) }) { Image(systemName: "chevron.left").frame(width: 36, height: 40) }
                    .accessibilityLabel("光标左移")
                Button(action: { move(1) }) { Image(systemName: "chevron.right").frame(width: 36, height: 40) }
                    .accessibilityLabel("光标右移")
                Spacer()
                Button("下一空") {
                    if let r = MathKeys.slot(in: formula, from: NSMaxRange(field.selectedRange), wrap: true) {
                        select(r)
                    }
                }.disabled(!formula.contains("□"))
                Spacer()
                Button(action: { field.deleteBackward(); formula = field.text }) {
                    Image(systemName: "delete.left").frame(width: 44, height: 40)
                }.accessibilityLabel("删除")
            }.font(.subheadline)
            Picker("公式分类", selection: $category) {
                ForEach(0..<MathKeys.titles.count, id: \.self) { i in Text(MathKeys.titles[i]).tag(i) }
            }.pickerStyle(SegmentedPickerStyle())
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(0..<10, id: \.self) { i in
                    let pair = MathKeys.rows[category][i]
                    key(pair.0, insert: pair.1, special: true)
                }
                ForEach(MathKeys.numbers, id: \.self) { label in
                    key(label, insert: label == "−" ? "-" : label, special: false)
                }
            }
        }
    }

    private func key(_ label: String, insert text: String, special: Bool) -> some View {
        Button(action: {
            let start = field.selectedRange.location
            field.insertText(text)
            formula = field.text
            if text.contains("□"), let slot = MathKeys.slot(in: formula, from: start, wrap: false) {
                select(slot)
            }
        }) {
            Text(label).font(.system(size: special ? 16 : 19, weight: .medium, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(special ? .accentColor : .primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(special ? Color.accentColor.opacity(0.11) : Color(UIColor.secondarySystemBackground)))
        }.buttonStyle(PlainButtonStyle())
    }

    private func move(_ direction: Int) {
        let r = field.selectedRange
        let pos = direction < 0 ? r.location : NSMaxRange(r)
        let caret = field.position(from: field.beginningOfDocument, offset: pos)
        guard let caret = caret,
              let next = field.position(from: caret, in: direction < 0 ? .left : .right, offset: 1) else { return }
        select(NSRange(location: field.offset(from: field.beginningOfDocument, to: next), length: 0))
    }

    private func select(_ range: NSRange) {
        field.selectedRange = range
        field.scrollRangeToVisible(range)
    }
}
