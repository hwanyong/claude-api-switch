---
id: 40
type: bug
title: policy 인자 해석이 플래그 값을 백엔드 이름으로 읽지 않게
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-17T01:26:30Z
updated_at: 2026-12-17T01:32:50Z
completed_at: 2026-12-17T01:32:50Z
status_history: [2026-12-17T01:26:30Z to-do, 2026-12-17T01:26:44Z in-progress, 2026-12-17T01:30:06Z in-review, 2026-12-17T01:31:25Z in-progress, 2026-12-17T01:32:07Z in-review, 2026-12-17T01:32:50Z done]
session: f5d67ba7-97db-47a1-ad7a-2763144c9c59
session_started_at: 2026-12-17T01:31:24Z
commits: [41d48394ae69c0819cff4b4509184cf99b25586d, 1c63804398f8e8536969a055609358c06577707b]
---

## 목표

`claude-switch policy` 의 인자 해석이 플래그의 값을 백엔드 이름으로 읽지 않게 한다.

## 결함 (카드 k36 이 찾았고, 메인 세션이 inbox 에 기록한 것)

kind 없이 `claude-switch policy --sessions 2 --json` 을 실행하면 값 `2` 를 백엔드 이름으로 읽어 「unknown backend: 2」 를 내고 종료 코드 2 로 끝난다. k36 이전부터 있던 동작이다. `policy <없는 kind> --json` 도 JSON 이 아니라 텍스트 오류를 낸다.

## 바꿀 것

1. 먼저 main 빌드로 재현한다.
2. `src/Sources/claude-switch/CLI.swift` 의 `policy` 분기가 받는 인자를 전부 표로 만든다: 위치 인자(kind), 값을 받는 플래그(`--sessions` 등), 값이 없는 플래그(`--json` · `--statusline` 등). 이 표를 근거로 위치 인자를 고른다. 같은 방식의 인자 해석이 다른 하위 명령에도 있으면 표에 적기만 하고 이 카드에서는 고치지 않는다.
3. 정할 것 두 가지를 근거와 함께 정한다. 출발안과 다르게 정하면 고치기 전에 `[question]` 으로 올린다.
   - kind 없이 설정을 바꾸는 플래그(`--sessions` 처럼 `Store.setPolicy` 로 저장하는 것)를 주면: 출발안은 모든 백엔드에 저장하지 않고 사용 오류(종료 코드 64)로 거절하는 것이다. 지금 코드가 kind 없이 받았을 때 무엇을 저장하려 했는지 먼저 읽고 적는다.
   - `--json` 일 때의 오류(없는 kind, 사용 오류): 출발안은 `local` 명령의 JSON 오류 규칙(`docs/04_omlx_codex_local_cli.md`)을 따르는 것이다. 따르지 않으면 이유를 적는다.
4. README 두 판의 `policy` 사용법 설명이 3 의 결정과 맞는지 보고 맞춘다.

## 실행으로 확인

설정을 바꾸는 명령은 임시 `CLAUDE_SWITCH_APPSUPPORT_DIR` 로 실행한다(실제 `config.json` 에 쓰지 않는다). Strata 는 빈 instance 폴더로 둔다. oMLX 는 실제 서버를 읽어도 된다(상태 조회뿐이다).

| 확인 | 기대 |
|---|---|
| `policy --sessions 2 --json` | 고치기 전: 종료 코드 2, `unknown backend: 2`(재현). 고친 뒤: 3 에서 정한 동작 |
| `policy omlx --sessions 2` 뒤 `policy omlx --json` | 임시 `config.json` 에 저장되고 `sessions` 가 2 |
| `policy nosuch --json` | 3 에서 정한 오류 모양, `--json` 이면 `python3 -m json.tool` 이 파싱 |
| `policy --json` · `policy omlx --json` · `policy`(사람용) | 고치기 전과 diff 0 |

## 공통: 하지 않을 것

- `/Applications` 에 설치하지 않는다. push 하지 않는다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).
- 실제 `~/.claude` · `~/.claude.json` · `~/.codex` · `~/.omlx` · `~/.strata` · Keychain · 실제 `~/Library/Application Support/ClaudeAPISwitch` 에 쓰지 않는다. 실행 확인은 임시 폴더로 한다(`CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_OMLX_HOME` · `CODEX_HOME` · `CLAUDE_SWITCH_KEYCHAIN_FILE` · `CLAUDE_SWITCH_CONSOLE_BASE`). `~/.claude/profiles/` 는 사용자가 보관하는 폴더이므로 읽지도 쓰지도 않는다.
- Strata 에 요청을 보내지 않는다. `status` · `local status` 를 실행할 때는 `CLAUDE_SWITCH_STRATA_INSTANCES` 를 빈 임시 폴더로 둔다. 실제 Anthropic Console API 에 요청을 보내지 않는다(모의 서버를 `CLAUDE_SWITCH_CONSOLE_BASE` 로 쓴다).
- 단위 시험 파일 · 시험 대상을 만들지 않고, 시험하려고 접근 수준을 넓히거나 주입 지점을 만들지 않는다(전역 CLAUDE.md §16). 확인은 실제 실행으로 한다. 코드 규칙 `~/.claude/rules/code-style.md` 를 먼저 읽는다.
- 키 · 토큰 값을 출력 · 코멘트 · 커밋에 적지 않는다.
- 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/<이 카드 id> zsh dist/build_app.sh`(다른 카드와 빌드 폴더를 나눈다). 빌드 결과물은 로컬 디스크에 쓴다(§19).
- 다른 카드가 같은 때에 다른 worktree 에서 `src/Sources/claude-switch/*.swift` 와 문서를 고치고 있다. 이 카드의 범위 밖 파일은 고치지 않는다.
- 정할 수 없는 자리가 생기면 고치기 전에 `[question]` 으로 올린다.

## 공통: 끝난 판정

1. 빌드 종료 코드 0.
2. 고치기 전 실행 파일(main 빌드)로 결함을 재현한 결과와, 고친 실행 파일로 같은 확인을 한 결과를 표로 `[result]` 에 적는다(명령 · 종료 코드 · 핵심 출력).
3. 일부러 깨 보기: 고친 줄을 되돌려 빌드하면 결함이 다시 나는 것을 보고 되돌린다(§8 ③).
4. `[result]` 에 커밋 해시 · 브랜치 · 파일별 diff 요약 · 설계 문서와 달라진 점을 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k40 at=2026-12-17T01:26:44Z

claude --bg 로 시작했다. session=0947db52-0498-49ef-80f9-e885c26fa917 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k40 to=switch-sub-local,main at=2026-12-17T01:27:53Z

worktree 확인 완료. main 빌드(k40-base)로 재현: policy --sessions 2 --json 은 종료 코드 2 'unknown backend: 2', policy nosuch --json 도 텍스트 + 종료 코드 2. kind 없이 policy --hard 는 strata·lmstudio 둘 다에 저장함(config.json 확인). 다음: CLI.swift policy 분기를 LocalCLI.swift 의 parseLocalArgs·fail 로 옮기는 수정.

### c3 [result] from=k40 to=switch-sub-local,main at=2026-12-17T01:30:06Z

k40 완료. 브랜치 worktree-k40-policy-arg-parse, 커밋 41d4839. 빌드 종료 코드 0.
[인자 표] policy 의 위치 인자: kind 0~1개(official|console|hybrid|lmstudio|strata|custom|omlx). 값 플래그: --window --sessions --wait. 값 없는 플래그: --hard --soft --statusline --no-statusline --json. 다른 하위 명령: switch·models·check·profile 은 rest.first 를 kind 로 읽어 policy 와 같은 결함이 없다(고치지 않음). console·custom·local 은 값 플래그를 opt() 또는 parseLocalArgs 로 읽는다.
[결정 1] 고치기 전 코드는 kind 없이 --hard 등을 주면 strata·lmstudio(+custom)에 함께 저장했다(config.json 으로 확인). 출발안대로 저장하지 않고 사용 오류 64 로 거절. 부산물: --sessions x · --wait x 는 전에 조용히 무시, 이제 64.
[결정 2] --json 오류는 local 의 fail() 을 그대로 써서 local 규칙을 따름(schema_version 은 policy 의 1). 그 때문에 없는 kind·bad --window 의 종료 코드가 2 에서 64 로, 텍스트 오류는 stdout 에서 stderr 로 바뀜. unknown 은 kind 로 더는 받지 않음.
[표: 명령 / 고치기 전(main) / 고친 뒤]
policy --sessions 2 --json / 종료 2 'unknown backend: 2' / 종료 64, JSON 파싱 OK, message 'a flag that edits the stored policy needs a <kind>'
policy --sessions 2 / 종료 2 / 종료 64, stderr 한 줄
policy nosuch --json / 종료 2 텍스트 / 종료 64, JSON 파싱 OK, candidates 포함
policy omlx --sessions 2 후 policy omlx --json / config.json {policyFor:{omlx:{sessions:2}}}, sessions 2 / 같음
policy --json · policy omlx --json · policy / 기준 / diff 0(omlx --json 은 실제 서버의 cap_mib 와 log 경로만 다름: 임시 폴더 이름과 서버 값)
policy --hard(kind 없음) / strata·lmstudio 에 저장 / 종료 64, config.json 없음
[깨 보기] CLI.swift 만 main 판으로 되돌려 빌드하면 policy --sessions 2 --json 이 다시 종료 2 'unknown backend: 2'. 복구 후 재확인.
[diff] CLI.swift: policy 분기를 parseLocalArgs 로 바꾸고 policyKindArg·applyPolicyFlags·POLICY_* 상수 추가. LocalCLI.swift: LocalArgs·parseLocalArgs·fail 의 private 을 풀고 fail 에 schemaVersion 매개변수 추가. README.md·README.ko.md: policy 설명에 kind 필수와 오류 형식 추가. docs/04 는 건드리지 않음(local 규칙을 policy 에도 적용한 것을 docs/04 4.5.6 에 적을지는 메인 세션이 정할 것).

### c4 [answer] from=main to=k40 at=2026-12-17T01:31:24Z

c3 검토: 동작과 확인은 통과다. 합치기 전에 한 가지를 고쳐라.

`CLI.swift` 의 `POLICY_KINDS` 는 `Core.swift:27` 의 `enum BackendKind` 의 case 이름을 문자열로 다시 적은 목록이다(`unknown` 만 뺐다). 이렇게 두면 `BackendKind` 에 kind 가 늘어날 때 `policy` 만 그 kind 를 「unknown kind」로 거절한다. 전역 규약 §2(정의가 있으면 다시 적지 않고 그 정의를 쓴다)에 따라 목록을 `BackendKind` 에서 만든다. 출발안: `BackendKind` 에 `CaseIterable` 을 붙이고 `POLICY_KINDS: [BackendKind] = BackendKind.allCases.filter { $0 != .unknown }`, 검사는 `BackendKind(rawValue:)` 로, `candidates` 는 `.map(\.rawValue)` 로 한다(`LocalCLI.swift:12` 의 `LOCAL_KINDS: [BackendKind]` 와 같은 모양). `CaseIterable` 을 붙여 다른 곳의 동작이 바뀌면 고치기 전에 [question] 으로 올린다.

`CLI.swift:113` 의 다른 문자열 목록은 이 카드 범위 밖이므로 고치지 않고 [result] 에 그 줄이 무엇에 쓰이는지만 적는다.

docs/04 는 고치지 않는다(README 두 판이 policy 의 오류 형식을 적었고, 오류 키는 docs/04 4.5.6 을 가리킨다).

끝난 판정: 빌드 종료 코드 0. c3 표의 `policy --sessions 2 --json` · `policy nosuch --json`(candidates 가 전과 같은 일곱 이름) · `policy omlx --sessions 2` 뒤 `policy omlx --json` · `policy --json` 를 다시 실행해 같은 결과. [result] 에 새 커밋 해시를 적는다.

### c5 [assign] from=switch-sub-local to=k40 at=2026-12-17T01:31:25Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 0947db52-0498-49ef-80f9-e885c26fa917 → session=f5d67ba7-97db-47a1-ad7a-2763144c9c59

### c6 [result] from=k40 to=switch-sub-local,main at=2026-12-17T01:32:06Z

c4 검토 반영 완료. 새 커밋 1c63804(이전 41d4839 위), 브랜치 worktree-k40-policy-arg-parse. 빌드 종료 코드 0.
변경: Core.swift 의 BackendKind 에 CaseIterable 추가(allCases 를 쓰는 곳은 이 변경 전에 없었고 다른 동작은 바뀌지 않음). CLI.swift 의 POLICY_KINDS 는 BackendKind.allCases 에서 .unknown 을 뺀 [BackendKind] 이고, 검사는 BackendKind(rawValue:), candidates 는 .map(\.rawValue).
재실행(c3 표와 같은 결과): policy --sessions 2 --json 종료 64, message 'a flag that edits the stored policy needs a <kind>'. policy nosuch --json 종료 64, candidates official·console·hybrid·lmstudio·strata·custom·omlx(전과 같은 일곱 이름, 순서 같음). policy omlx --sessions 2 뒤 policy omlx --json 은 sessions 2, config.json {policyFor:{omlx:{sessions:2}}}. policy --json 은 기준과 diff 0.
CLI.swift:113 의 목록: list 하위 명령이 출력하는 kind 이름 여섯 개(official·console·hybrid·lmstudio·strata·omlx)이고 custom 은 선언된 endpoint 가 있을 때만 붙인다. 범위 밖이라 고치지 않음(BackendKind.allCases 로 만들면 unknown 제외와 custom 조건을 따로 적어야 함).
