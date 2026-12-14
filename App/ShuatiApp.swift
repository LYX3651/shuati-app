import SwiftUI

@main
struct ShuatiApp: App {
    @StateObject private var store = QuizStore.shared
    @StateObject private var settings = SettingsStore.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(settings)
                .onOpenURL { url in
                    store.importFiles([url])
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: QuizStore
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            Tab("刷题", systemImage: "book.pages.fill", value: 0) {
                HomeView()
            }
            Tab("错题本", systemImage: "xmark.app.fill", value: 1) {
                QuestionListScreen(kind: .wrong)
            }
            .badge(store.wrongCount)
            Tab("考试", systemImage: "timer", value: 4) {
                ExamHomeView()
            }
            Tab("收藏", systemImage: "star.fill", value: 2) {
                QuestionListScreen(kind: .favorites)
            }
            Tab("设置", systemImage: "gearshape.fill", value: 3) {
                SettingsView()
            }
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
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
                            if store.importNotice?.id == id { store.importNotice = nil }
                        }
                    }
                    .id(notice.id)
                    .padding(.top, 4)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: store.importNotice)
        .overlay {
            if store.isImporting {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 14) {
                        ProgressView().controlSize(.large)
                        Text("正在导入题库…").font(.headline)
                    }
                    .padding(28)
                    .glassCard(28)
                }
                .transition(.opacity)
            }
        }
    }
}
