import SwiftUI

/// Passwords live only in the current form; never persist them to settings or the ZIP.
struct BackupPasswordForm: View {
    let creating: Bool
    var error: String? = nil
    let submit: (String) -> Void
    let cancel: () -> Void

    @State private var password = ""
    @State private var confirmation = ""

    private var matches: Bool { password == confirmation }
    private var valid: Bool {
        creating ? (LockedSettings.validPassword(password) && matches) : !password.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(creating ? "设置备份密码" : "解锁备份", systemImage: "lock.shield")
                .font(.title2.bold())
            Text(creating
                 ? "使用至少 8 位密码保护 AI 和搜索 Key 等设置。题库和学习记录不加密。请单独保存密码，遗忘后无法恢复。"
                 : "请输入导出时设置的密码。解锁后还需确认，才会替换本机数据。")
                .font(.subheadline).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            SecureField("备份密码", text: $password)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .accessibilityIdentifier("backup.password")
            if creating {
                SecureField("再次输入密码", text: $confirmation)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                if !confirmation.isEmpty && !matches {
                    Text("两次输入的密码不一致").font(.footnote).foregroundColor(.red)
                }
            }
            if let error { Text(error).font(.footnote).foregroundColor(.red) }
            Button(action: {
                submit(password)
                password = ""
                confirmation = ""
            }) {
                Text(creating ? "加密并导出" : "解锁").bold().foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor))
            }
            .disabled(!valid).opacity(valid ? 1 : 0.45)
            Button(action: cancel) { Text("取消").frame(maxWidth: .infinity).padding(.vertical, 6) }
        }
        .padding(22)
    }
}

struct BackupUnlockCard: View {
    @EnvironmentObject private var store: QuizStore
    let pending: PendingRestore

    var body: some View {
        BackupPasswordForm(creating: false, error: pending.unlockError,
                           submit: { store.unlockRestore(password: $0) }, cancel: { store.cancelRestore() })
            .disabled(store.isImporting)
            .background(RoundedRectangle(cornerRadius: 22).fill(Color(UIColor.systemBackground)))
            .frame(maxWidth: 420)
            .padding(.horizontal, 24)
            .id(pending.id)
    }
}
