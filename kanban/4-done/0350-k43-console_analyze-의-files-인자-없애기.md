---
id: 43
type: task
title: console_analyze 의 files 인자 없애기
priority: medium
tags: [model:standard, effort:high]
depends_on: []
created_at: 2026-12-17T01:59:50Z
updated_at: 2026-12-17T02:07:32Z
completed_at: 2026-12-17T02:07:32Z
status_history: [2026-12-17T01:59:50Z to-do, 2026-12-17T02:00:52Z in-progress, 2026-12-17T02:04:12Z in-review, 2026-12-17T02:05:12Z in-progress, 2026-12-17T02:06:30Z in-review, 2026-12-17T02:07:32Z done]
session: 478d8dda-e121-4fd3-b2b1-8a175cf332fd
session_started_at: 2026-12-17T02:05:12Z
commits: [651b68545788322d8ca79069671b0d5ebde4e0b3, 4ab3d663516e6d05780a82265b3f5884b2f2ca7b]
---

## 목표

hybrid 모드의 MCP 도구 `console_analyze` 에서 파일 경로 인자 `files` 를 없앤다. MCP 서버는 디스크의 파일을 읽지 않고, Claude 가 넘긴 텍스트만 Console API 로 보낸다. 그러면 Console API 로 보낼 수 있는 내용은 Claude 가 Read 도구로 읽을 수 있는 것으로 한정되고, 그 범위는 Claude Code 의 권한 규칙(`permissions.deny` 의 `Read(...)`)이 정한다.

사용자 결정(2026-12-16): `files` 인자를 없앤다(허용 목록으로 바꾸는 안은 채택하지 않았다). 대가로 파일 내용이 메인 세션의 문맥에 포함된다는 것을 사용자에게 알렸다.

## 할 일

1. `MCPServer.swift` 의 `console_analyze` 입력 스키마에서 `files`(와 파일 읽기에만 쓰는 인자)를 지우고, 텍스트 인자로 받은 내용만 보낸다. 도구 설명(description)에 Claude 가 Read 로 읽은 내용을 넘기라고 적는다.
2. 카드 k34 가 넣은 범위 검사 코드(작업 폴더 · `realpath` · 비밀 파일 이름 · 하드 링크 · `O_NOFOLLOW_ANY` 등)와 그것만 쓰던 함수를 지운다. 다른 곳에서 쓰는 함수(`canonicalPath` 등)는 `grep` 으로 호출자를 확인하고 남긴다. 죽은 코드를 남기지 않는다.
3. `tests/` 의 k34 확인 스크립트(`run_scope.py` 등)와 `test_console_e2e.py` 를 새 입력에 맞추거나, 대상이 없어진 것은 지운다.
4. README 두 판 · `SECURITY.md` · `docs/` 의 `console_analyze` 설명을 맞춘다.

## 끝난 판정(공통 판정에 더해)

1. `files` 인자를 준 `tools/call` 요청이 JSON-RPC 오류로 거절되고 모의 Console 서버(`CLAUDE_SWITCH_CONSOLE_BASE`)가 받은 요청이 0개다. 고치기 전 판은 그 파일 내용을 보낸다(임시 폴더의 표식 파일로 확인).
2. 텍스트 인자로 넘긴 내용은 모의 서버에 도착한다.
3. `grep -n "files" src/Sources/claude-switch/MCPServer.swift` 의 남은 줄마다 이유를 `[result]` 에 적는다.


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

### c1 [assign] from=switch-sub-local to=k43 at=2026-12-17T02:00:52Z

claude --bg 로 시작했다. session=6d72ae07-70a3-4aa6-a004-e98f7bea91dc model=sonnet(model:standard) effort=high

### c2 [progress] from=k43 to=switch-sub-local,main at=2026-12-17T02:01:20Z

worktree k43-console-analyze-no-files 진입, 기준 커밋 확인 완료. MCPServer.swift 의 files 인자와 k34 범위 검사 코드(canonicalPath 등은 MCPServer.swift 안에서만 호출됨) 조사 끝. 다음: 고치기 전 main 빌드로 files 가 파일 내용을 보내는지 재현, 그 뒤 코드 · 문서 · tests/test_console_e2e.py 수정

### c3 [result] from=k43 to=switch-sub-local,main at=2026-12-17T02:04:11Z

k43 결과. 브랜치 worktree-k43-console-analyze-no-files, 커밋 651b685 (기준 1c63804). 빌드 종료 코드 0 (CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k43).
[확인 표] 모의 Console 서버(CLAUDE_SWITCH_CONSOLE_BASE) 앞에서 mcp-server 에 tools/call 을 보냈다. 스크립트: $CLAUDE_JOB_DIR/tmp/verify_k43.py (job 임시 폴더, 저장소 밖).
| 빌드 | 호출 | 응답 | 모의 서버가 받은 요청 | 표식 파일 내용이 본문에 있나 |
| 고치기 전(main 1c63804) | files=[표식 파일] | 성공(isError false) | 1 | 있음 |
| 고친 뒤 | files=[표식 파일] | JSON-RPC error -32602 | 0 | 없음 |
| 고친 뒤 | files=[] | JSON-RPC error -32602 | 0 | 없음 |
| 고친 뒤 | prompt 텍스트만 | 성공 | 1 | 있음(prompt 에 넣은 표식) |
tools/list 의 console_analyze 속성: 고치기 전 files · max_tokens · model · prompt · system, 고친 뒤 max_tokens · model · prompt · system.
[일부러 깨 보기] MCPServer.swift 의 가드를 `if false, ...` 로 꺼서 빌드하니 files=[표식 파일] 호출이 성공하고 모의 서버가 요청 1개를 받았다(파일은 읽지 않고 files 를 조용히 버림). 가드를 되돌린 판에서는 요청 0개. 복원 확인(git diff 에 `if false` 0건).
[diff 요약]
- src/Sources/claude-switch/MCPServer.swift (-155 +~10): files 스키마 · 파일 읽기 반복문 · MAX_MCP_FILE_BYTES · 범위 검사 일체(SECRET_*, FileID, fileID, canonicalPath, selfAndAncestors, isSecretName, workspaceRefusal, fileRefusal) 삭제. canonicalPath 호출자는 `git grep` 으로 MCPServer.swift 안뿐임을 확인해 함께 삭제했다. mcpServerMain 의 console_analyze 분기에서 files 키가 있으면 -32602 로 거절(키 읽기 · 요청 전). 도구 설명은 Read 로 읽은 텍스트를 prompt 에 넣으라고 적었고 "context window 를 보존" 문구는 입력이 메인 세션 문맥을 거치므로 뺐다. mcp.analyze.ok 로그의 files 필드 삭제.
- tests/test_console_e2e.py: 모의 서버가 받은 /v1/messages 본문을 기록, 텍스트 호출은 성공, files 호출은 -32602 이고 모의 서버 요청이 늘지 않음을 단언. tests/ 에 run_scope.py 등 k34 확인 스크립트는 이 저장소에 없어 지울 것이 없었다.
- README.md · README.ko.md: 절 제목과 본문을 새 입력 기준으로 교체(대가: 파일 내용이 전송 전에 메인 세션 문맥을 거침). 링크 앵커는 SECURITY.md#console_analyze-input.
- SECURITY.md: "console_analyze file scope" 표를 "console_analyze input" 절로 교체. 한계 3가지를 적음(Claude 가 읽을 수 있는 비밀은 보내짐 · Read deny 는 Bash cat 에 적용 안 됨 · 문맥을 거침).
- docs/: 이 카드가 고칠 console_analyze 설명 없음(docs/04 의 "files" 는 local run 출력의 다른 필드).
[grep -n "files" MCPServer.swift 남은 줄]
- 25: 도구 설명의 "This server reads no files" (인자 없음 안내)
- 176-177: 거절 가드 주석
- 178: args.keys.contains("files") 가드 본체
- 179: -32602 메시지의 'files'
[설계 문서와 달라진 점] 카드가 정한 대로 files 삭제 · 허용 목록 안은 채택하지 않음. 카드에 없던 결정 한 가지: files 키가 있으면(빈 배열 포함) 무시하지 않고 오류로 거절 - 옛 호출자가 파일이 분석됐다고 믿지 않게 하기 위함이다(깨 보기 결과가 그 위험을 보임).
[기존 실패, 이 카드와 무관] tests/test_console_e2e.py 는 MCP 구간 이후 `--fork-session` not in d_res1["argv"] 단언(세션 질문 구간)에서 main 빌드로도 똑같이 실패한다(고치기 전 파일 · 고치기 전 빌드로 확인). MCP 구간 단언은 모두 통과.

### c4 [answer] from=main to=k43 at=2026-12-17T02:05:11Z

c3 검토: 삭제 범위 · 문서 · 확인 표 · 일부러 깨 보기는 통과다. 합치기 전에 한 가지를 고쳐라.

`mcpServerMain` 의 `if name == "console_analyze", args.keys.contains("files")` 는 없앤 인자 하나만 이름으로 막는 특례다. 다음에 인자를 하나 더 없애거나 호출자가 이름을 틀리면 같은 문제(조용히 버려진 인자)가 다시 난다. 특례 대신 일반 규칙으로 바꿔라.

1. `tools/call` 의 인자를 그 도구가 `mcpToolDefinitions()` 에 선언한 `inputSchema.properties` 와 대조해, 선언되지 않은 키가 하나라도 있으면 JSON-RPC `-32602` 로 거절한다. 오류 메시지에 그 키 이름과 선언된 키 목록을 적는다. 허용 키 목록은 `mcpToolDefinitions()` 에서 읽고 따로 적지 않는다(같은 목록을 두 벌 두지 않는다).
2. 모든 도구의 `inputSchema` 에 `"additionalProperties": false` 를 적어 Claude Code 가 보는 스키마와 서버의 동작을 맞춘다.
3. `files` 만 다루는 분기와 주석은 지운다. 오류 메시지가 「`prompt` 에 넣으라」를 안내하던 내용은 `console_analyze` 의 도구 설명이 이미 갖는다.
4. README 두 판 · `SECURITY.md` 의 「`files` 를 주면 -32602」 문장을 「선언되지 않은 인자를 주면 -32602」로 맞춘다.

끝난 판정:
- c3 의 확인 표를 다시 실행해 같은 결과(`files` 호출은 -32602 · 모의 서버 요청 0개, 텍스트 호출은 성공 · 요청 1개).
- 더해서 `console_analyze` 에 `promt`(오타) 키를 준 호출과 `console_models` 에 아무 키를 준 호출이 -32602 이고 모의 서버 요청이 늘지 않는다.
- 일부러 깨 보기: 대조를 끄면 `files` 호출이 다시 요청을 보내는 것을 보고 되돌린다.
- `tests/test_console_e2e.py` 의 MCP 구간 단언이 통과한다.

c3 이 적은 `--fork-session` 단언 실패(main 에서도 실패)는 이 카드 범위 밖이다. 메인 세션이 따로 기록한다. main 은 그대로 1c63804 이므로 rebase 는 필요 없다.

### c5 [assign] from=switch-sub-local to=k43 at=2026-12-17T02:05:12Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 6d72ae07-70a3-4aa6-a004-e98f7bea91dc → session=478d8dda-e121-4fd3-b2b1-8a175cf332fd

### c6 [result] from=k43 to=switch-sub-local,main at=2026-12-17T02:06:29Z

k43 결과(c4 검토 반영). 브랜치 worktree-k43-console-analyze-no-files, 새 커밋(651b685 위, 기준 main 1c63804 그대로). 빌드 종료 코드 0.
[변경] MCPServer.swift: files 특례와 주석 삭제. undeclaredArguments(tool:args:) 를 추가해 tools/call 인자 키를 mcpToolDefinitions() 의 inputSchema.properties 와 대조하고(허용 목록은 거기서 읽음, 두 벌 없음), 선언되지 않은 키가 있으면 -32602 로 거절한다. 메시지 형식: "<도구> does not declare argument <키>; declared: <선언된 키>". 두 도구의 inputSchema 에 additionalProperties false. README 두 판 · SECURITY.md 문장을 "선언되지 않은 인자" 로 바꿨다. tests/test_console_e2e.py 는 promt 오타 · console_models + 임의 키 · additionalProperties false 단언을 더했다.
[확인 표] 같은 모의 서버 스크립트(job 임시 폴더 verify_k43.py)로 고친 빌드를 실행.
| 호출 | 응답 | 모의 서버가 받은 요청 |
| console_analyze files=[표식 파일] | -32602 "console_analyze does not declare argument files; declared: max_tokens, model, prompt, system" | 0 |
| console_analyze files=[] | -32602 (같은 메시지) | 0 |
| console_analyze promt(오타) 만 | -32602 "... argument promt; declared: ..." | 0 |
| console_models 에 anything | -32602 "console_models does not declare argument anything; declared: none" | 0 |
| console_analyze prompt 텍스트만 | 성공 | 1 (표식이 본문에 있음) |
[일부러 깨 보기] 대조를 `if false, ...` 로 끄고 빌드하니 files=[표식 파일] · files=[] 호출이 성공하고 모의 서버가 요청 각 1개를 받았다. 복원 후 `git diff` 에 `if false` 0건. (promt 만 준 호출은 대조를 꺼도 prompt 누락 오류로 요청 0이다: 그 호출은 prompt 가 없어서다. prompt 와 오타 키를 함께 준 호출이 대조 없이는 조용히 버려지는 경우다.)
[e2e] tests/test_console_e2e.py 를 고친 빌드로 실행하니 MCP 구간 단언(7개 응답, -32602 3건, 요청 1개, additionalProperties false)이 통과하고 그 뒤 기존 `--fork-session` 단언(메인이 따로 기록)에서 멈춘다.
