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
                    .environment(WatchSessionManager.shared)
            }
        }
        .animation(.default, value: router.flow)
        .dismissKeyboardOnTap()
        .onAppear {
            Task {
                // 이슈 #112: 강제 업데이트/오프라인 여부를 먼저 확인한 뒤 로그인 상태로 분기한다.
                // 실제 토큰 재인증은 더 이상 여기서 하지 않는다 — InterceptingProvider가
                // 요청마다 만료를 감지해 자동으로 갱신한다(이슈 #101).
                await router.startLaunchSequence()
            }
        }
    }
}

#Preview {
    RootView()
        .environment(AppRouter())
}
