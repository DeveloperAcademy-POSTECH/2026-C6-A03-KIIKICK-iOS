//
//  InterceptingProvider.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 12/5/26.
//

import Foundation

final class InterceptingProvider: Provider {
    
    private let provider: Provider
    private let interceptor: Interceptor
    
    init(provider : Provider, interceptor: Interceptor) {
        self.provider = provider
        self.interceptor = interceptor
    }
    
    func request<R, E>(with endpoint: E) async throws -> R where R : Decodable, R == E.Response, E : RequestResponsable {
        var endpoint = endpoint
        var count = 0
        while true {
            do {
                return try await provider.request(with: endpoint)
            } catch {
                guard count < 1 else { throw error }
                switch await interceptor.retry(endpoint, for: provider, dueTo: error) {
                case .retry:
                    count += 1
                    endpoint.headers = (endpoint.headers ?? [:]).merging(bearerHeaders()) { _, new in new }
                    continue
                case .retryWithDelay(let seconds):
                    count += 1
                    try? await Task.sleep(for: .seconds(seconds))
                    continue
                case .doNotRetry:
                    throw error
                case .doNotRetryWithError(let error):
                    throw error
                }
            }
        }
    }
    
    func requestWithoutResponse<E>(with endpoint: E) async throws where E : RequestResponsable, E.Response == () {
        var endpoint = endpoint
        var count = 0
        while true {
            do {
                return try await provider.requestWithoutResponse(with: endpoint)
            } catch {
                guard count < 1 else { throw error }
                switch await interceptor.retry(endpoint, for: provider, dueTo: error) {
                case .retry:
                    count += 1
                    endpoint.headers = (endpoint.headers ?? [:]).merging(bearerHeaders()) { _, new in new }
                    continue
                case .retryWithDelay(let seconds):
                    count += 1
                    try? await Task.sleep(for: .seconds(seconds))
                    continue
                case .doNotRetry:
                    throw error
                case .doNotRetryWithError(let error):
                    throw error
                }
            }
        }
    }
    
    func request(_ url: URL) async throws -> Data {
        try await provider.request(url)
    }
}
