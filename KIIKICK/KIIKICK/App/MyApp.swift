import SwiftUI
import SwiftData
import NMapsMap

@main struct MyApp: App {

    @State private var router = AppRouter()
    let modelContainer: ModelContainer

    init() {
        modelContainer = try! ModelContainer(
            for: WorkoutRecord.self, Field.self, CachedAnalysisMatch.self, CachedQuarterSummary.self
        )
        WatchSessionManager.shared.modelContext = modelContainer.mainContext
        // 이슈 #123: 네이버 지도 인증 실패를 눈으로 확인하기 위한 로깅.
        NMFAuthManager.shared().delegate = NaverMapAuthLogger.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(router)
                .environment(NetworkSessionEventManager.shared)
        }
        .modelContainer(modelContainer)
    }
}
