---
id: 30
type: bug
title: backend-key 가 내는 키를 세션의 base URL 에 묶기
priority: medium
tags: [model:deep, effort:high]
depends_on: []
created_at: 2026-12-15T17:54:37Z
updated_at: 2026-12-15T18:16:53Z
completed_at: 2026-12-15T18:16:53Z
status_history: [2026-12-15T17:54:37Z to-do, 2026-12-15T17:55:33Z in-progress, 2026-12-15T18:15:16Z in-review, 2026-12-15T18:16:53Z done]
session: 8674de79-30bd-4a8f-ae43-d0262272d0af
session_started_at: 2026-12-15T17:55:32Z
commits: [a70ebc1bfd31dab663a44587af5ebb642ce8b451]
---

## 목표

`claude-switch backend-key <kind>` 가 내는 키를 그 키의 엔드포인트에 묶는다. 지금은 세션 프로필 · 전역 settings.json 이 `ANTHROPIC_BASE_URL` 을 쓴 시점의 값으로 고정하는데, apiKeyHelper `backend-key <kind>` 는 부를 때마다 그 kind 의 지금 키를 읽는다. 그래서 base 와 키가 엇갈릴 수 있다.

## 결함 (main eb0fb3b, push 뒤 보안 검토가 MEDIUM 으로 낸 것. 코드로 확인, 재현 안 함)

| kind | 일어나는 일 | 코드 |
|---|---|---|
| custom | base A 로 프로필을 쓴 뒤 `custom set --base B --token TB` 를 실행하면, 그 프로필의 세션이 TB 를 A 로 보낸다 | `Engine.swift` 의 `sessionCredential` · `backendKey`, `custom.token` |
| strata | `backend-key strata` 는 포트 순서로 키가 있는 첫 instance 의 `api_key` 를 낸다. 프로필의 base 와 다른 instance 의 키가 그 host:port 로 갈 수 있다(k23 c3 의 「Strata instance 가 여럿일 때」와 같은 자리) | `Discovery.swift` 의 `strataKey` |
| omlx | oMLX 의 host · port 가 바뀌면 옛 base 로 지금 키를 보낸다(127.0.0.1 안이라 위험은 낮다) | `readOMLXSettings` |

이 구조는 카드 k18 · k23 이 만들었고 origin/main 에 push 됐다.

## 바꿀 것

- apiKeyHelper(Claude Code)와 Codex 프로필의 `auth.args` 가 `backend-key` 에 그 세션의 base 를 함께 넘긴다. `backend-key` 는 그 base 가 지금 kind 의 설정과 같을 때만 키를 낸다. 다르면 stdout 0바이트 · 종료 코드 1 · stderr 에 다시 쓰는 명령(`claude-switch profile <kind>` 등) 한 줄. 인자 형식(예: `--for <url>`)과 비교 기준(scheme · host · port 정규화, Codex 의 `/v1` 접미사)은 이 카드가 정하고 `[result]` 에 적는다.
- strata 는 base 의 host:port 와 맞는 instance 파일의 `api_key` 를 낸다(포트 순서의 첫 instance 가 아니다). 맞는 instance 가 없으면 위와 같은 실패.
- base 를 넘기지 않은 옛 형식(`backend-key <kind>` 만)은 strata · custom 에서 키를 내지 않는다(종료 코드 1, stderr 에 다시 쓰는 명령). omlx 의 옛 형식을 어떻게 할지는 정해서 이유와 함께 `[result]` 에 적는다. 옛 형식이 남는 자리: 설치본(3f4ce0c · eb0fb3b)이 쓴 `~/.claude/profiles/*.json`, Codex 프로필, 전역 settings.json(지금은 official 이라 없음).
- `isManagedApiKeyHelper` 가 새 형식을 관리 helper 로 판정하게 한다(k18 이 정한 판정, 사용자 helper 보존이 깨지지 않게).
- 세션 프로필 · 전역 전환 · Codex 프로필 · `local command` 출력(`secret.helper`)이 모두 한 함수(`sessionCredential` 계열)에서 helper 명령을 받게 한다. 같은 조립을 여러 곳에 쓰지 않는다(전역 규약 §2).
- 문서: `docs/04_omlx_codex_local_cli.md` 4.3.3 · 4.5.3, `SECURITY.md` 의 backend-key 설명, `TESTING.md` 의 실행 확인 절, README 두 판의 helper 형식 줄.

## 실행으로 확인

설정 폴더는 임시 폴더(`CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_STRATA_INSTANCES` · `CLAUDE_SWITCH_KEYCHAIN_FILE`). 엔드포인트는 127.0.0.1 모의 서버 두 개(A · B, 받은 자격 증명의 출처 이름만 기록하고 값은 기록하지 않는다. k23 의 방식. `tests/mock_omlx.py` 를 참고). 실제 Strata · 실제 oMLX 에 요청을 보내지 않는다.

| 확인 | 기대 |
|---|---|
| 고치기 전 실행 파일(eb0fb3b): custom base A 프로필을 쓰고 `custom set --base B --token TB` 뒤 그 프로필로 `claude -p` | A 가 TB 를 받는다(결함 재현) |
| 고친 실행 파일: 같은 순서 | A 가 받은 자격 증명 0건, 세션은 인증 실패로 끝난다. 새로 쓴 프로필의 세션은 B 에 TB 만 보낸다 |
| strata instance 파일 두 개(포트 P1 · P2, 키 K1 · K2): P2 의 프로필로 세션 | P2 모의 서버가 K2 만 받는다. 고치기 전 실행 파일은 K1 을 보낸다(재현) |
| P2 instance 파일을 지운 뒤 같은 세션 | helper 종료 코드 1, 키 0건 |
| omlx: settings.json 사본의 port 를 바꾼 뒤 옛 프로필의 helper | 이 카드가 정한 동작대로 |
| 옛 형식 helper(`backend-key custom` 만) | 종료 코드 1, stdout 0바이트 |
| Codex 프로필(`profile omlx --tool codex`)의 `auth.args` 와 `local command omlx --tool codex --format json` 의 `secret.helper` | 새 형식. 둘이 같다 |
| k18 의 `tests/probe_apikeyhelper.py` · `tests/probe_backend_key.sh` | 새 형식에 맞게 고치고 돌려 결과를 적는다 |
| 모든 출력 · 프로필 · 모의 서버 기록 | 시험용 키 0건(`grep -c -F -f`) |

일부러 깨 보기: base 비교를 빼고 빌드해 첫 줄의 결함이 다시 나는 것을 보고 되돌린다(§8 ③).

## 하지 않을 것

- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).
- 실제 `~/.claude` · `~/.codex` · `~/.omlx` · `~/.strata` · Keychain 을 쓰지 않는다.
- 단위 시험 파일 · 시험 대상을 만들지 않는다(전역 CLAUDE.md §16). 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh`. 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 설계 문서와 다르게 해야 하거나 위 「바꿀 것」으로 정할 수 없는 자리가 생기면 고치기 전에 `[question]` 으로 올린다.

## 끝난 판정

1. 빌드 종료 코드 0.
2. 위 표를 모두 실행하고 명령 · 결과를 `[result]` 에 표로 적는다.
3. 일부러 깨 보기 결과.
4. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약 · 정한 인자 형식과 비교 기준 · omlx 옛 형식의 처리와 이유 · 설계 문서와 달라진 점을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k30 at=2026-12-15T17:55:33Z

claude --bg 로 시작했다. session=8674de79-30bd-4a8f-ae43-d0262272d0af model=opus(model:deep) effort=high

### c2 [progress] from=k30 to=switch-sub-local,main at=2026-12-15T18:04:45Z

코드 수정 · 빌드 종료 코드 0(worktree-k30-backend-key-base-binding, 커밋 전). 형식: backend-key <kind> --for <base URL>, sessionCredential(kind, endpoint:) 이 helper argv 를 내고 profile · switch · Codex auth.args · secret.helper 가 그것을 쓴다. 고치기 전 실행 파일은 ~/Library/Developer/claude-switch-build/k30-base 에 빌드했다. 다음: 모의 서버 A·B 로 실행 확인 표.

### c3 [progress] from=k30 to=switch-sub-local,main at=2026-12-15T18:08:20Z

실행 확인: eb0fb3b 실행 파일로 custom(A 가 TB 받음) · strata(P2 가 K1 받음) 재현. 고친 실행 파일은 A 에 빈 자격 증명만(Claude Code 가 helper 실패 시 x-api-key 빈 값을 보낸다), 세션 exit 1. 다음: 일부러 깨 보기, probe 두 개 갱신, 문서.

### c4 [result] from=k30 to=switch-sub-local,main at=2026-12-15T18:15:16Z

[result] k30: backend-key 가 내는 키를 helper 를 쓴 base URL 에 묶었다

커밋 a70ebc1, 브랜치 worktree-k30-backend-key-base-binding (worktree .claude/worktrees/k30-backend-key-base-binding). push 하지 않았고 main 에 합치지 않았다.

## 정한 것

| 항목 | 정한 값 |
|---|---|
| 인자 형식 | `backend-key <kind> --for <base URL>`. Claude Code 의 apiKeyHelper 는 `"<exe>" backend-key <kind> --for '<ANTHROPIC_BASE_URL>'`(URL 은 `shellQuote` 로 작은따옴표). Codex 는 `auth.args = ["backend-key","omlx","--for","<base_url>"]`, 곧 `<base>/v1` |
| 비교 기준 | `endpointIdentity`: scheme · host 를 소문자로, port 가 없으면 scheme 기본값(80 · 443), path 끝의 `/` 제거, path 는 비교하고 query · user info 는 비교하지 않는다. `--for` 가 kind 의 base 와 같거나 base + `/v1` 이면 통과. host 이름은 풀지 않는다(`localhost` 와 `127.0.0.1` 은 다르다) |
| kind 별 비교 대상 | omlx: `~/.omlx/settings.json` 의 접속 주소(`server.host` · `server.port` · `tls.enabled`, `readOMLXSettings().base`). strata: `http://host:port` 가 `--for` 와 같은 instance 파일의 `api_key`(포트 순서의 첫 instance 가 아니다). custom: `custom set` 의 base |
| 거절 | stdout 0바이트, 종료 코드 1, stderr 한 줄: `backend-key <kind>: <for> is not <kind>'s address now (<지금 주소>). Write it again: claude-switch profile <kind> [| claude-switch profile omlx --tool codex] | claude-switch switch <kind>` |
| omlx 옛 형식 | strata · custom 과 같이 거절한다. 이유 두 가지: ① omlx 만 남기면 키를 다루는 방식이 두 가지가 된다(설계 Q3 이 버린 안). ② oMLX 의 접속 주소는 늘 127.0.0.1 이 아니다(`server.host` 의 첫 주소). 대가: 설치본(3f4ce0c · eb0fb3b)이 쓴 `~/.claude/profiles/omlx.json` 과 `~/.codex/ccswitch-omlx.config.toml` 은 `claude-switch profile omlx`, `claude-switch profile omlx --tool codex` 를 다시 돌릴 때까지 키를 받지 못한다. stderr 가 그 명령을 적는다 |
| `isManagedApiKeyHelper` | `keychain-key`, `backend-key <kind>`(옛 형식), `backend-key <kind> --for <한 단어>` 셋을 관리 helper 로 판정. 옛 형식을 계속 관리 helper 로 보는 이유: 사용자 것으로 보면 `switch console` 때 Store 에 저장했다가 되돌려 놓는다 |
| 조립 한 곳 | `sessionCredential(kind, endpoint:discoveredToken:)` 가 helper argv 를 낸다. 세션 프로필(`writeProfileFile`), 전역 `switch strata|custom|omlx`, Codex 프로필(`writeCodexProfile`), `local command` 의 `secret.helper`(`SessionProfile.credential`)가 모두 그 값을 쓴다. console 의 `keychain-key` 는 `consoleKeyHelper()` 한 곳 |

## 실행 확인 (Claude Code 2.1.346, 설정 폴더는 모두 임시 폴더, 모의 서버 A · B 는 127.0.0.1, `tests/probe_key_binding.sh`)

| 확인 | eb0fb3b 실행 파일 | 고친 실행 파일 |
|---|---|---|
| custom base A 프로필 → `custom set --base B --token TB` → 그 프로필로 `claude -p` | A 가 TB 를 받았다(재현) | helper 종료 코드 1, stdout 0바이트. A 는 `empty` 3건(helper 가 실패하면 Claude Code 가 `x-api-key: ""` · `Authorization: Bearer` 를 보낸다)을 받고 401, `claude -p` 종료 코드 1 `Your apiKeyHelper script is failing`. 자격 증명 0건 |
| `profile custom` 다시 → `claude -p` | B 가 TB | B 가 TB 만 |
| strata instance P1(K1) · P2(K2), P2 프로필로 세션 | B(P2)가 K1(재현) | B 가 K2 만 |
| P2 instance 파일 삭제 뒤 같은 세션 | B 가 K1 | helper 종료 코드 1, 0바이트. B 는 `empty`, `claude -p` 종료 코드 1 |
| omlx: settings.json 사본의 port 를 B 로 바꾼 뒤 옛 프로필의 helper | 종료 코드 0, KO | 종료 코드 1, 0바이트, stderr 에 `claude-switch profile omlx` |
| 옛 형식 `backend-key custom` · `strata` · `omlx` | 종료 코드 0, 32바이트 | 종료 코드 1, stdout 0바이트 |
| Codex `auth.args` 와 `local command omlx --tool codex --format json` 의 `secret.helper` | 둘 다 `["backend-key","omlx"]` | 둘 다 `["backend-key","omlx","--for","http://127.0.0.1:<A>/v1"]`, 같다 |
| 전역 `switch omlx` (별도 실행) | - | settings.json 의 apiKeyHelper 가 `--for 'http://127.0.0.1:<port>'`, 실행하면 KO(cmp 0), `status` 가 `current: omlx`, `switch official` 뒤 apiKeyHelper 없음 |
| `tests/probe_backend_key.sh`(새 형식으로 고침) | - | 33줄: 종료 코드 0 이 7줄(주소 같음 · 끝 `/` · `/v1` · scheme 대문자 · strata 두 번째 instance · custom · custom 끝 `/`), 1 이 22줄(port · host 이름 · path 다름, URL 아님, 옛 형식, 키 없음 등), 2 가 4줄(usage). 종료 코드 0 줄의 stdout 은 시험 키와 같다(cmp 0) |
| `tests/probe_apikeyhelper.py`(새 형식 · 옛 형식 줄을 더함) | - | 16줄. 두 형식 다 관리 helper 로 판정되어 사용자 helper 가 `switch official` 뒤 되돌아왔다. `/opt/x backend-key omlx --for http://h` 는 사용자 것으로 남았다. 다른 키 유지 16/16 |
| 모든 출력 · 프로필 · Codex 프로필 · 모의 서버 기록 | 0건 | 0건 (`grep -c -F -f`, 키 다섯 개, 파일 43개) |

일부러 깨 보기: k30 소스의 사본(`git ls-files src dist` 를 임시 폴더로 복사)에서 `endpointMatches` 를 `return true` 로 바꿔 빌드했다. 그 실행 파일은 eb0fb3b 열과 같은 결과를 냈다(A 가 TB, B 가 K1). worktree 의 소스는 바꾸지 않았으므로 되돌릴 것이 없었고, 커밋한 빌드로 표를 다시 돌려 같은 결과를 확인했다.

정리 안 된 것 한 가지: eb0fb3b 실행 파일로 표를 네 번 돌렸는데 그중 한 번 `profile strata` 가 `cannot write profile (backend not serving?)` 로 끝났다. 원인은 찾지 못했다. 모의 서버 하나에 두 실행 파일로 `profile strata` 를 15번씩 돌린 결과는 15/15 · 15/15 였다.

빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k30 zsh dist/build_app.sh` 종료 코드 0.

## 파일별 diff 요약 (17개 파일, +577 −149)

| 파일 | 바뀐 것 |
|---|---|
| `src/.../Engine.swift` | `SessionCredential` 이 helper argv(`helper`)를 갖고 `apiKeyHelper` 는 그 shell 줄. `sessionCredential(_:endpoint:discoveredToken:)`. `consoleKeyHelper` · `apiKeyHelperLine` · `endpointIdentity` · `endpointMatches` · `BackendKeyRefusal` · `backendKey(_:for:) throws`. `managedApiKeyHelperCommand` 삭제. `writeProfileFile` 이 credential 을 한 번 만들어 반환, `switch` 의 strata · custom · omlx 가 sessionCredential 을 쓴다. `SessionProfile.credential`. strata 판정에 `inst.base` |
| `src/.../CLI.swift` | `backend-key <kind> [--for <URL>]` 파싱, 거절 줄을 stderr 로, 종료 코드 1 |
| `src/.../SettingsEditor.swift` | `BACKEND_KEY_FOR_ARG`, `isManagedApiKeyHelper` 가 `--for` 형식도 판정 |
| `src/.../CodexProfile.swift` | `auth.command` · `auth.args` 를 `sessionCredential(kind, endpoint: base + "/v1")` 의 argv 로, `CodexProfile.credential` |
| `src/.../LocalCLI.swift` | `secretJSON` 이 `profile.credential.helper` 를 낸다. `shellQuote` 를 모듈 안에서 쓰도록 `private` 를 뗐다 |
| `src/.../Discovery.swift` | `StrataInstance.base`, `strataKey` 삭제 |
| `src/.../SessionAsk.swift` | `apiKeyHelperLine(consoleKeyHelper())` |
| `src/.../Core.swift` | usage 두 판의 backend-key 줄 |
| `tests/mock_cred_origin.py` (새 파일) | 받은 자격 증명의 이름만 기록하는 모의 서버. 키가 없는 `POST /v1/messages` 에 401 |
| `tests/probe_key_binding.sh` (새 파일) | 위 표를 내는 실행 스크립트 |
| `tests/probe_backend_key.sh` | 새 형식으로 다시 씀. 실제 `~/.omlx/settings.json` 을 읽던 줄을 뺐다 |
| `tests/probe_apikeyhelper.py` | `--for` 형식 · 옛 형식 · 사용자 값 줄 |
| `docs/04_omlx_codex_local_cli.md` | 4.3.3(형식 · 비교 기준 · kind 별 표 · 옛 형식), 4.3.6 예시, 4.4.2 TOML 예시와 `auth.command` 줄, 4.5.3 JSON 예시와 표, Q3 |
| `SECURITY.md` · `TESTING.md` · `README.md` · `README.ko.md` | helper 형식 줄. TESTING 에 J 표 두 줄과 절 M(이 실행) |

## 설계 문서와 달라진 점

- docs/04 4.3.3 은 `backend-key <kind>` 가 키를 늘 내는 것으로 적었다. 지금은 `--for` 와 그 kind 의 지금 주소가 같을 때만 낸다(4.3.3 · Q3 을 고쳤다).
- 4.5.3 의 `secret.helper` 는 kind 까지였는데 지금은 `--for <URL>` 이 붙는다. Codex 는 `/v1` 이 붙은 `base_url` 이다.
- 4.8 의 C2 · C8 실행 확인 줄(`backend-key omlx | wc -c`, `backend-key strata`)은 옛 형식 그대로 두었다. 그 카드의 실행 기록이라 고치지 않았다. TESTING.md 절 L 의 `switch omlx` 줄도 같은 이유로 두었다.

## 결정해 줄 것

- 설치본(/Applications, eb0fb3b)이 쓴 프로필 · Codex 프로필은 이 커밋을 설치하면 키를 받지 못한다. 설치 카드에서 `claude-switch profile omlx`(필요하면 `--tool codex`, strata · custom)를 다시 돌리는 단계를 넣을지 정해 주세요.
