//
//  NaverMapAuthLogger.swift
//  KIIKICK
//
//  이슈 #123: 네이버 지도가 안 뜨는 게 "토큰 만료"인지, 다른 인증/설정 문제인지 구분할
//  방법이 없었다 — NMFAuthManagerDelegate가 어디에도 연결돼 있지 않아 인증 실패가
//  조용히 삼켜지고 빈 지도만 보였다. 앱 시작 시 이 델리게이트를 등록해서 인증 결과
//  (성공/실패와 NSError)를 로그로 남긴다.
//

import Foundation
import NMapsMap
import OSLog

final class NaverMapAuthLogger: NSObject, NMFAuthManagerDelegate {
    static let shared = NaverMapAuthLogger()

    private let logger = Logger(subsystem: "KIIKICK", category: "NaverMapAuth")

    private override init() {}

    func authorized(_ state: NMFAuthState, error: Error?) {
        switch state {
        case .authorized:
            logger.info("NaverMap 인증 성공")
        case .unauthorized:
            let nsError = error as NSError?
            logger.error("NaverMap 인증 실패: \(error?.localizedDescription ?? "알 수 없는 에러", privacy: .public), userInfo=\(nsError?.userInfo.description ?? "-", privacy: .public)")
        case .authorizing:
            logger.debug("NaverMap 인증 진행 중")
        case .pending:
            logger.debug("NaverMap 인증 대기 중")
        @unknown default:
            logger.debug("NaverMap 인증 상태(unknown): \(state.rawValue, privacy: .public)")
        }
    }
}
