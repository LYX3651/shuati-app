import SwiftUI

@main
struct ShuatiApp: App {
    @StateObject private var store = QuizStore.shared
    @StateObject private var settings = SettingsStore.shared

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if let name = Demo.name { DemoRoot(name: name) } else { RootView() }
        #else
        RootView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(store)
                .environmentObject(settings)
                .modifier(StudyPresence(today: store.todayCount))
                .overlay(OpeningAnimation())
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var tab = 0
    @StateObject private var reading = ReadingSession()

    var body: some View {
        TabView(selection: $tab) {
            Tab("刷题", systemImage: "book.pages.fill", value: 0) {
                HomeView()
            }
            Tab("错题本", systemImage: "xmark.app.fill", value: 1) {
                QuestionListScreen(kind: .wrong)
            }
            .badge(store.wrongCount)
            Tab("研读", systemImage: "books.vertical.fill", value: 2) {
                ReadingTab(session: reading)
            }
            Tab("考试", systemImage: "timer", value: 4) {
                ExamHomeView()
            }
            Tab("设置", systemImage: "gearshape.fill", value: 3) {
                SettingsView()
            }
        }
        .onOpenURL { url in
            guard url.isFileURL else { return }
            if url.pathExtension.lowercased() == "pdf" {
                tab = 2
                _ = reading.controller.openPDF(url)
            } else { store.importFiles([url]) }
        }
        .tint(Theme.accent)
        .tabBarMinimizeBehavior(.onScrollDown)
        .onChange(of: tab) { _, _ in Feedback.select() }
        .overlay(alignment: .top) {
            if let notice = store.importNotice {
                GlassToast(notice: notice)
                    .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
                    .onTapGesture { store.importNotice = nil }
                    .onAppear {
                        let id = notice.id
                        DispatchQueue.main.asyncAfter(deadline: .now() + (notice.success ? 3.5 : 10)) {
                            if store.importNotice?.id == id { store.importNotice = nil }
                        }
                    }
                    .id(notice.id)
                    .padding(.top, 4)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: store.importNotice)
        // 不用系统弹窗：文件选择器还在收起时弹出的 alert 会被系统丢弃，导致选了备份没有反应
        .overlay {
            if let p = store.pendingRestore {
                ZStack {
                    Color.black.opacity(0.3).ignoresSafeArea()
                    if p.content.locked != nil {
                        BackupUnlockCard(pending: p)
                    } else {
                        RestoreCard(summary: p.summary)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: store.pendingRestore?.id)
        .overlay {
            if store.isImporting {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView().controlSize(.large)
                        Text("正在导入…").font(.headline)
                    }
                    .padding(28)
                    .glassCard(28)
                }
                .transition(.opacity)
            }
        }
    }
}

/// 恢复备份前的确认
private struct RestoreCard: View {
    let summary: String
    @EnvironmentObject private var store: QuizStore

    var body: some View {
        VStack(spacing: 16) {
            Text("恢复这份备份？").font(.title3.weight(.bold))
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 10) {
                Button { store.confirmRestore() } label: {
                    Text("恢复并替换").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.wrong)
                Button { store.cancelRestore() } label: {
                    Text("取消").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glass)
            }
        }
        .padding(22)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.regularMaterial))
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
    }
}
