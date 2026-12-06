//
//  InterceptorImpl.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 12/6/26.
//

import Foundation

final class InterceptorImpl: Interceptor {
    func adapt(_ urlRequest: any Requestable, for provider: any Provider) async -> Result<any Requestable, any Error> {
        .success(urlRequest)
    }
    
    func retry(_ request: any RequestResponsable, for provider: any Provider, dueTo error: any Error) async -> RetryResult {
        guard case NetworkError.invalidHttpStatusCode(401, _) = error else {
            return .doNotRetry
        }
        guard let refreshToken = UserSession.refreshToken else {
            UserSession.clear()
            NetworkSessionEventManager.shared.emit(.logout(reason: .refreshTokenExpired))
            return .doNotRetryWithError(error)
        }
        do {
            let result = try await provider.request(with: AuthEndpoints.refresh(refreshToken: refreshToken))
            UserSession.save(session: result.data)
            return .retry
        } catch {
            UserSession.clear()
            NetworkSessionEventManager.shared.emit(.logout(reason: .refreshTokenExpired))
            return .doNotRetryWithError(error)
        }
    }
}
