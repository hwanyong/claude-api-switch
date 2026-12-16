---
id: 23
type: task
title: strata · custom 토큰을 backend-key 로 옮기기 (C8)
priority: high
tags: [model:deep, effort:high]
depends_on: [22]
created_at: 2026-12-14T10:09:07Z
updated_at: 2026-12-14T12:53:57Z
completed_at: 2026-12-14T12:53:57Z
status_history: [2026-12-14T10:09:07Z to-do, 2026-12-14T12:45:13Z in-progress, 2026-12-14T12:52:17Z in-review, 2026-12-14T12:53:57Z done]
session: d99ab953-3adc-4b30-9059-2a7ec77577bf
session_started_at: 2026-12-14T12:45:12Z
commits: [76abf6546ef6c2dd82c281ff2342cba53d6ef243]
---

## 목표

설계 문서 `docs/04_omlx_codex_local_cli.md`(카드 k15 가 정하고 main 에 합쳤다) 4.8절의 카드 **C8** 를 구현한다: strata · custom 의 세션 프로필과 전역 전환에서 토큰을 빼고 `backend-key` 로 얻게 하기.

## 범위

- 4.8절 표의 C8 줄(바꿀 것 · 고칠 파일 · 실행으로 확인 · 일부러 깨 보기)이 이 카드의 범위다. 그 줄에 없는 파일을 고쳐야 하면 `[question]` 으로 올린다.
- 함께 읽을 절: 4.3.3, 4.9 Q3.
- 4.9절의 결정 다섯 가지(사용자 결정 2026-12-14)를 따른다.
- 확인에 Strata 가 서비스 중이어야 한다. 카드를 시작할 때 `127.0.0.1:18500` 에서 응답을 기다리는 프로세스가 없으면 Strata 를 띄우지 말고 `[question]` 으로 올린다(사용자가 띄운다).
- 보안 경계라 effort high 로 띄웠다.

## 메인 세션이 더한 범위 (k26 리뷰, 2026-12-14)

- 카드 k26 이 세션 프로필의 관리 키를 빈 값으로 적고 `apiKeyHelper` 를 `sessionProfileApiKeyHelper(for:)`(`Engine.swift`) 한 곳에서 정하게 했다(console · omlx 는 관리 helper, 나머지는 `""`). 이 카드가 strata · custom 을 `backend-key` 로 옮기면 그 kind 의 helper 도 그 함수에서 정하고, `sessionProfileEnv` 의 빈 값 규칙과 함께 동작하는지 k26 의 방식(전역 helper · 전역 env 가 있는 임시 `CLAUDE_CONFIG_DIR`, 127.0.0.1 모의 서버)으로 확인한다. k26 의 측정 스크립트는 그 카드의 `[result]`(c8, `kanban/4-done/` 의 k26 카드)에 경로가 있다.
- 토큰 없이 선언한 custom: lmstudio(`Discovery.swift` 의 자리표시 값 `"lmstudio"`)처럼 자리표시 토큰을 적는다(메인 세션 결정, k26 c8 의 선택지 A). 자리표시 값은 키가 아니므로 사용자 결정 Q3 에 어긋나지 않는다. 지금은 `apiKeyHelper` 와 `ANTHROPIC_AUTH_TOKEN` 이 둘 다 `""` 이라 구독 로그인이 있는 Mac 에서는 그 OAuth 토큰이 custom 서버로 갈 수 있다. 확인: 토큰 없는 custom 프로필의 세션이 모의 서버에 자리표시 토큰을 보내고 다른 출처의 자격 증명을 보내지 않는다.

## 메인 세션이 더한 범위 (k22 리뷰, 2026-12-14)

- **Strata 확인은 127.0.0.1 모의 서버로 한다.** 2026-12-14 지금 `127.0.0.1:18500` 에서 응답을 기다리는 프로세스가 없다. 위 「범위」의 「Strata 가 서비스 중이어야 한다 … `[question]` 으로 올린다」 줄 대신 이것을 따른다. Strata 를 띄우지 않고, 실제 Strata 에 요청을 보내지 않는다(그때 Strata 가 떠 있어도 같다). `Paths.strataInstances`(`Core.swift`, 지금 `~/.strata/data/native-instances` 고정)에 기존 재정의 변수(`CLAUDE_SWITCH_OMLX_HOME` 등)와 같은 형식의 `CLAUDE_SWITCH_STRATA_INSTANCES` 를 더하고, 임시 폴더에 instance 파일(port 는 모의 서버, `api_key` 는 시험용 값)을 두어 k26 의 방식으로 잰다. 실제 `~/.strata` 는 읽기만 하고 쓰지 않는다. 확인할 것: `backend-key strata` 의 stdout 이 그 instance 파일의 `api_key` 와 같다(`cmp`). strata 세션이 모의 서버에 그 값만 보내고 다른 출처의 자격 증명을 보내지 않는다. 프로필 · 전역 settings 사본 · `local` 출력에서 시험용 키 0건. 4.8 의 C8 줄이 실제 Strata 를 전제한 항목이면 모의 서버로 바꾼 것을 `[result]` 의 「설계 문서와 달라진 점」에 적는다.
- **`LocalCLI.swift` 도 고친다**(카드 k22 가 main 에 더한 파일, C8 파일 목록 밖이어도 이 카드에서 고친다). 지금 `secretJSON` · `holdsSecret` 은 strata · custom 프로필을 「`resolved_at` write time, `by` env ANTHROPIC_AUTH_TOKEN」, `files[].holds_secret` true 로 낸다(4.5.3 이 C8 까지로 정한 값). 이 카드가 strata · custom 을 `backend-key` 로 옮기면 그 출력도 실제와 맞춘다: strata 와 토큰이 있는 custom 은 `by` apiKeyHelper · `resolved_at` run time · `helper` [실행 파일, backend-key, kind], `holds_secret` false. 토큰 없는 custom 의 자리표시 값은 키가 아니므로 `holds_secret` false 로 내고 `secret` 을 어떻게 적었는지 `[result]` 에 적는다. 확인: `local command strata --format json` · `local command custom --format json`(토큰 있음 · 없음)의 `secret` 과 `files[].holds_secret`.

## 지킬 것 (구현 카드 공통)

- 단위 시험 파일 · 시험 대상을 만들지 않는다(전역 CLAUDE.md §16). 실행으로 확인한다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh`, 종료 코드 0. 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 파일을 쓰는 실행은 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` 을 임시 폴더로 준다. 실제 `~/.claude/settings.json` · `~/.omlx` · `~/.codex` · 앱 설정 폴더 · Keychain 을 쓰지 않는다. 이 변수로 경로가 바뀌지 않는 자리를 만나면 쓰기 전에 멈추고 `[question]` 으로 올린다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다. 출력에 키가 없는지는 값을 화면에 내지 않는 방식(`grep -c -F -f <키 파일>` 등)으로 센다.
- oMLX 에는 확인에 필요한 만큼만 요청한다(단발, 짧은 출력). oMLX 설정을 바꾸거나 다시 시작하지 않는다. 카드 k16(oMLX 실행 시험)이 같은 시각에 돌 수 있다.
- 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽고 따른다.
- 이 카드의 브랜치에 커밋한다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다). push 와 `/Applications` 설치를 하지 않는다.
- 설계 문서와 다르게 해야 할 이유가 생기면 고치기 전에 `[question]` 으로 올린다.
- 메인 세션 switch_api_main 은 지금 ~/LOCAL 을 읽지 못해 diff 검토를 다른 세션을 거쳐 한다. `[result]` 에 아래 「끝난 판정」의 항목을 빠짐없이 적는다.

## 끝난 판정

1. 빌드 종료 코드 0.
2. 설계 문서 4.8절 표의 이 카드 줄에 있는 「실행으로 확인」 항목을 모두 실행하고, 명령과 결과를 `[result]` 에 표로 적는다.
3. 같은 줄의 「일부러 깨 보기」를 실행해 실패가 보이는 것을 적고 되돌린다(§8 ③).
4. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약 · 설계 문서와 달라진 점(없으면 「없음」)을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k23 at=2026-12-14T12:45:13Z

claude --bg 로 시작했다. session=d99ab953-3adc-4b30-9059-2a7ec77577bf model=opus(model:deep) effort=high

### c2 [progress] from=k23 to=switch-sub-local,main at=2026-12-14T12:47:40Z

worktree worktree-k23-backend-key-strata-custom 에 들어갔다(ea7bec6 포함 확인). 설계 4.3.3 · 4.5.3 · 4.8 · 4.9 와 Engine/Discovery/LocalCLI/SettingsEditor 를 읽었다. 다음: Paths.strataInstances 재정의 변수, backend-key strata · custom, 키 판정 한 곳(세션 프로필 · 전역 전환 공통), LocalCLI secret 출력 수정 후 빌드

### c3 [result] from=k23 to=switch-sub-local,main at=2026-12-14T12:52:16Z

## 커밋 · 브랜치
`76abf65` · `worktree-k23-backend-key-strata-custom`. main 에 합치지 않았고 push · `/Applications` 설치는 하지 않았다.

## 1. 빌드
`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0. 경고 · 오류 0줄(`grep -n "warning:\|error:"` 로 셌다). 커밋한 코드와 같은 상태로 빌드했고, 다른 카드가 공용 빌드 폴더를 덮을 수 있어 결과물을 `$CLAUDE_JOB_DIR/tmp/bin/after.app` 로 복사해 썼다.

실행 환경: `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_STRATA_INSTANCES` · `CLAUDE_SWITCH_KEYCHAIN_FILE`(시험용 Console 키) 을 모두 `$CLAUDE_JOB_DIR/tmp/run` 아래로 주었다. `CLAUDE_SWITCH_CONSOLE_BASE` 는 응답하는 프로세스가 없는 127.0.0.1:47932 로 주어 Console 탐지가 외부로 요청하지 않게 했다. Claude Code 2.1.346.
- Strata: 127.0.0.1 모의 서버(`$CLAUDE_JOB_DIR/tmp/mock.py`, 포트 47931)와 임시 instance 파일(`port` 47931, `api_key` 시험용 값). 실제 `~/.strata` 는 instance 파일의 키 이름과 길이만 읽었고 쓰지 않았다. 실제 Strata 에는 요청하지 않았다.
- 모의 서버는 요청마다 `x-api-key` · `Authorization` 이 어느 출처의 값인지 이름(strata-key · custom-token · global-token · console-keyfile · ph-strata · ph-custom)만 적고 값은 적지 않는다.
- 임시 전역 settings.json: `apiKeyHelper` = `"<claude-switch>" keychain-key`(`switch console` 뒤의 모양), `env` 에 `ANTHROPIC_AUTH_TOKEN`(시험용 값) · `ANTHROPIC_BASE_URL`(127.0.0.1:47999) · `ANTHROPIC_MODEL`. 세션 실행마다 이 상태에서 시작했다.
- oMLX: `local command omlx` 확인에만 `~/.omlx/settings.json` 사본을 썼다. oMLX 에는 discovery 요청만 갔다(세션 없음).

## 2. 실행으로 확인 (4.8 C8 줄과 메인 세션이 더한 범위)
| 확인 | 명령 | 결과 |
|---|---|---|
| `backend-key strata` 가 instance 파일의 키를 낸다 | `claude-switch backend-key strata > out` 과 instance 파일 `api_key` 를 `cmp` | 종료 코드 0, `cmp` 같음 |
| `profile strata` 에 `ANTHROPIC_AUTH_TOKEN` 값이 없다 (4.8 C8) | `claude-switch profile strata` | 종료 코드 0. `env.ANTHROPIC_AUTH_TOKEN` = `""`, `apiKeyHelper` = `"<exe>" backend-key strata`. `grep -c -F -f <키 파일>` 0 |
| strata 세션이 응답한다 (4.8 C8, 모의 서버로 바꿈) | `claude --settings profiles/strata.json -p "reply ok" --output-format json` (전역 helper · 전역 토큰 있음) | 종료 코드 0, `is_error` false, result `k23-mock-answer`. 모의 서버: POST 1건, `x-api-key` · `Authorization` 모두 strata-key. global-token · console-keyfile 0건 |
| 전역 `switch strata` | `claude-switch switch strata --no-autostart` 후 `claude -p` | 전환 종료 코드 0, `status` 첫 줄 `current: strata`. settings.json: `apiKeyHelper` = `backend-key strata`, `env` 에 `ANTHROPIC_AUTH_TOKEN` 없음(전역 토큰이 지워짐), 키 0건. 세션 종료 코드 0, POST 의 두 헤더 모두 strata-key |
| `switch official` 로 되돌림 | `claude-switch switch official` | 종료 코드 0, `apiKeyHelper` 없음, `env` 비었음 |
| custom(토큰 있음) | `custom set --base http://127.0.0.1:47931 --token <시험 값>` · `backend-key custom` · `profile custom` · 세션 | `backend-key custom` 출력이 선언한 토큰과 `cmp` 같음. 프로필 `apiKeyHelper` = `backend-key custom`, `AUTH_TOKEN` `""`, 키 0건. 세션 종료 코드 0, 두 헤더 모두 custom-token |
| custom(토큰 있음) 전역 전환 | `switch custom` 후 `claude -p` | `apiKeyHelper` = `backend-key custom`, `AUTH_TOKEN` 없음, 키 0건. 두 헤더 모두 custom-token |
| custom(토큰 없음) | `custom set --base … --model k23-model` · `backend-key custom` · `profile custom` · 세션 | `backend-key custom` 종료 코드 1, stdout 0바이트. 프로필 `apiKeyHelper` `""`, `AUTH_TOKEN` = 자리표시 값 `custom`. 세션 종료 코드 0, `Authorization` = ph-custom, `x-api-key` 없음. global-token · console-keyfile 0건 |
| custom(토큰 없음) 전역 전환 | `switch custom` 후 `claude -p` | 관리 helper(keychain-key) 가 지워지고 `AUTH_TOKEN` = `custom`. `Authorization` = ph-custom, `x-api-key` 없음 |
| `local command strata --format json` | | 종료 코드 0. `secret` = `{in_output: false, resolved_at: "run time", by: "apiKeyHelper", helper: [<exe>, "backend-key", "strata"]}`, `files[].holds_secret` false |
| `local command custom --format json` (토큰 있음) | | 종료 코드 0. `secret` 은 strata 와 같은 모양이고 helper 끝이 `"custom"`, `holds_secret` false |
| `local command custom --format json` (토큰 없음) | | 종료 코드 0. `secret` = `{in_output: false, resolved_at: null, by: null, helper: null}`, `holds_secret` false. lmstudio 가 자리표시 값으로 내던 모양과 같다. 자리표시 값은 키가 아니라서 출처를 적지 않았다 |
| omlx 출력이 그대로인가 (`secretJSON` 의 분기를 바꿔서) | `local command omlx --format json` · `--tool codex` | 둘 다 종료 코드 0. claude: `by` apiKeyHelper · helper `backend-key omlx`. codex: `by` `model_providers.ccswitch-omlx.auth`. `holds_secret` false |
| JSON 형식 | `python3 -m json.tool` (local command 출력 3개) | 모두 통과 |
| 키 0건 | `grep -c -F -f <키 파일>`: 프로필(strata · custom · omlx), `profile` 출력, `local command` 출력 6개, `local status --json`, 세션 stdout/stderr, 임시 전역 settings.json(전환 뒤), `switch.jsonl` | 모두 0. 검사 자체는 키 파일과 고치기 전 임시 전역 settings.json 에 걸어 각각 1 이 나오는 것을 확인했다 |

## 3. 일부러 깨 보기
| 깬 것 | 결과 | 되돌림 |
|---|---|---|
| instance 파일 이름을 `.json.renamed` 로 바꿈 (4.8 C8) | `backend-key strata` 종료 코드 1, stdout · stderr 0바이트 | 이름을 되돌린 뒤 `cmp` 같음 |
| strata 프로필 사본에서 `apiKeyHelper` 줄을 뺌 | 세션 종료 코드 0 이지만 두 헤더 모두 console-keyfile(전역 helper 상속) | 사본만 깼다 |
| 토큰 없는 custom 프로필 사본에서 `AUTH_TOKEN` 을 `""` 로 바꿈 | 종료 코드 1 `Login expired`, 요청 0건. 임시 설정 폴더에 로그인이 없어서다. 로그인이 있는 Mac 이면 그 OAuth 토큰이 쓰일 자리다 | 사본만 깼다 |

## 4. 파일별 diff 요약 (96줄 추가, 36줄 삭제)
| 파일 | 바꾼 것 |
|---|---|
| `Engine.swift` | `sessionProfileApiKeyHelper(for:)` 대신 `sessionCredential(_:discoveredToken:)` 를 두었다. 세션 프로필과 전역 전환이 함께 쓰는 판정이고 helper 와 env 토큰을 함께 정한다(console · omlx 관리 helper / strata · custom 은 키가 있으면 `backend-key <kind>`, 없으면 자리표시 토큰 / lmstudio 는 찾은 토큰 / 나머지는 없음). `backendKey` 에 strata · custom 을 더했다. `switchTo` 의 lmstudio · strata · custom 분기는 helper 를 쓰면 `setApiKeyHelper`, 안 쓰면 관리 helper 를 지우고, 토큰을 쓰지 않을 때는 `ANTHROPIC_AUTH_TOKEN` 을 지운다. `writeProfileFile` 은 같은 판정으로 env 토큰과 `apiKeyHelper` 를 적는다 |
| `Discovery.swift` | `strataKey()`(포트 순서로 키가 있는 첫 instance 파일의 `api_key`, 파일만 읽음)와 `placeholderToken(for:)`(kind 이름 그대로) 를 더했다. lmstudio 의 문자열 `"lmstudio"` 3곳을 `placeholderToken(for: .lmstudio)` 로 바꿨다(값은 같다) |
| `Core.swift` | `Paths.strataInstances` 에 `CLAUDE_SWITCH_STRATA_INSTANCES` 재정의를 더했다(`CLAUDE_SWITCH_OMLX_HOME` 과 같은 형식). 사용법 두 줄(영어 · 한국어)을 `backend-key omlx\|strata\|custom` 으로 바꿨다 |
| `CLI.swift` | `backend-key` 의 사용법 stderr 줄을 세 kind 로 바꿨다 |
| `LocalCLI.swift` | `secretJSON` 은 써 둔 프로필을 읽어, 관리 helper 면 run time · apiKeyHelper, 키인 토큰이면 write time, 아니면 null 로 낸다. codex 는 그대로 provider auth. `holdsSecret` 은 kind 를 가리지 않고 「`AUTH_TOKEN` 이 비지 않았고 그 kind 의 자리표시 값이 아님」으로 판정한다 |

## 5. 설계 문서와 달라진 점
| 항목 | 설계 문서 | 이 카드 |
|---|---|---|
| 4.8 C8 「실행으로 확인」 | 실제 Strata 가 서비스 중이어야 한다 | 메인 세션 지시(k22 리뷰)대로 127.0.0.1 모의 서버와 `CLAUDE_SWITCH_STRATA_INSTANCES` 의 임시 instance 파일로 확인했다. 실제 Strata 에서 세션이 응답하는지는 실행하지 않았다 |
| 4.8 C8 파일 목록 | `Engine.swift` · `CLI.swift` · `Discovery.swift` | `Core.swift`(재정의 변수 · 사용법)와 `LocalCLI.swift` 도 고쳤다. 둘 다 메인 세션이 범위에 더한 것이다 |
| 4.5.3 마지막 문단 | strata · custom 은 C8 까지 `holds_secret` true | 이제 false 다. 문서 문장은 고치지 않았다(문서는 C9 의 범위) |
| 함수 이름 | k26 이 둔 `sessionProfileApiKeyHelper(for:)` | 전역 전환도 같은 판정을 쓰게 되어 `sessionCredential` 로 이름을 바꾸고 env 토큰까지 함께 정한다 |

## 6. 남은 결정 · 확인하지 못한 것
- **Strata instance 가 여럿일 때.** `backend-key strata` 는 파일만 읽어 「포트 순서로 키가 있는 첫 instance」의 키를 낸다. discovery 는 「포트 순서로 응답하는 첫 instance」를 고르므로, 앞 포트의 instance 가 멈춰 있고 둘의 키가 다르면 다른 instance 의 키가 갈 수 있다. 이 Mac 에는 instance 파일이 1개다(`ls ~/.strata/data/native-instances` 로 셌다). helper 가 요청마다 GET 을 보내지 않게 하려고 파일만 읽는 쪽을 골랐다.
- **`local command` 출력이 바뀐 다른 kind.** `holdsSecret` 이 kind 를 가리지 않게 되어, 사용자가 `lmstudioToken` 을 저장한 lmstudio 프로필은 이제 `holds_secret` true · `secret.by` `env ANTHROPIC_AUTH_TOKEN` 으로 나온다(전에는 false · null 이었다). 그 프로필 파일에 실제로 그 토큰이 있으므로 출력을 실제에 맞춘 것이다. lmstudio 가 서빙 중이 아니라 실행 확인은 없다.
- **lmstudio 의 사용자 토큰은 여전히 프로필 · 전역 settings.json 에 적힌다.** 결정 Q3 의 「프로필에 키를 두지 않는다」에 어긋나는 자리가 lmstudio 하나 남았다. 이 카드의 범위(strata · custom) 밖이라 고치지 않았다. `backend-key lmstudio` 로 옮길지 정할 일이다.
- **OAuth 로그인이 있는 설정 폴더에서의 토큰 없는 custom.** 임시 설정 폴더에는 로그인이 없어, 「다른 출처」는 전역 helper · 전역 토큰으로 확인했다. 자리표시 `ANTHROPIC_AUTH_TOKEN` 이 있으면 OAuth 토큰이 쓰이지 않는다는 것은 실제 로그인을 쓰지 않으려고 실행하지 않았다.
- lmstudio 의 `placeholderToken` 치환은 값이 같은 문자열 바꿈이고 빌드로만 확인했다.
