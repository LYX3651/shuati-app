import UIKit
import WidgetKit

/// 主应用一侧：发布统计快照并通知小组件刷新（通道说明见 WidgetChannel）
final class WidgetBridge {
    static let shared = WidgetBridge()

    private let queue = DispatchQueue(label: "com.shuati.widget", qos: .utility)
    private var payload = Data()
    private var listener: Int32 = -1
    private var source: DispatchSourceRead?
    private var stopWork: DispatchWorkItem?
    private var lastReload = Date.distantPast
    private var background: UIBackgroundTaskIdentifier = .invalid

    /// 在主线程调用。连续做题时最多每 20 秒刷新一次，离开应用时（force）立即刷新
    func publish(_ snapshot: WidgetSnapshot, force: Bool) {
        guard let data = WidgetChannel.encode(snapshot) else { return }
        queue.async { self.payload = data }
        guard force || Date().timeIntervalSince(lastReload) > 20 else { return }
        lastReload = Date()
        beginBackground()
        queue.async {
            self.open()
            self.scheduleStop()
            DispatchQueue.main.async { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    /// 退到后台后多留一会儿，等小组件取走数据
    private func beginBackground() {
        guard background == .invalid else { return }
        background = UIApplication.shared.beginBackgroundTask(withName: "widget") { [weak self] in self?.endBackground() }
    }

    private func endBackground() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }

    private func scheduleStop() {
        stopWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.shutdown()
            DispatchQueue.main.async { self?.endBackground() }
        }
        stopWork = work
        queue.asyncAfter(deadline: .now() + 20, execute: work)
    }

    private func open() {
        guard listener < 0 else { return }
        for port in WidgetChannel.ports {
            let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { continue }
            var one: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout<Int32>.size))
            var addr = WidgetChannel.address(port)
            let bound = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard bound == 0, Darwin.listen(fd, 8) == 0 else { Darwin.close(fd); continue }
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            src.setEventHandler { [weak self] in self?.acceptAll(fd) }
            src.setCancelHandler { Darwin.close(fd) }
            src.resume()
            listener = fd
            source = src
            return
        }
    }

    private func acceptAll(_ fd: Int32) {
        while true {
            let client = Darwin.accept(fd, nil, nil)
            guard client >= 0 else { return }
            var one: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))
            var tv = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            _ = fcntl(client, F_SETFL, 0)
            payload.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
                var sent = 0
                while sent < b.count {
                    let n = Darwin.send(client, b.baseAddress! + sent, b.count - sent, 0)
                    if n <= 0 { break }
                    sent += n
                }
            }
            Darwin.close(client)
        }
    }

    private func shutdown() {
        source?.cancel()
        source = nil
        listener = -1
    }
}
