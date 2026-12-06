//
//  UserSession.swift
//  KIIKICK
//

import Foundation
import OSLog
import UIKit.UIImage

enum UserSession {
    private static let userIdKey = "userId"
    private static let onboardingStatusKey = "onboardingStatus"
    private static let nicknameKey = "nickname"
    private static let mockHeatmapPositionKeyPrefix = "mockHeatmapPosition."
    private static let mockHeatmapPositionFallbackKey = "mockHeatmapPosition.default"
    private static let legacyMockHeatmapThemeKeyPrefix = "mockHeatmapTheme."
    private static let legacyMockHeatmapThemeFallbackKey = "mockHeatmapTheme.default"
    static let avatarUrlKey = "profileAvatarUrl"
    static let avatarRevisionKey = "profileAvatarRevision"
    private static let tokenKey = "accessToken"
    private static let refreshTokenKey = "refreshToken"
    private static let sessionIdKey = "sessionId"
    private static let tokenExpiresAtKey = "accessTokenExpiresAt"
    private(set) static var profileVersion = 0
    private static let logger = Logger(subsystem: "KIIKICK", category: "Profile")
    
    static var userId: UUID? {
        guard let value = KeychainService.get(key: userIdKey) else { return nil }
        return UUID(uuidString: value)
    }
    
    static var token: String? { KeychainService.get(key: tokenKey) }

    static var refreshToken: String? { KeychainService.get(key: refreshTokenKey) }
    
    private static var tokenExpiresAt: Date? {
        get { UserDefaults.standard.object(forKey: tokenExpiresAtKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: tokenExpiresAtKey) }
    }
    
    private static var isAccessTokenExpired: Bool {
        guard let tokenExpiresAt else { return true }
        return Date() >= tokenExpiresAt
    }
    
    static var sessionId: UUID? {
        guard let value = KeychainService.get(key: sessionIdKey) else { return nil }
        return UUID(uuidString: value)
    }
    
    static var requiresOnboarding: Bool {
        UserDefaults.standard.string(forKey: onboardingStatusKey) == OnboardingStatus.required.rawValue
    }
    
    static var isLoggedIn: Bool { userId != nil || token != nil }
    
    static var nickname: String? {
        get { UserDefaults.standard.string(forKey: nicknameKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: nicknameKey)
            profileVersion += 1
        }
    }

    /// 목업 분석 포지션은 서버 프로필과 분리해 계정별로 로컬 저장한다.
    /// 같은 기기에서 계정을 바꿔도 이전 계정의 포지션이 섞이지 않도록 userId를 키에 포함한다.
    static var mockHeatmapPosition: MockHeatmapPosition {
        get {
            let key = mockHeatmapPositionKey(for: userId)
            let legacyKey = legacyMockHeatmapThemeKey(for: userId)
            return (UserDefaults.standard.string(forKey: key) ?? UserDefaults.standard.string(forKey: legacyKey))
                .flatMap(MockHeatmapPosition.init(rawValue:))
                ?? .attacker
        }
        set {
            let key = mockHeatmapPositionKey(for: userId)
            UserDefaults.standard.set(newValue.rawValue, forKey: key)
            profileVersion += 1
        }
    }

    private static func mockHeatmapPositionKey(for ownerId: UUID?) -> String {
        guard let ownerId else { return mockHeatmapPositionFallbackKey }
        return "\(mockHeatmapPositionKeyPrefix)\(ownerId.uuidString)"
    }

    private static func legacyMockHeatmapThemeKey(for ownerId: UUID?) -> String {
        guard let ownerId else { return legacyMockHeatmapThemeFallbackKey }
        return "\(legacyMockHeatmapThemeKeyPrefix)\(ownerId.uuidString)"
    }

    static var avatarUrl: String? {
        get { UserDefaults.standard.string(forKey: avatarUrlKey) }
        set {
            UserAvatarImageStore.shared.clear()
            UserDefaults.standard.set(newValue, forKey: avatarUrlKey)
            UserDefaults.standard.set(UUID().uuidString, forKey: avatarRevisionKey)
            profileVersion += 1
        }
    }
    
    static var avatarImageKey: String? {
        let revision = UserDefaults.standard.string(forKey: avatarRevisionKey) ?? ""
        return avatarImageCacheKey(url: avatarUrl ?? "", revision: revision)
    }
    
    static func avatarImageCacheKey(url: String, revision: String) -> String? {
        guard let userId, !url.isEmpty else { return nil }
        return "\(userId.uuidString)|\(url)|\(revision)"
    }
    
    static func update(profile: AuthUserResponse) {
        guard userId == profile.id else { return }
        UserDefaults.standard.set(profile.onboardingStatus.rawValue, forKey: onboardingStatusKey)
        nickname = profile.nickname
        if avatarUrl != profile.avatarUrl {
            avatarUrl = profile.avatarUrl
        }
    }
    
    static func saveAvatar(url: String, for ownerId: UUID, imageData: Data? = nil) {
        guard userId == ownerId else { return }
        avatarUrl = url
        if let imageData, let image = UIImage(data: imageData), let key = avatarImageKey {
            UserAvatarImageStore.shared.store(image: image, data: imageData, key: key)
        }
    }
    
    static func save(userId: UUID, nickname: String) {
        if self.userId != userId { avatarUrl = nil }
        _ = KeychainService.add(key: userIdKey, value: userId.uuidString)
        self.nickname = nickname
    }
    
    static func saveToken(_ token: String) {
        _ = KeychainService.add(key: tokenKey, value: token)
    }
    
    static func save(session: SessionResponse) {
        let previousUserId = userId
        let previousAvatarUrl = avatarUrl
        _ = KeychainService.add(key: userIdKey, value: session.user.id.uuidString)
        _ = KeychainService.add(key: tokenKey, value: session.accessToken)
        _ = KeychainService.add(key: refreshTokenKey, value: session.refreshToken)
        _ = KeychainService.add(key: sessionIdKey, value: session.sessionId.uuidString)
        tokenExpiresAt = session.expiresAt
        UserDefaults.standard.set(session.user.onboardingStatus.rawValue, forKey: onboardingStatusKey)
        nickname = session.user.nickname
        if previousUserId != session.user.id || previousAvatarUrl != session.user.avatarUrl {
            avatarUrl = session.user.avatarUrl
        }
    }
    
    static func clear() {
        _ = KeychainService.delete(key: userIdKey)
        _ = KeychainService.delete(key: tokenKey)
        _ = KeychainService.delete(key: refreshTokenKey)
        _ = KeychainService.delete(key: sessionIdKey)
        UserDefaults.standard.removeObject(forKey: onboardingStatusKey)
        UserDefaults.standard.removeObject(forKey: nicknameKey)
        UserDefaults.standard.removeObject(forKey: tokenExpiresAtKey)
        avatarUrl = nil
    }
}
