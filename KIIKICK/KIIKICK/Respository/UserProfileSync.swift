import Foundation

/// 서버 프로필(닉네임·프로필 사진)을 로컬에 맞춰 둔다.
///
/// 이슈 #128: 앱을 지웠다 다시 깔면 Keychain의 토큰·userId는 살아남지만 UserDefaults에
/// 있던 닉네임과 아바타 URL은 지워진다. 토큰이 남아 있어 로그인 화면을 건너뛰고 바로
/// 메인으로 들어가는데, 프로필을 다시 받아오는 곳이 가입 완료(SignUpCompletionModel)와
/// 프로필 수정(EditProfileView)뿐이라 닉네임과 프로필 사진이 영영 빈 채로 남았다.
@MainActor
enum UserProfileSync {
    static func restore(provider: (any Provider)? = nil) async {
        guard UserSession.token != nil, let ownerID = UserSession.userId else { return }
        let provider = provider ?? NetworkService.provider
        do {
            let profile = try await provider.request(with: AuthEndpoints.profile())
            guard UserSession.userId == ownerID else { return }
            UserSession.update(profile: profile.data)
        } catch {
            // 네트워크 오류면 다음 실행에서 다시 맞춘다 — 기존 값을 지우지는 않는다.
        }
    }
}
