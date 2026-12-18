import SwiftUI

/// 两个 iOS 版本共用的单题讲解卡片，选项字母与发送给 AI 的题目一致。
struct AIQuestionSummary<Badge: View>: View {
    let question: Question
    let ref: QRef
    let userAnswer: [String]?
    let badge: Badge

    @EnvironmentObject private var store: QuizStore
    @Environment(\.colorScheme) private var scheme

    // 浅色卡片上用深一些的红绿，保证小字号答案清晰。
    private var correct: Color {
        scheme == .dark ? Color(red: 0.36, green: 0.87, blue: 0.65) : Color(red: 0.03, green: 0.42, blue: 0.29)
    }
    private var wrong: Color {
        scheme == .dark ? Color(red: 1, green: 0.51, blue: 0.57) : Color(red: 0.71, green: 0.12, blue: 0.23)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                badge
                Spacer()
                if !question.type.isSubjective {
                    Text("答案 \(question.answerDisplay)")
                        .font(.caption.weight(.bold))
                        .foregroundColor(correct)
                }
            }
            Text(question.stem)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

            ForEach(question.options) { option in
                optionRow(option)
            }

            HStack {
                if let mine = userAnswer, !mine.isEmpty {
                    Text("我的答案：\(question.display(for: mine))")
                        .foregroundColor(question.isCorrect(mine) ? correct : wrong)
                    Spacer()
                }
                if store.isFavorite(ref) {
                    Label("已收藏", systemImage: "star.fill")
                        .foregroundColor(.secondary)
                }
            }
            .font(.caption.weight(.semibold))
        }
        .onAppear { store.setFavorite(true, for: ref) }
    }

    private func optionRow(_ option: QOption) -> some View {
        let isAnswer = question.answer.contains(option.key)
        let selected = userAnswer?.contains(option.key) == true
        let missed = question.type == .multiple && isAnswer && !selected && userAnswer?.isEmpty == false
        let tint: Color = isAnswer ? correct : (selected ? wrong : .primary)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(option.key)
                .font(.footnote.weight(.bold))
                .foregroundColor(tint)
                .frame(minWidth: 24, minHeight: 24)
                .background(Capsule().fill(tint.opacity(isAnswer || selected ? 0.12 : 0.06)))
            Text(option.text)
                .font(.subheadline)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if missed {
                Text("漏选")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(correct)
                    .fixedSize()
            } else if isAnswer || selected {
                Image(systemName: isAnswer ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.subheadline)
                    .foregroundColor(tint)
                    .accessibilityLabel(Text(isAnswer ? "正确答案" : "错选"))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ai.option.\(option.key)")
    }
}
