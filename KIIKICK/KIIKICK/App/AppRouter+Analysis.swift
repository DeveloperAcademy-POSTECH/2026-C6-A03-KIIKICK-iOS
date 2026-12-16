import SwiftUI

extension AppRouter {
    enum NotificationRoute: Hashable {
        case list
    }

    func showNotifications(in tab: AppTab? = nil) {
        let target = tab ?? selection
        selection = target
        paths[target, default: .init()].append(NotificationRoute.list)
    }

    @discardableResult
    func showAnalysis(_ entry: AnalysisEntry, showComments: Bool = false, in tab: AppTab? = nil) -> AnalysisRoute {
        let route: AnalysisRoute = showComments || entry.records.isEmpty || entry.hasViewedAnalysis
            ? .detail(entry, showComments: showComments) : .ready(entry)
        pushAnalysis(route, in: tab)
        return route
    }

    func pushAnalysis(_ route: AnalysisRoute, in tab: AppTab? = nil) {
        let target = tab ?? selection
        selection = target
        paths[target, default: .init()].append(route)
    }

    /// 분석 준비(ready) 화면을 분석 상세(detail)로 교체한다 — 알림 목록 등 이전 스택은
    /// 그대로 두고, 뒤로 갔을 때 준비 화면으로 돌아가지 않게 한다. 분석 중(AnalyzingView)은
    /// 이제 네비게이션 스택에 쌓이지 않고 ReadyForDetailView 위에 fullScreenCover로 뜨므로
    /// 여기서 교체할 대상은 "ready" 하나뿐이다(이슈 #107).
    func replaceReadyWithDetail(_ entry: AnalysisEntry, in tab: AppTab) {
        guard var path = paths[tab], !path.isEmpty else { return }
        path.removeLast()
        path.append(AnalysisRoute.detail(entry))
        paths[tab] = path
    }
}
