//
//  OfflineView.swift
//  KIIKICK
//
//  이슈 #112: 앱 진입 시 버전 확인 요청이 네트워크 연결 자체가 없어 실패했을 때 거치는 화면.
//  "다시 확인" 버튼은 AppRouter.startLaunchSequence()를 다시 호출해 버전 체크부터 재시도한다.
//

import SwiftUI

struct OfflineView: View {
    @Environment(AppRouter.self) private var router
    @State private var isRetrying = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 12) {
                Text("네트워크 연결을 확인해 주세요")
                    .font(.title2SB)
                    .foregroundStyle(.gray50)
                Text("인터넷 연결 후 다시 시도해 주세요")
                    .font(.body3R)
                    .foregroundStyle(.colorTextSecondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            CtaView(text: "다시 확인", type: .primary, size: .large, isActive: !isRetrying) {
                guard !isRetrying else { return }
                isRetrying = true
                Task {
                    await router.startLaunchSequence()
                    isRetrying = false
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray950)
    }
}

#Preview {
    OfflineView()
        .environment(AppRouter())
}
