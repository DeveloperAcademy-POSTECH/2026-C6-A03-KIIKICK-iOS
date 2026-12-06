//
//  Interceptor.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 11/18/26.
//

import Foundation

protocol RequestAdapter {
    func adapt(_ urlRequest: Requestable, for provider: Provider) async -> Result<Requestable, Error>
}

protocol ResponseAdapter {
    func retry(_ request: any RequestResponsable, for provider: Provider, dueTo error: Error) async -> RetryResult
}

protocol Interceptor : RequestAdapter, ResponseAdapter { }

enum RetryResult {
    case retry
    case retryWithDelay(TimeInterval)
    case doNotRetry
    case doNotRetryWithError(Error)
}
