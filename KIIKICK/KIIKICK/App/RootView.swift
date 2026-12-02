//
//  RootView.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 10/27/26.
//

import SwiftUI

struct RootView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Group {
            switch router.flow {
            case .splash:
                SplashView()
            case .offline:
                OfflineView()
            case .forceUpdate:
                ForceUpdateView()
            case .auth:
                StartView()
            case .onboarding:
                NavigationStack {
                    SignUpNicknameView(registrationToken: nil, password: nil)
                }
            case .main:
                MainView()
                    .environment(SessionManager.shared)
            }
        }
        .animation(.default, value: router.flow)
        .dismissKeyboardOnTap()
        .onAppear {
            Task {
                // 이슈 #112: 재인증 전에 먼저 강제 업데이트 여부를 확인한다.
                // 이슈 #63: accessToken이 만료됐으면 refreshToken으로 재인증한다 —
                // 실패(refreshToken도 무효)하면 세션이 지워진 채로 false가 돌아온다.
                await router.startLaunchSequence()
            }
        }
    }
}

#Preview {
    RootView()
        .environment(AppRouter())
}
