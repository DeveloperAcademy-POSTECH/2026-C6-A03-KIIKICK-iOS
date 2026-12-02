//
//  AppVersionDTO.swift
//  KIIKICK
//
//  /api/v1/app/version 응답은 다른 API와 달리 Envelope<T>로 감싸지 않고
//  AppVersionStatus를 그대로 내려준다(Swagger content-type이 */* 인 이유도 같음).
//

import Foundation

struct AppVersionStatus: Decodable {
    let latestVersion: String?
    let forceUpdateRequired: Bool
}
