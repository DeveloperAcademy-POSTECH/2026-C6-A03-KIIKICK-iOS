//
//  AppVersionEndpoints.swift
//  KIIKICK
//
//  인증이 필요 없는 공개 API. 서버가 설치 버전과 최신 출시 버전을 비교해
//  forceUpdateRequired까지 계산해서 내려준다.
//

import Foundation

enum AppVersionEndpoints {
    private struct CheckQuery: Encodable {
        let version: String
    }

    static func check(version: String) -> Endpoint<AppVersionStatus> {
        Endpoint(
            path: "/api/v1/app/version",
            method: .get,
            queryParameters: CheckQuery(version: version)
        )
    }
}
