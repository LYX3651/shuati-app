import ActivityKit
import SwiftUI

/// Start in the foreground, so leaving the app never depends on a background launch.
@available(iOS 16.1, *)
@MainActor
private final class LiveStudy {
    static let shared = LiveStudy()
    private var enabled = false
    private var active = false
    private var state = StudyAttributes.ContentState(today: 0, current: 0, total: 0, exam: false)
    private var owner: ObjectIdentifier?
    private var requested = false
    private var lastUpdate: Task<Void, Never>?

    func configure(enabled: Bool, active: Bool, today: Int) {
        self.active = active
        self.enabled = enabled
        state.today = today
        if !enabled {
            requested = false
            lastUpdate?.cancel()
            for activity in Activity<StudyAttributes>.activities {
                Task { await activity.end(using: nil, dismissalPolicy: .immediate) }
            }
        } else if active {
            publish()
        }
    }

    func focus(_ clock: StudyClock, position: Int, total: Int, exam: Bool) {
        if total == 0 && owner != ObjectIdentifier(clock) { return }
        owner = total == 0 ? nil : ObjectIdentifier(clock)
        state.current = position
        state.total = total
        state.exam = exam
        publish()
    }

    private func publish() {
        guard enabled, active, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let snapshot = state
        if let activity = Activity<StudyAttributes>.activities.first(where: {
            // .stale was added in iOS 16.2; 16.1 still supports active sessions.
            $0.activityState != .dismissed && $0.activityState != .ended
        }) {
            requested = true
            lastUpdate?.cancel()
            lastUpdate = Task {
                guard !Task.isCancelled else { return }
                await activity.update(using: snapshot)
            }
        } else if !requested {
            // Respect a manual dismissal for the rest of this app session.
            do {
                _ = try Activity.request(attributes: StudyAttributes(), contentState: snapshot, pushType: nil)
                requested = true
            } catch {
                // Availability can change while the app is launching. Retry on the next active transition.
            }
        }
    }
}

struct StudyPresence: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @AppStorage("study.live.enabled") private var enabled = true
    let today: Int

    func body(content: Content) -> some View {
        content
            .onAppear { sync() }
            .onChange(of: phase) { _ in sync() }
            .onChange(of: enabled) { _ in sync() }
            .onChange(of: today) { _ in sync() }
    }

    @MainActor private func sync() {
        if #available(iOS 16.1, *) {
            LiveStudy.shared.configure(enabled: enabled, active: phase == .active, today: today)
        }
    }
}

struct StudyFocus: ViewModifier {
    @Environment(\.scenePhase) private var phase
    let clock: StudyClock
    let index: Int
    let count: Int
    let exam: Bool
    let paused: Bool

    @MainActor private func sync() {
        clock.show(index, active: !paused && phase == .active)
        StudyTimer.shared.set(ObjectIdentifier(clock), active: phase == .active)
        if #available(iOS 16.1, *), phase == .active {
            LiveStudy.shared.focus(clock, position: index + 1, total: count, exam: exam)
        }
    }

    func body(content: Content) -> some View {
        content.onAppear { sync() }
            .onChange(of: index) { _ in sync() }
            .onChange(of: phase) { _ in sync() }
            .onChange(of: paused) { _ in sync() }
            .onChange(of: count) { _ in sync() }
            .onDisappear {
                clock.show(index, active: false)
                StudyTimer.shared.set(ObjectIdentifier(clock), active: false)
                if #available(iOS 16.1, *) {
                    LiveStudy.shared.focus(clock, position: 0, total: 0, exam: false)
                }
            }
    }
}

/// 统一统计各前台学习界面的时间。多个窗口或学习界面重叠时只记一次。
final class StudyTimer {
    static let shared = StudyTimer()
    private var owners: Set<ObjectIdentifier> = []
    private var started: Int64?
    private var checkpoint: Timer?
    private let now: () -> Int64
    private let record: (Int64) -> Void

    init(now: @escaping () -> Int64 = { Int64(ProcessInfo.processInfo.systemUptime * 1000) },
         record: @escaping (Int64) -> Void = { QuizStore.shared.addStudyTime($0) }) {
        self.now = now
        self.record = record
    }

    func set(_ owner: ObjectIdentifier, active: Bool) {
        if active {
            guard owners.insert(owner).inserted, owners.count == 1 else { return }
            started = now()
            // 长时间停在同一页也要落盘；以单调时钟为准，不按回调次数累加。
            checkpoint = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                self?.flush()
            }
        } else if owners.remove(owner) != nil && owners.isEmpty {
            checkpoint?.invalidate()
            checkpoint = nil
            flush()
        }
    }

    func flush() {
        guard let start = started else { return }
        let end = now()
        started = owners.isEmpty ? nil : end
        let ms = min(max(0, end - start), 6 * 3600 * 1000)
        if ms > 0 { record(ms) }
    }
}
