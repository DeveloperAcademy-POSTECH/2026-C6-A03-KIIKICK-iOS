//
//  MainView.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 10/27/26.
//

import SwiftUI
import SwiftData

struct MainView: View {
    @Environment(AppRouter.self) private var router
    @Environment(WatchSessionManager.self) private var watchSessionManager
    @Environment(NetworkSessionEventManager.self) private var networkManger
    
    var body: some View {
        @Bindable var router = router
        @Bindable var watchSessionManager = watchSessionManager
        @Bindable var networkManager = networkManger
        
        TabView(selection: $router.selection) {
            NavigationStack(path: router.path(for: .home)) {
                HomeView()
                    .navigationDestination(for: AppRouter.NotificationRoute.self) { _ in
                        NotificationListView(notifications: $watchSessionManager.notifications)
                    }
                    .modifier(AnalysisRouteDestinations(tab: .home))
            }
            .tabItem { Label("OVR", systemImage: "chart.line.uptrend.xyaxis") }
            .tag(AppRouter.AppTab.home)
            
            NavigationStack(path: router.path(for: .friends)) {
                FriendsView()
            }
                .tabItem { Label("친구", systemImage: "person.2.fill") }
                .tag(AppRouter.AppTab.friends)

            NavigationStack(path: router.path(for: .analysis)) {
                AnalysisView()
                    .modifier(AnalysisRouteDestinations(tab: .analysis))
            }
                .tabItem { Label("분석", systemImage: "chart.bar.fill") }
                .tag(AppRouter.AppTab.analysis)
            
            NavigationStack(path: router.path(for: .myPage)) {
                MyPageView()
            }
                .tabItem { Label("마이페이지", systemImage: "person.fill") }
                .tag(AppRouter.AppTab.myPage)
            
            #if DEBUG
            NavigationStack(path: router.path(for: .devAuth)) {
                DevAuthView()
            }
                .tabItem { Label("로그인(테스트)", systemImage: "ladybug") }
                .tag(AppRouter.AppTab.devAuth)
            #endif
        }
        .tint(.mint500)
        // DESIGN-GAP: 탭바 배경/선택색은 Figma master component(241:916)를 이번 세션에
        // 재검증하지 못해 gray900/mint500으로 가정했다.
        .toolbarBackground(Color.gray900, for: .tabBar)
        .toolbarColorScheme(.dark, for: .tabBar)
    }
}
