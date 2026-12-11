# 3. 로컬 API 브리지/프록시 융합 분석 및 실측 기반 실현 가능성 보고서

작성 및 실측일: 2026-11-29  
대상 브랜치/워크트리: `analyze_gemini_integration_feasibility`  
측정 환경: macOS, Claude Code `2.1.332` (`/opt/homebrew/bin/claude`), `ClaudeAPISwitch.app`  
참조 문서: [01_findings.md](01_findings.md), [02_design.md](02_design.md), [SECURITY.md](../SECURITY.md)

---

## 3.1 최종 결론 (실측 검증 완료)

1. **핵심 실측 결과 — Console API 키의 크레딧은 대화형 Claude Code에서 '우회 없이' 정식 사용 가능함**:  
   Console API 키로 4단계 요청을 보내 **4단계 모두 `HTTP 200` 정상 응답**을 확인했다.
   - `[1/4]` 공식 `GET https://api.anthropic.com/v1/models` (`x-api-key` + `anthropic-version: 2023-06-01`) → **HTTP 200** (`claude-fable-5-2` 등 모델 목록 및 `"max_input_tokens": 1000000` 반환 확인)
   - `[2/4]` 공식 `POST https://api.anthropic.com/v1/messages` → **HTTP 200**
   - `[3/4]` `ANTHROPIC_API_KEY` 주입 상태의 일반 `claude -p` 실행 → **정상 응답 성공** (`ANTHROPIC_API_KEY ... takes precedence over your claude.ai login` 안내와 함께 OAuth 구독 대신 Console API 과금으로 즉시 전환됨)
   - `[4/4]` `claude --bare` 공식 최소 모드(OAuth/Keychain 완전 배제) → **정상 응답 성공 (`OK`)**
   > **왜 온라인 문서들에서 "Claude Code 제외"라고 안내되었는가?**  
   > 기본 OAuth 구독 로그인(`authMethod: oauth_token`) 상태에서는 주간 구독 한도만 쓰며 한도 도달 시에도 Console 크레딧으로 **자동 이월(spillover)되지 않는다**는 의미다. 명시적으로 `ANTHROPIC_API_KEY`를 주입(또는 로컬 프록시로 `x-api-key` 전달)해 API 과금 모드로 전환하면 헤더 변조나 우회 없이 **정식 경로로 Console 크레딧을 사용할 수 있다.**
2. **현 프로젝트(`Claude API Switch`)와의 융합 실현 가능성 — 100% 가능**:  
   현재 `Claude API Switch`에서 공식 API 키 전환이 안 되던 이유는 정책 차단이 아니라 현 코드의 2가지 로컬 서버 전용 가정(`HTTPKit.fetchModels`의 `anthropic-version` 헤더 누락, `Engine.switchTo`의 `ANTHROPIC_API_KEY` 삭제 및 5개 모델 슬롯 단일 덮어쓰기) 때문임이 실측으로 입증되었다.
3. **아키텍처 선택지 압축 (무프록시 `apiKeyHelper` 방식 vs Gemini 구상 `127.0.0.1` 로컬 브리지 방식)**:  
   Console 크레딧은 선불 잔액이므로, 자동 충전을 켜지 않은 계정은 잔액을 넘는 결제가 일어나지 않는다. 따라서 **데몬 없는 초경량 통합(옵션 A+)**만으로 목표 대부분을 달성할 수 있으며, **일별 세부 예산 하드캡·모델 라우팅·타사 API 확장**까지 원할 경우 Gemini 대화의 **내장 `127.0.0.1` 로컬 브리지(옵션 B)**로 갈 수 있다.

---

## 3.2 융합 의도 정리

- **문제 상황**: `Official Claude API` 프로필은 macOS Keychain(`Claude Safe Storage`)의 OAuth 구독만 사용하므로, `platform.claude.com` 의 Console 크레딧을 쓰는 경로가 없었다.
- **융합 목표**: 기존 `Claude API Switch`(설정 전환기)에 API 토큰 직접 과금 경로(또는 `LM Studio`처럼 `127.0.0.1`로 붙는 로컬 브리지 서버)를 통합해, **`구독(OAuth)` ↔ `Console API 크레딧` ↔ `로컬 LLM(LM Studio / Strata)`** 3자 간을 메뉴바 원클릭 및 세션별 프로필(`claude --settings`)로 오가며 잔여 크레딧/토큰을 관리하려는 것이다.

```mermaid
flowchart LR
    subgraph Mode1["옵션 A+: 무프록시 네이티브 통합 (초경량)"]
        CC1["Claude Code"] -->|"settings.json apiKeyHelper 호출"| CS1["claude-switch keychain-key"]
        CS1 -->|"Keychain 조회 (평문 파일 없음)"| KC1["macOS Keychain"]
        CC1 -->|"x-api-key 직결"| API1["api.anthropic.com<br/>(Console 크레딧 차감)"]
    end
    subgraph Mode2["옵션 B: Gemini 구상 내장 로컬 브리지"]
        CC2["Claude Code"] -->|"ANTHROPIC_BASE_URL=http://127.0.0.1:PORT<br/>ANTHROPIC_AUTH_TOKEN=local-token"| PX["claude-switch 내장 프록시"]
        PX -->|"Keychain 키 주입 + SSE usage 실시간 집계<br/>일일 한도 초과 시 HTTP 429 차단"| API2["api.anthropic.com / 호환 게이트웨이"]
    end
```

---

## 3.3 실측으로 확인된 현 코드베이스 수정 포인트 3곳

실측(`[1/4]` JSON 응답 및 `claude --help` 검증)을 통해 현 프로젝트 코드에서 정확히 손봐야 할 지점이 모두 특정되었다.

| 파일 및 위치 | 현재 코드 동작 | 실측 결과 및 필요한 개선 |
| :--- | :--- | :--- |
| `src/Sources/claude-switch/HTTPKit.swift` (`fetchModels`, L67-L83) | `GET /v1/models`에 `anthropic-version` 헤더 미전송, 컨텍스트 길이는 `meta.n_ctx`만 파싱 | `"anthropic-version": "2023-06-01"` 추가 시 공식 API가 `HTTP 200`과 함께 `"max_input_tokens": 1000000`을 반환함(로컬 서버도 해당 헤더를 무시하므로 하위 호환 유지). `parseModels`에서 `max_input_tokens`도 함께 읽도록 확장 |
| `src/Sources/claude-switch/Engine.swift` (`envSet` L51-L62, `switchTo` L178-L180) | 토큰을 `ANTHROPIC_AUTH_TOKEN`에만 넣고 `ANTHROPIC_API_KEY`는 삭제. 선택 모델 1개를 `SONNET`/`OPUS`/`HAIKU`/`SMALL_FAST` 5개 변수에 일괄 복사 | 클라우드 API 프로필에서는 `ANTHROPIC_MODEL`만 지정(또는 기본 티어 유지)해야 백그라운드 경량 작업이 Haiku로 유지되어 크레딧 낭비를 막을 수 있음 |
| `src/Sources/claude-switch/Watch.swift` (`transcriptLoad`, L190-L205) | 트랜스크립트 `.jsonl`에서 `input_tokens`, `cache_read`, `cache_creation`만 합산 | `output_tokens`를 함께 읽어 모델별 단가를 곱하면 메뉴바와 `statusline`에서 세션/누적 추정 소진 금액($)을 즉시 표시 가능 |

---

## 3.4 융합 아키텍처 최종 옵션 비교 (재분석 반영)

실측 과정에서 Claude Code `2.1.332`의 공식 `"apiKeyHelper"` 설정 지원과 Console 크레딧이 선불 잔액이라는 점이 확인됨에 따라, 실용적인 선택지는 아래 3가지로 명확히 정리된다.

| 구분 | **옵션 A+: 무프록시 `Console API` 프로필 + `apiKeyHelper`** (신규 발굴 · 최우선 추천) | **옵션 B: 내장 `127.0.0.1` 로컬 프록시 브리지** (Gemini 대화 원안) | **옵션 C: 외부 변환 라우터(LiteLLM 등) 연동** |
| :--- | :--- | :--- | :--- |
| **동작 방식** | 프록시 서버 없이 `BackendKind.console`(또는 `.apikey`) 추가. 실제 키는 macOS Keychain에 저장하고 `settings.json`의 `apiKeyHelper`가 `claude-switch`를 호출해 런타임 주입(또는 `env.ANTHROPIC_API_KEY` 사용) | `claude-switch`가 `127.0.0.1:<port>` 소켓을 열고 `settings.json`에는 로컬 주소·더미 토큰만 기록. 프록시가 업스트림으로 SSE 패스스루 및 실시간 과금 집계 수행 | Gemini API / OpenAI / OpenRouter 프로토콜 변환을 수행하는 로컬 게이트웨이를 `LM Studio`처럼 감지·기동·전환 |
| **`settings.json` 평문 키 은닉** | **완전 은닉 가능** (`apiKeyHelper` 사용 시 파일에 키 미기록) | **완전 은닉 가능** (Keychain에만 보관) | **완전 은닉 가능** |
| **SECURITY.md 무소켓 원칙** | **100% 유지** (네트워크 리스너 불필요, 상주 메모리 0) | 개정 필요 (`127.0.0.1` 로컬 소켓 오픈 및 상주 필요) | 유지 (외부 프로세스가 담당) |
| **크레딧 보호 / 한도 제어** | 자동 충전을 켜지 않으면 선불 잔액이 하드캡 + `Watch.swift`로 추정 사용액 표시 | **일별/세션별 세부 달러 한도 실시간 HTTP 429 강제 차단 가능** + 멀티 키 자동 폴백 가능 | 라우터 자체 예산/폴백 기능 활용 |
| **구현 난이도 / 코드량** | **매우 낮음 (~100~150 LOC)** | 중간 (~350~500 LOC, `Network` + `URLSession` 스트리밍) | 낮음 (~120~180 LOC) |
| **적합한 경우** | **현 프로젝트의 미니멀 철학을 지키면서 Console 크레딧 ↔ OAuth 구독 ↔ 로컬 LLM 전환을 가장 깔끔하게 완성하고 싶을 때** | **프록시 단에서 요청별 정밀 로깅, 일일 예산 강제 차단, 동적 모델 리라이팅까지 직접 통제하고 싶을 때** | **Anthropic 외에 Google Gemini API 등 타사 모델 토큰까지 Claude Code에 물리고 싶을 때** |

---

## 3.5 요약 및 다음 결정 포인트

1. **팩트 확정**: Console API 키의 크레딧은 어떠한 편법/우회 없이도 정식 API 키 경로로 Claude Code에서 바로 사용할 수 있음이 실측으로 확인되었다.
2. **권장 선택**:
   - **"가장 가볍고 안전하게(데몬 없이) 키체인 기반으로 구독 ↔ Console API 크레딧 ↔ 로컬 모델을 스위칭하겠다"** → **옵션 A+** 진행
   - **"Gemini 대화에서 구상한 것처럼 로컬 `127.0.0.1` 중계 서버를 직접 띄워 실시간 트래픽·비용 차단기와 라우팅 계층을 갖겠다"** → **옵션 B** 진행
   - 두 옵션을 단계적으로(1차 옵션 A+ 구현 후 필요 시 옵션 B 프록시 레이어 추가) 진행하는 것도 구조상 매끄럽게 호환된다.
