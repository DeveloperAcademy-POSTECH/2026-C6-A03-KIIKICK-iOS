//
//  ForceUpdateView.swift
//  KIIKICK
//
//  이슈 #112: 설치된 버전이 최신 출시 버전보다 낮으면 앱 사용 전에 거치는 화면.
//

import SwiftUI

struct ForceUpdateView: View {
    @Environment(\.openURL) private var openURL

    private let appStoreURL = URL(string: "https://apps.apple.com/kr/app/kiikick/id6827476303")!

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: 12) {
                Text("업데이트가 필요해요")
                    .font(.title2SB)
                    .foregroundStyle(.gray50)
                Text("새로운 버전으로 업데이트해야\n계속 이용하실 수 있어요")
                    .font(.body3R)
                    .foregroundStyle(.colorTextSecondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            CtaView(text: "업데이트하기", type: .primary, size: .large) {
                openURL(appStoreURL)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray950)
    }
}

#Preview {
    ForceUpdateView()
}
