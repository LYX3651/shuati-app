import SwiftUI
import UIKit

/// 已读取、等待用户确认的备份
struct PendingRestore: Identifiable {
    let id = UUID()
    var content: BackupContent
    var unlockError: String?
    /// 解压出来的临时目录，恢复或取消后删除
    let tempDir: URL

    var summary: String {
        let m = content.manifest
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return "来自\(m.platformTitle) \(m.appVersion)，备份于 \(f.string(from: m.createdAt))。\n包含 \(m.bankCount) 个题库（\(m.questionCount) 题）、\(content.user.records.count) 条做题记录、\(content.user.wrong.count) 道错题、\(m.examCount) 次考试，以及全部设置和 API Key。\n\n恢复后，本机现有的题库、记录和设置会被全部替换，无法撤销。"
    }
}

extension QuizStore {
    static var platformName: String {
        (Bundle.main.object(forInfoDictionaryKey: "ShuatiFlavor") as? String) == "lite" ? "ios-lite" : "ios"
    }

    /// 打包当前全部状态，完成后在主线程返回 ZIP 路径
    func exportBackup(password: String? = nil, completion: @escaping (Result<URL, Error>) -> Void) {
        let banks = self.banks.map { b in
            BackupBank(bank: b, directory: banksURL.appendingPathComponent(b.id, isDirectory: true))
        }
        let manifest = BackupManifest(format: BackupManifest.formatName, version: BackupManifest.currentVersion,
                                      appVersion: SettingsStore.appVersion, platform: QuizStore.platformName,
                                      createdAt: Date(), bankCount: banks.count, questionCount: totalQuestions, examCount: exams.count)
        let content = BackupContent(manifest: manifest, settings: SettingsStore.shared.backup(),
                                    user: userSnapshot, exams: exams, banks: banks)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmm"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("backup-export", isDirectory: true)
        let url = dir.appendingPathComponent("刷题备份-\(f.string(from: Date())).zip")
        ioQueue.async {
            let result = Result<URL, Error> {
                // 只保留最近一次导出的临时文件
                try? FileManager.default.removeItem(at: dir)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try BackupCodec.write(content, to: url, password: password)
                return url
            }
            DispatchQueue.main.async { completion(result) }
        }
    }

    func cancelRestore() {
        guard let p = pendingRestore else { return }
        pendingRestore = nil
        try? FileManager.default.removeItem(at: p.tempDir)
    }

    /// 密码校验通过后才允许确认，失败时保留原始备份，用户可直接重试。
    func unlockRestore(password: String) {
        guard let p = pendingRestore, let locked = p.content.locked, !isImporting else { return }
        setImporting(true)
        ioQueue.async {
            let settings = try? locked.open(password: password)
            DispatchQueue.main.async {
                self.setImporting(false)
                guard self.pendingRestore?.id == p.id else { return }
                var updated = p
                if let settings {
                    updated.content.settings = settings
                    updated.content.locked = nil
                    updated.unlockError = nil
                } else {
                    updated.unlockError = "密码错误或备份已损坏，请重试。"
                }
                self.pendingRestore = updated
            }
        }
    }

    /// 用备份替换本机全部数据与设置
    func confirmRestore() {
        guard let p = pendingRestore, p.content.locked == nil, let settings = p.content.settings else { return }
        pendingRestore = nil
        let banksURL = self.banksURL
        setImporting(true)
        ioQueue.async {
            let result = Result<Void, Error> { try BackupCodec.installBanks(p.content.banks, at: banksURL) }
            try? FileManager.default.removeItem(at: p.tempDir)
            DispatchQueue.main.async {
                self.setImporting(false)
                switch result {
                case .success:
                    SettingsStore.shared.apply(settings)
                    self.replaceAll(banks: p.content.banks.map { $0.bank }, user: p.content.user, exams: p.content.exams)
                    self.importNotice = ImportNotice(success: true, title: "恢复完成",
                                                     message: "已恢复 \(p.content.banks.count) 个题库、学习记录和全部设置")
                    Feedback.complete()
                case .failure(let e):
                    self.importNotice = ImportNotice(success: false, title: "恢复失败",
                                                     message: "\(e.localizedDescription)\n本机原有数据没有改动。")
                    Feedback.wrong()
                }
            }
        }
    }
}

/// 系统分享面板：存到「文件」、隔空投送、发到微信等
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}
