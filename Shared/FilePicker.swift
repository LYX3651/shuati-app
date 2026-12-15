import UIKit
import UniformTypeIdentifiers

/// 选择题库或备份文件。
///
/// 不用 SwiftUI 的 fileImporter：它以「原地打开」方式取文件，重签名安装的 App 拿不到授权时，
/// 点「打开」会没有任何反应。这里让系统先复制一份到 App 自己的目录，再交给 App 读取。
final class FilePicker: NSObject, UIDocumentPickerDelegate {
    private static let shared = FilePicker()

    /// 恢复备份用单选：点一下文件就直接读取，不需要再点「打开」
    static func pick(multiple: Bool = true) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.zip, .json], asCopy: true)
        picker.allowsMultipleSelection = multiple
        picker.delegate = shared
        topController()?.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if urls.isEmpty {
            QuizStore.shared.importNotice = ImportNotice(success: false, title: "没有读取到文件",
                                                         message: "请在「文件」App 里长按这个文件，点「分享」，再选择刷题 App 打开。")
        } else {
            QuizStore.shared.importFiles(urls)
        }
    }

    private static func topController() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        var top = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}
