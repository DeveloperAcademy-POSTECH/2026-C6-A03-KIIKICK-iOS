//
//  AppVersionGate.swift
//  KIIKICK
//
//  앱 진입 시 /api/v1/app/version을 호출해 강제 업데이트 여부를 판단한다.
//  버전 비교는 서버가 끝내고 forceUpdateRequired만 내려주므로 클라이언트는 비교하지 않는다.
//  네트워크 연결 자체가 끊겨 요청이 실패한 경우만 offline으로 보고, 그 외 에러(서버 에러,
//  400 등)는 강제 업데이트 여부를 알 수 없으니 통과시켜 기존 로그인 플로우로 진행한다.
//

import Foundation

enum AppVersionGate {
    enum Outcome {
        case ok
        case offline
        case forceUpdateRequired
    }

    private static let offlineErrorCodes: Set<URLError.Code> = [
        .notConnectedToInternet,
        .networkConnectionLost,
        .dataNotAllowed,
        .cannotFindHost,
        .cannotConnectToHost,
        .timedOut
    ]

    static func check() async -> Outcome {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        do {
            let status = try await NetworkService.provider.request(with: AppVersionEndpoints.check(version: version))
            return status.forceUpdateRequired ? .forceUpdateRequired : .ok
        } catch NetworkError.urlRequest(let underlying) {
            if let urlError = underlying as? URLError, offlineErrorCodes.contains(urlError.code) {
                return .offline
            }
            return .ok
        } catch {
            return .ok
        }
    }
}
