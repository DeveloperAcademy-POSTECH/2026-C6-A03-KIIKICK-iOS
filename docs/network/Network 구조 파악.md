# Network UML Diagram

```mermaid
flowchart LR

PI["ProviderImpl \n execute() \n decode()"]
P["< I > \n Provider \n request() \n requestWithoutResponse()"]
E[Endpoint]
ReqRes[RequestResponsable]
Req[Requestable]
Res[Responsable]

PI -->|Implements| P --> E --> ReqRes
ReqRes --> Req
ReqRes --> Res
```



- \`request()\` 함수는 \`execute()\` 함수를 실행하고 결과를 디코딩할 때는 \`decode()\`를 쓴다.
- execute는 Request를 수행한다.

# Endpoint 사용 방법

### 1. 선언 — 도메인별 Endpoints enum

API 하나당 `Respository/Network/API/` 밑에 도메인 파일(`AuthEndpoints`, `MatchEndpoints`, `AvatarEndpoints`, ...)을 두고, 그 안에 static 함수로 하나씩 선언한다. 함수는 `Endpoint<Response타입>`을 리턴할 뿐 네트워크를 직접 호출하지 않는다 — "이 요청이 어떻게 생겼는지"를 값으로 만드는 역할만 한다.

```swift
enum AuthEndpoints {
    static func login(email: String, password: String) -> Endpoint<Envelope<SessionResponse>> {
        Endpoint(
            path: "/api/v1/auth/login",
            method: .post,
            bodyParameters: LoginRequest(email: email, password: password)
        )
    }
}
```

`Endpoint`의 제네릭 `R`은 서버 응답을 감싸는 봉투(`ResponseEnvelope.swift`) 그대로 적는다:

- 단일 리소스 응답 → `Envelope<T>` (`{data: T, meta: {...}}`)
- 목록(커서 페이지네이션) 응답 → `PageEnvelope<T>` (`{data: [T], meta: {..., pagination}}`)
- 바디 없는 성공 응답(로그아웃, 삭제 등) → `Void`

### 2. 조립 — Endpoint 생성자 파라미터

| 파라미터 | 용도 |
|---|---|
| `path`, `method` | URL 경로 + HTTP 메서드 |
| `queryParameters` | `Encodable` 하나를 쿼리스트링으로 (`MatchEndpoints.ListQuery`처럼 private struct로 묶어서 전달) |
| `bodyParameters` | `Encodable` 하나를 JSON 바디로 (`sortedKeys`로 인코딩돼서 재시도해도 바이트가 같다 — `Requestable.swift:34-36`) |
| `multipartBody` | 사진 업로드처럼 JSON이 아닌 바디 (`MultipartFormData`, `AvatarEndpoints.upload` 참고) |
| `headers` | `bearerHeaders()`(로그인 토큰) / `idempotencyHeaders()`(쓰기 요청 멱등키)를 `.merging` 해서 합성 |

```swift
headers: bearerHeaders().merging(idempotencyHeaders()) { $1 }
```

> DESIGN-GAP: `bearerHeaders()`는 Auth 쪽에만 적용돼 있고, 나머지 도메인(친구/경기/쿼터 등)은 아직 인증 헤더를 안 붙인다 — 각 파일에 해당 주석이 남아 있다(`AuthHeader.swift:6-8`).

### 3. 호출 — Provider로 실행

호출부는 `Endpoint`를 직접 쓰지 않고 `Provider`(기본은 `NetworkService.provider`, 테스트/프리뷰는 생성자로 주입받은 `Provider`)에 넘긴다.

```swift
// 응답이 있는 경우
let result = try await NetworkService.provider.request(with: AuthEndpoints.login(email: email, password: password))
let session = result.data               // Envelope<SessionResponse>.data

// 응답이 없는 경우 (Endpoint<Void>)
try await provider.requestWithoutResponse(with: QuarterFriendEndpoints.remove(...))
```

`request(with:)`는 `Endpoint<R>`의 `R`을 그대로 돌려준다 — 즉 `Envelope`/`PageEnvelope`를 벗기지 않은 채로 반환하므로, 호출부가 직접 `.data`, `.meta.pagination.nextCursor`, `.meta.pagination.hasNext` 등을 꺼내 쓴다(`MatchCommentsModel.loadMore()` 참고).

### 4. 에러 처리

`Provider`는 실패 시 `NetworkError`를 던진다(`NetworkError.swift`). 호출부는 보통 do/catch로 감싸고, 필요하면 특정 상태 코드만 따로 분기한다:

```swift
do {
    try await provider.requestWithoutResponse(with: VenueEndpoints.delete(venueID: serverID, idempotencyKey: idempotencyKey))
} catch NetworkError.invalidHttpStatusCode(404, _) {
    // 이미 다른 기기에서 삭제된 경우도 원하는 최종 상태와 같다.
}
```

### 5. 테스트 / 프리뷰

실제 네트워크 대신 `MockProvider`로 바꿔서 쓴다 — `NetworkService.provider = MockProvider(...)`로 전역 교체하거나, 모델 생성자에 `provider:`를 직접 주입한다(`MatchCommentsModel.init(matchID:provider:)` 참고).

# Interceptor

Interceptor 객체의 역할, API 요청 전에 어떤 임의의 작업을 하는 객체. 주로 토큰 검사이다. request 함수 안에 넣기



내부 로직

1. 토큰이 만료되기 5분 전 ~ 토큰 만료
   1. -&gt; refresh token으로 갱신 -&gt; refresh 만료 -&gt; 로그인 화면으로 이동
2. 토큰이 만료되기 5분 이상 남음 (통과)



주요 함수

- adapt() : API 호출 전, 요청을 확인하고 작업을 수행하는 함수
- retry() : API 호출 후, 결과가 Error인 경우, Error를 보고 다시 호출할지 정하는 함수



## 현재 구조에서는 어디에 넣어야 할까?

1. 지금 모든 request에 대해 인증 토큰을 필요로 한다.
2. request에는 각 역할을 하는 함수들이 순서대로 들어 있다.
3. 인증 토큰과 관련된 정보들은 UserSession에서 관리한다. (저장은 Keychain이 관리)
4. Interceptor 객체가 