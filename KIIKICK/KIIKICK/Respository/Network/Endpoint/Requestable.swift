//
//  Requestable.swift
//  iOS Network Layer
//
//  Created by Seungjun Lee on 11/3/26.
//

import Foundation

protocol Requestable {
    var baseURL: String { get }
    var path: String { get }
    var method: HTTPMethod { get }
    var queryParameters: Encodable? { get }
    var bodyParameters: Encodable? { get }
    var multipartBody: MultipartFormData? { get }
    var headers: [String: String]? { get set }
    var sampleData: Data? { get }
}

extension Requestable {
    var multipartBody: MultipartFormData? { nil }

    func getUrlRequest() throws -> URLRequest {
        let url = try url()
        var urlRequest = URLRequest(url: url)
        
        // httpBody
        if let multipartBody {
            urlRequest.httpBody = multipartBody.data
            urlRequest.setValue(multipartBody.contentType, forHTTPHeaderField: "Content-Type")
        } else if let bodyParameters {
            // 동일한 멱등 요청은 재시도할 때도 본문 바이트 순서를 유지한다.
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            urlRequest.httpBody = try encoder.encode(bodyParameters)
            // 인증 API는 JSON 본문을 요구하므로 바디와 Content-Type을 함께 설정한다.
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        
        // httpMethod
        urlRequest.httpMethod = method.rawValue
        
        // header
        headers?.forEach { urlRequest.setValue($1, forHTTPHeaderField: $0)}
        
        return urlRequest
    }
    
    func url() throws -> URL {
        
        // baseURL + path
        let fullPath = "\(baseURL)\(path)"
        guard var urlComponents = URLComponents(string: fullPath) else { throw NetworkError.components }
        
        // (baseURL + path) + queryParameters
        var urlQueryItems = [URLQueryItem]()
        if let queryParameters = try queryParameters?.toDictionary() {
            queryParameters.forEach {
                urlQueryItems.append(URLQueryItem(name: $0.key, value: "\($0.value)"))
            }
        }
        urlComponents.queryItems = !urlQueryItems.isEmpty ? urlQueryItems : nil
        
        guard let url = urlComponents.url else { throw NetworkError.components }
        return url
    }
}
