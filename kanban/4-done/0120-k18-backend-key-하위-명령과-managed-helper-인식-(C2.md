---
id: 18
type: task
title: backend-key 하위 명령과 managed helper 인식 (C2)
priority: high
tags: [model:deep, effort:high]
depends_on: [17]
created_at: 2026-12-14T10:09:05Z
updated_at: 2026-12-14T10:24:46Z
completed_at: 2026-12-14T10:24:46Z
status_history: [2026-12-14T10:09:05Z to-do, 2026-12-14T10:17:48Z in-progress, 2026-12-14T10:22:48Z in-review, 2026-12-14T10:24:46Z done]
session: 8848d272-07bc-4df9-bee7-29f0d86affba
session_started_at: 2026-12-14T10:17:48Z
commits: [648abd77892353aef89549f95f933bd7dc2e056e]
---

## 목표

설계 문서 `docs/04_omlx_codex_local_cli.md`(카드 k15 가 정하고 main 에 합쳤다) 4.8절의 카드 **C2** 를 구현한다: `backend-key <kind>` 하위 명령, managed apiKeyHelper 판정이 `keychain-key` 와 `backend-key` 둘 다를 인식.

## 범위

- 4.8절 표의 C2 줄(바꿀 것 · 고칠 파일 · 실행으로 확인 · 일부러 깨 보기)이 이 카드의 범위다. 그 줄에 없는 파일을 고쳐야 하면 `[question]` 으로 올린다.
- 함께 읽을 절: 4.3.3(키), 4.9 Q3.
- 4.9절의 결정 다섯 가지(사용자 결정 2026-12-14)를 따른다.
- 카드 k13 이 고친 `SettingsEditor.swift` 의 사용자 apiKeyHelper 저장 · 복원을 깨지 않는다. k13 의 시나리오 스크립트(카드 `kanban/4-done/` 의 k13 파일 c3 · c6 에 경로와 표가 있다)를 다시 돌려 같은 결과를 적는다.
- 보안 경계라 effort high 로 띄웠다. `backend-key` 가 키를 내는 조건과 내지 않는 조건(종료 코드)을 표로 적는다.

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

### c1 [assign] from=switch-sub-local to=k18 at=2026-12-14T10:17:48Z

claude --bg 로 시작했다. session=8848d272-07bc-4df9-bee7-29f0d86affba model=opus(model:deep) effort=high

### c2 [progress] from=k18 to=switch-sub-local,main at=2026-12-14T10:19:19Z

worktree-k18-backend-key-managed-helper 에 들어감(238c87f 포함 확인). 설계 4.3.3 · 4.8 C2 · 4.9 와 CLI.swift · SettingsEditor.swift · Engine.swift · Core.swift 를 읽었다. k13 의 시나리오 스크립트(~/.claude/jobs/ed7a234a/tmp/scen.py)는 그 job 폴더가 지워져 없다. 카드 c3 · c6 의 표대로 다시 쓴다. 다음: backend-key 구현.

### c3 [result] from=k18 to=switch-sub-local,main at=2026-12-14T10:22:43Z

완료. 커밋 648abd7, 브랜치 worktree-k18-backend-key-managed-helper(push · main 합치기 · /Applications 설치 안 함). 시작 HEAD 238c87f 포함 확인.

1. 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build-k18 zsh dist/build_app.sh` 종료 코드 0, warning 0줄. 폴더 이름에 -k18 을 붙였다. 같은 시각에 도는 다른 카드 세션의 `claude-switch-build/ClaudeAPISwitch.app` 을 덮어쓰지 않으려고 그렇게 했고, 스크립트는 같다. 비교용으로 238c87f 를 `git archive` 로 꺼내 `~/Library/Developer/claude-switch-build-k18/base238` 에 빌드했다(종료 코드 0).

2. diff 요약(4 files, +44 −6)
| 파일 | 바뀐 것 |
|---|---|
| CLI.swift | `backend-key <kind>` 분기. stdout 에는 키만 쓰고, 인자 오류는 stderr 에 usage 를 쓰고 종료 코드 2 |
| Engine.swift | `managedApiKeyHelperCommand(for: BackendKind = .console)`: console 이면 `keychain-key`, 다른 kind 면 `backend-key <kind>`. `backendKey(_:)`: omlx 는 `readOMLXSettings()?.key` 를 쓰고, 공백만 있는 값은 nil, 다른 kind 는 nil(C8 이 strata · custom 을 더한다). 기존 호출 두 곳은 `for: .console` |
| SettingsEditor.swift | `BACKEND_KEY_HELPER_ARG`. `isManagedApiKeyHelper` 를 부분 문자열 검사에서 `"<실행 파일>" keychain-key` 또는 `"<실행 파일>" backend-key <BackendKind>` 꼴의 파싱으로 바꿨다 |
| Core.swift | usage 두 언어에 `backend-key omlx` 줄 |

3. backend-key 가 키를 내는 조건과 내지 않는 조건. 빌드한 실행 파일로 돌렸고 키 값은 출력하지 않았다. 키 출현은 `grep -c -F -f <키 파일>` 로 셌다(스크립트 keytest.zsh).
| 경우 | 종료 코드 | stdout 바이트 | stderr 바이트 | 키 출현 stdout/stderr |
|---|---|---|---|---|
| 실제 ~/.omlx (읽기만) | 0 | 33 | 0 | 1/0 |
| 임시 OMLX_HOME, auth.api_key 있음 | 0 | 29 | 0 | 1/0 |
| auth 없음 · auth 에 api_key 없음 · 빈 문자열 · 공백만 · 숫자 · JSON 아님 · settings.json 없음 (7가지) | 1 | 0 | 0 | 0/0 |
| kind 가 official · console · hybrid · lmstudio · strata · custom · unknown (7가지) | 1 | 0 | 0 | 0/0 |
| kind 없음 · 모르는 kind `foo` · 인자 두 개 | 2 | 0 | 24 (`usage: backend-key omlx`) | 0/0 |
실제 키를 넣은 실행의 stdout 은 `~/.omlx/settings.json` 의 `auth.api_key` 와 같다(`cmp -s` 종료 코드 0). `backend-key console` 이 Keychain 키를 내지 않는 것은 일부러 정했다. console 의 helper 는 `keychain-key` 그대로이고, 설계 4.3.3 이 backend-key 에 맡긴 kind 는 omlx 다.

4. 설계 4.8 C2 「실행으로 확인」
| 명령 | 결과 |
|---|---|
| `claude-switch backend-key omlx \| wc -c` (실제 ~/.omlx) | 33, 종료 코드 0 (pipestatus[1]=0) |
| k13 시나리오 다시 돌림: 임시 CLAUDE_CONFIG_DIR · CLAUDE_SWITCH_APPSUPPORT_DIR · CLAUDE_SWITCH_KEYCHAIN_FILE · CLAUDE_SWITCH_OMLX_HOME · CODEX_HOME, Console · custom 은 127.0.0.1 모의 서버 (스크립트 scen.py) | 아래 표 |
k13 의 scen.py 는 그 job 폴더(~/.claude/jobs/ed7a234a)가 지워져 없었다. 그래서 k13 카드 c3 · c6 의 표대로 다시 썼다. k13 처럼 strata 대신 custom 을 썼다. A=/usr/local/bin/my-helper 이고, 모든 행에서 permissions · env.MYPRESERVED 가 유지됐고 끝난 뒤 Store savedApiKeyHelper 는 「없음」이다.
| 시나리오 | k18 새 | 238c87f(main) |
|---|---|---|
| A→console→official | A | A |
| A→console→custom | A | A |
| A→console→hybrid | A | A |
| A→console→console→official | A | A |
| 값 없음→console→official | 키 없음 | 키 없음 |
| A→console→직접 /opt/other→official | /opt/other | /opt/other |
| A→console→직접 /opt/other→console→official | /opt/other | /opt/other |
| A→console→키 직접 삭제→console→official | 키 없음 | 키 없음 |
| A→console→settings 에 `"<bin>" backend-key omlx` 기록→official | A | `"<bin>" backend-key omlx` |
| A→console→`backend-key omlx` 기록→console→official | A | `"<bin>" backend-key omlx` |
| `backend-key omlx` 로 시작→official | 키 없음 | `"<bin>" backend-key omlx` |
| /usr/local/bin/keychain-key-wrapper→console→official | /usr/local/bin/keychain-key-wrapper | 키 없음 |
| /opt/backend-key-tool→console→official | /opt/backend-key-tool | /opt/backend-key-tool |
k13 의 여덟 행은 새 빌드와 main 이 같은 값을 냈다. 아홉째 행부터는 C2 가 바꾼 것이다. backend-key helper 를 관리 값으로 판정해 사용자 값 A 를 되돌린다. 이름에 `keychain-key` 가 든 사용자 helper 는 main 의 부분 문자열 검사로는 관리 값으로 판정되어 지워졌고, 새 판정에서는 남는다.

5. 일부러 깨 보기(§8 ③)
| 깬 것 | 결과 |
|---|---|
| 설계의 줄: auth.api_key 없는 OMLX_HOME | stdout 0 바이트, 종료 코드 1 (3번 표 「auth 없음」 행). `wc -c` 는 0 으로 「1보다 크다」 판정이 실패한다 |
| backend-key 가 없는 실행 파일(238c87f)로 같은 명령 | 종료 코드 2, stdout 1771 바이트(usage 전문). `wc -c > 1` 만으로는 통과하므로 확인에는 종료 코드 0 이 함께 필요하다 |
| 관리 helper 판정: 238c87f 실행 파일로 같은 시나리오 | 4번 표 오른쪽 열. backend-key helper 가 settings.json 에 남는 것이 보인다 |
코드를 깨서 되돌린 자리는 없다. 깨 보기는 입력(OMLX_HOME)과 옛 실행 파일로 했다.

6. 설계 문서와 달라진 점: 없음. 설계가 적지 않은 자리 세 가지를 정했다.
- 인자 오류는 종료 코드 2이고 usage 는 stderr 로 간다. 기존 CLI 의 usage 는 stdout 이지만, helper 의 stdout 은 Claude Code 가 키로 보내므로 stderr 로 보냈다.
- `isManagedApiKeyHelper` 는 설계 문구(「matches both helper subcommands」)를 부분 문자열이 아니라 쓰는 꼴 그대로의 파싱으로 구현했다. git 기록상 claude-switch 가 쓴 helper 값은 d1a0ddd 부터 `"<exe>" keychain-key` 한 가지뿐이라 옛 값의 판정은 바뀌지 않는다(`git log -S MANAGED_KEY_HELPER_ARG`).
- `managedApiKeyHelperCommand` 의 기본 인자를 `.console` 로 두었다. `SessionAsk.swift` 의 호출이 C2 줄의 파일 목록 밖이라 고치지 않으려고 그렇게 했다.

7. 남은 것 · 알릴 것
- `gatherStatus` 는 아직 「관리 helper 이면 console」 분기가 먼저다. 지금은 backend-key helper 를 settings.json 에 쓰는 코드가 없어 드러나지 않는다. 설계 4.3.7 대로 C4 가 omlx 비교를 앞에 둔다.
- 시나리오 스크립트 두 개는 job 폴더(k13 의 것이 그렇게 사라졌다)가 아니라 `~/Library/Developer/claude-switch-build-k18/scripts/scen.py` · `keytest.zsh` 에 복사해 두었다. 사용법: `python3 -I scen.py <실행 파일> <라벨>`, `zsh keytest.zsh <실행 파일>`. 저장소에 남기려면 `tests/` 에 넣는 카드가 따로 필요하다. C2 줄의 파일 목록 밖이라 넣지 않았다.
- SECURITY.md 의 helper 설명(`keychain-key` 만 적힘)은 C9 범위라 고치지 않았다.
