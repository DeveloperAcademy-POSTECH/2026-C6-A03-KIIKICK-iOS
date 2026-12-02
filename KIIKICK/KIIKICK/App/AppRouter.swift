//
//  AppRouter.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 10/27/26.
//

import SwiftUI

@MainActor @Observable
final class AppRouter {
    var path: NavigationPath = .init()
    
    enum AppFlow {
        case splash
        case offline
        case forceUpdate
        case auth
        case onboarding
        case main
    }
    
    enum AppTab: Hashable {
        case home, friends, analysis, myPage
        #if DEBUG
        case devAuth
        #endif
    }
    
    enum Route: Hashable {
        case profile
        case matchDetail(WorkoutRecord)
        case search
    }
    
    var flow: AppFlow = .splash
    var selection: AppTab = .home
    var paths: [AppTab: NavigationPath] = [:]
    
    func path(for tab: AppTab) -> Binding<NavigationPath> {
        Binding(
            get: { self.paths[tab] ?? NavigationPath() },
            set: { self.paths[tab] = $0 }
        )
    }
    
    func push(_ route: Route, in tab: AppTab? = nil) {
        let target = tab ?? selection
        selection = target
        paths[target, default: .init()].append(route)
    }
    
    func pop() {
        guard paths[selection]?.isEmpty == false else { return }
        paths[selection]?.removeLast()
    }
    
    func popToRoot() {
        paths[selection] = .init()
    }
}

extension AppRouter {
    /// SplashView가 떠 있는 동안: 버전 체크 → (강제 업데이트/오프라인이 아니면) 재인증 → 분기.
    /// 오프라인 화면의 "다시 확인" 버튼도 이 함수를 그대로 다시 호출한다.
    func startLaunchSequence() async {
        switch await AppVersionGate.check() {
        case .forceUpdateRequired:
            flow = .forceUpdate
        case .offline:
            flow = .offline
        case .ok:
            let isLoggedIn = await UserSession.reauthenticateIfNeeded()
            finishSplash(isLoggedIn: isLoggedIn)
        }
    }

    func finishSplash(isLoggedIn: Bool) {
        if !isLoggedIn {
            flow = .auth
        } else {
            didLogIn()
        }
    }
    
    func didLogIn() {
        flow = UserSession.requiresOnboarding ? .onboarding : .main
    }

    func didCompleteOnboarding() {
        reset()
        flow = .main
    }
    func didLogOut() { reset(); flow = .auth }
    func didSignOut() { reset(); flow = .auth }
    
    private func reset() {
        selection = .home
        paths = [:]
    }
}
