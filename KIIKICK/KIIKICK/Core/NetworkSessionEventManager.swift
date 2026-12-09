//
//  SessionEventManager.swift
//  KIIKICK
//
//  Created by Seungjun Lee on 11/19/26.
//

import Foundation

enum NetworkSessionEvent {
    case logout(reason: LogoutReason)
}

enum LogoutReason { case refreshTokenExpired, keychainWriteFailed }

@Observable
final class NetworkSessionEventManager {
    
    static let shared = NetworkSessionEventManager()
    let (events, continuation) = AsyncStream.makeStream(of: NetworkSessionEvent.self)
    
    private init() { }
    
    func emit(_ event: NetworkSessionEvent) {
        continuation.yield(event)
    }
}
