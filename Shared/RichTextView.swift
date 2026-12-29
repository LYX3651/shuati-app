import SwiftUI
import UIKit
import WebKit

/// AI 回复富文本：Markdown + 表格 + 代码块 + LaTeX 公式（KaTeX，离线打包在 web/ 目录）
/// 兼容 iOS 14：只使用 iOS 14 可用的 API
struct RichText: View {
    let text: String
    var streaming: Bool = false
    var fontSize: CGFloat = 17

    @Environment(\.colorScheme) private var scheme
    @State private var height: CGFloat = 1

    var body: some View {
        RichTextWebView(text: text, streaming: streaming, fontSize: fontSize, dark: scheme == .dark, height: $height)
            .frame(height: max(height, 1))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// WKUserContentController 会强引用 handler，用弱引用包装避免循环引用
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(c, didReceive: message)
    }
}

struct RichTextWebView: UIViewRepresentable {
    let text: String
    let streaming: Bool
    let fontSize: CGFloat
    let dark: Bool
    @Binding var height: CGFloat
    var literal = false

    static let pageURL: URL? = Bundle.main.url(forResource: "render", withExtension: "html", subdirectory: "web")

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let ucc = WKUserContentController()
        ucc.add(WeakScriptHandler(context.coordinator), name: "native")
        config.userContentController = ucc
        config.dataDetectorTypes = []

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 1), configuration: config)
        wv.isOpaque = false
        wv.backgroundColor = .clear
        wv.scrollView.backgroundColor = .clear
        wv.scrollView.isScrollEnabled = false
        wv.scrollView.bounces = false
        wv.scrollView.showsVerticalScrollIndicator = false
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.navigationDelegate = context.coordinator
        context.coordinator.webView = wv
        if let url = RichTextWebView.pageURL {
            wv.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        context.coordinator.update(text: text, streaming: streaming, fontSize: fontSize, dark: dark)
        return wv
    }

    func updateUIView(_ wv: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.update(text: text, streaming: streaming, fontSize: fontSize, dark: dark)
    }

    static func dismantleUIView(_ wv: WKWebView, coordinator: Coordinator) {
        wv.configuration.userContentController.removeScriptMessageHandler(forName: "native")
        wv.navigationDelegate = nil
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: RichTextWebView
        weak var webView: WKWebView?
        private var ready = false
        private var pending: (text: String, opts: String)?
        private var lastSent: (text: String, opts: String)?
        private var scheduled = false
        private var lastFlush = Date.distantPast

        init(_ parent: RichTextWebView) { self.parent = parent }

        func update(text: String, streaming: Bool, fontSize: CGFloat, dark: Bool) {
            let opts = "{\"dark\":\(dark),\"fontSize\":\(Int(fontSize)),\"streaming\":\(streaming),\"literal\":\(parent.literal)}"
            if let l = lastSent, l.text == text, l.opts == opts { return }
            pending = (text, opts)
            guard ready else { return }
            // 流式输出时限流，避免每个字都重新排版
            let interval = streaming ? 0.08 : 0
            let wait = interval - Date().timeIntervalSince(lastFlush)
            if wait <= 0 {
                flush()
            } else if !scheduled {
                scheduled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                    self?.scheduled = false
                    self?.flush()
                }
            }
        }

        private func flush() {
            guard ready, let p = pending, let wv = webView else { return }
            pending = nil
            lastSent = p
            lastFlush = Date()
            guard let data = try? JSONSerialization.data(withJSONObject: [p.text]),
                  let arr = String(data: data, encoding: .utf8) else { return }
            let js = "window.setContent(\(arr)[0], \(p.opts));"
            wv.evaluateJavaScript(js, completionHandler: nil)
        }

        func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            switch type {
            case "ready":
                ready = true
                if pending == nil, let l = lastSent { pending = l }
                flush()
            case "height":
                if let h = body["value"] as? Double {
                    let v = CGFloat(h)
                    if abs(v - parent.height) > 0.5 {
                        DispatchQueue.main.async { self.parent.height = v }
                    }
                }
            case "link":
                if let s = body["url"] as? String, let url = URL(string: s) {
                    UIApplication.shared.open(url)
                }
            case "copy":
                if let s = body["text"] as? String {
                    UIPasteboard.general.string = s
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            default:
                break
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            ready = false
            if let url = RichTextWebView.pageURL {
                pending = lastSent ?? pending
                lastSent = nil
                webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
            }
        }
    }
}
