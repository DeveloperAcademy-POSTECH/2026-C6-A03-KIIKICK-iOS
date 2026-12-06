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



- `request()` 함수는 `execute()` 함수를 실행하고 결과를 디코딩할 때는 `decode()`를 쓴다.
- `execute`는 `Request`를 수행한다.

# Endpoint

1. **선언** : `Respository/Network/API/` 도메인별 `enum` 에 `static` 함수로, `Endpoint<R>`만 리턴 (네트워크 직접 호출 없음). `R`을 `Envelope<T>`/`PageEnvelope<T>`/`Void` 중 어떤 걸로 고르는지 기준 포함
2. **조립** : `Endpoint` 생성자 파라미터(`path`/`method`/`queryParameters`/`bodyParameters`/`multipartBody`/`headers`) 표로 정리, `bearerHeaders()`·`idempotencyHeaders()` 합성 예시
3. **호출** : `Provider.request(with:)` / `requestWithoutResponse(with:)` 실제 호출 코드, `Envelope`를 벗기지 않고 그대로 반환한다는 점
4. **에러 처리** : `NetworkError` `catch`, 특정 상태코드(404 등) 분기하는 실제 패턴(`VenueStore.swift`)
5. **테스트/프리뷰** : `MockProvider` 교체 방식

# 현재 코드 구조 파악

`UserSession` 싱글톤을 알아보자 

1. `View`에서 의존 : `AppRouter`, `HomeView`, `LoginView` 등이 사용
2. Authorization Header를 생성 : `bearerHeaders`가 `UserSession`으로 만듬
3. 로그인 여부, 토큰, 만료 시점, `UserId` 등을 관리
4. 세션 쓰기 삭제



```mermaid
flowchart LR

subgraph Core
  U[UserSession]
  bH[bearerHeaders]
end

subgraph Features
  V[View] -->|직접 호출| U
end

subgraph Network
  API["도메인 Endpoints\n(AuthEndpoints 등)"]
  V --> API
  API -->|일부 도메인만 호출| bH[bearerHeaders] --> U
  API -->|헤더 포함해서 생성| E[Endpoint]
  V -->|request with: Endpoint| P[Provider]
  PI[ProviderImpl] -->|Implements| P
  PI -->|실행 시점엔 이미 완성된 값| E
  U --> |양방향 의존| API
end

```



## 문제점

1. View가 직접 access token을 재발급 받고 (UserSession의 함수 활용) Network에는 이를 수행하는 함수나 로직이 존재하지 않음
2. 순환 의존이 발생함

# Interceptor

`Interceptor` 객체의 역할, API 요청 전에 어떤 임의의 작업을 하는 객체. 주로 토큰 검사이다.



## 내부 로직

1. 토큰이 만료되기 5분 전 ~ 토큰 만료
   1. -&gt; `refresh token`으로 갱신 -&gt; refresh 만료 -&gt; 로그인 화면으로 이동
2. 토큰이 만료되기 5분 이상 남음 (통과)



## 주요 함수

- `adapt()` : API 호출 전, 요청을 확인하고 작업을 수행하는 함수
- `retry()` : API 호출 후, 결과가 Error인 경우, Error를 보고 다시 호출할지 정하는 함수



&nbsp;

# 개선중



1. UserSession에서 Network를 부르는 함수들을 제거를 통해 양방향 의존을 제거
2. 