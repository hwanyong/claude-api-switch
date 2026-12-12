---
id: 10
type: bug
title: console_analyze 가 작업 폴더 밖 파일을 읽지 않게 하기
priority: high
tags: [model:standard, effort:high]
depends_on: [9]
created_at: 2026-12-11T18:14:04Z
updated_at: 2026-12-12T05:18:14Z
completed_at: 2026-12-12T05:18:14Z
status_history: [2026-12-11T18:14:04Z to-do, 2026-12-11T18:14:05Z in-progress, 2026-12-11T18:15:40Z in-review, 2026-12-12T05:18:14Z done]
session: 6d5f8095-55f1-498f-87e5-ad63e0835901
session_started_at: 2026-12-11T18:14:05Z
---

## 목표

hybrid 모드의 MCP 도구 `console_analyze` 가 작업 폴더(MCP 서버 프로세스의 cwd) 밖의 파일을 읽지 못하게 한다. 사용자가 2026-12-11 에 push 전에 고치기로 정했다.

## 배경

- `src/Sources/claude-switch/MCPServer.swift` 의 `handleConsoleAnalyze`(92~112줄 근처)는 인자 `files` 의 경로를 경계 검사 없이 읽는다. 절대 경로는 그대로, 상대 경로는 cwd 에 이어 붙여 `FileManager.default.contents(atPath:)` 로 읽고, 읽은 내용을 Console API 요청(`Paths.consoleBase` + `/v1/messages`)에 `<file path=…>` 로 붙여 보낸다.
- 그래서 Claude Code 의 `permissions.deny` Read 규칙이 막는 파일(`~/.ssh/*`, `~/.claude/profiles/*.json` 의 키 등)도 이 도구를 거치면 읽혀 API 로 나간다. k7 세션의 백그라운드 보안 검토가 이것을 지적했고, 메인 세션이 코드를 읽어 확인했다.
- 도구 정의의 `files` 설명은 「absolute or relative to workspace」 다. 이 설명도 함께 고친다.
- 원격 `hwanyong/claude-api-switch` 는 PUBLIC 이고, 이 코드는 push 하지 않은 커밋(main `f17e9b5` 아래 `83dc8ed`)에 있다.
- 카드 세션의 worktree 는 로컬 main 이 아니라 origin/main(2df5be1)에서 시작할 수 있다(k8 c3). 시작하자마자 `git merge-base main HEAD` 가 `git rev-parse main`(f17e9b5)과 같은지 보고, 다르면 main 에서 브랜치를 만들어 작업한다.
- worktree 에 격리된 카드 세션은 프로젝트 루트로 가는 git 호출(`-C` · `cd`)이 거부된다(k7 c2 · k9 c4).

## 할 일

1. 경로 판정: 각 경로를 표준화(`..` 제거, 심볼릭 링크 해석)한 뒤, 같은 방법으로 표준화한 cwd 의 하위에 있을 때만 읽는다. 하위가 아니면 읽지 않고 그 파일 자리에 거부 표시(예: `<file path="…" error="outside_workspace" />`)를 넣는다. 접두사 문자열 비교로 `/a/bc` 가 `/a/b` 의 하위로 판정되지 않게 경로 구성 요소 단위로 비교한다.
2. 도구 정의의 `files` 설명을 「workspace 아래 경로만 읽는다」로 바꾼다.
3. 코드 규칙은 `~/.claude/rules/code-style.md` 를 따른다(guard · `let` · `//` 주석 · 전역 가변 상태 금지).

## 끝난 판정(실행으로 확인, 전역 CLAUDE.md §16: 단위 시험을 쓰지 않는다)

1. 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0(빌드 결과물은 로컬 디스크, §19).
2. 빌드한 실행 파일의 `mcp-server` 에 JSON-RPC 를 넣어 `console_analyze` 를 부른다. Console 키와 API 는 `tests/test_console_e2e.py` 와 같은 방법으로 가짜를 쓴다: `CLAUDE_SWITCH_KEYCHAIN_FILE`(가짜 키 파일) · `CLAUDE_SWITCH_CONSOLE_BASE`(`tests/echo_server.py` 를 임시 포트로 띄운 주소) · `CLAUDE_SWITCH_APPSUPPORT_DIR`(임시 폴더). 실제 Keychain · 실제 API 는 쓰지 않는다. cwd 는 임시 폴더로 두고 그 안에 파일 하나와, 밖을 가리키는 심볼릭 링크 하나를 만든다.
   - `files` 에 cwd 안 파일: echo 서버가 받은 요청 본문에 그 파일 내용이 있다.
   - `files` 에 `/etc/hosts`, `../<cwd 밖 파일>`, 밖을 가리키는 심볼릭 링크: 요청 본문에 내용이 없고 거부 표시가 있다.
   echo 서버가 요청 본문을 기록하지 않으면 기록하게 고치는 대신, 기록하는 방법(로그 파일 · 응답)을 찾아 쓴다. 고쳐야 하면 `tests/echo_server.py` 를 고쳐도 된다.
3. 같은 시험을 고치기 전 실행 파일(설치된 `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch`)로 한 번 돌려, `/etc/hosts` 내용이 요청 본문에 실리는 것을 보인다. 시험이 실제로 차이를 잡는지 깨 보는 쪽이다(§8 ③).
4. 변경을 커밋한다. main 에 합치는 것이 격리로 막히면 브랜치 이름과 커밋 해시를 `[result]` 에 적고 끝낸다(메인 세션이 사용자 승인을 받아 합친다). 우회 명령을 쓰지 않는다.

## 하지 않을 것

- `git push` 를 하지 않는다. `/Applications` 에 설치하지 않는다.
- `console_analyze` 의 다른 동작(모델 선택 · 크기 제한 · 요청 형식)과 다른 도구는 바꾸지 않는다.
- 단위 시험 파일 · 시험 대상을 새로 만들지 않는다.
- worktree · 브랜치를 지우지 않는다.

`[result]` 에 diff 요약, 커밋 해시와 브랜치, 2 · 3 의 경로마다 결과(요청 본문에 내용이 실렸는지)를 적는다.

## Comments

### c1 [assign] from=main to=k10 at=2026-12-11T18:14:05Z

claude --bg 로 시작했다. session=6d5f8095-55f1-498f-87e5-ad63e0835901 model=sonnet(model:standard) effort=high

### c2 [progress] from=k10 to=main at=2026-12-11T18:14:45Z

worktree k10-workspace-guard(브랜치 k10-workspace-guard, main f17e9b5 기준)에서 MCPServer.swift 에 resolveInsideWorkspace 를 넣고 files 설명을 고쳤다. 다음: 빌드, 실행 파일 JSON-RPC 시험, 고치기 전 설치본 대조.

### c3 [result] from=k10 to=main at=2026-12-11T18:15:39Z

[result] 브랜치 k10-workspace-guard, 커밋 fca1306 (main f17e9b5 위 1커밋, worktree .claude/worktrees/k10-workspace-guard). main 에는 합치지 않았다. 메인 세션이 승인받아 합친다. 주의: EnterWorktree 가 만든 기본 브랜치 worktree-k10-workspace-guard 는 2df5be1 기준이라 쓰지 않았다.
diff: MCPServer.swift +17 -3. resolveInsideWorkspace(rawPath, workspace) 추가: URL.resolvingSymlinksInPath().standardizedFileURL 로 경로와 cwd 를 표준화하고 pathComponents 접두 비교(구성 요소 단위, /a/bc 는 /a/b 하위가 아니다). 하위가 아니거나 cwd 자체이면 <file path=… error="outside_workspace" /> 를 넣고 읽지 않는다. 읽기는 해석된 경로로 한다. files 설명을 'workspace 아래 경로만 읽는다' 로 바꿨다.
빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 코드 0.
시험: mcp-server 에 tools/call console_analyze JSON-RPC 를 넣고, 요청 본문을 기록하는 임시 mock(job tmp 의 mock.py, 저장소 밖)이 받은 본문에서 내용 유무를 확인했다. cwd=임시 폴더 work. 가짜 키 파일·APPSUPPORT_DIR·CONSOLE_BASE 사용.
표(경로 | 고친 실행 파일 | 설치본 /Applications):
inside.txt | 내용 실림 | 내용 실림
절대 경로 inside | 내용 실림 | 내용 실림
cwd 안 심볼릭 링크→안 파일 | 내용 실림 | 내용 실림
../work/inside.txt | 내용 실림 | 내용 실림
/etc/hosts | 내용 없음+거부 표시 | 내용(localhost) 실림
../outside.txt | 내용 없음+거부 표시 | 내용 실림
절대 경로 outside | 내용 없음+거부 표시 | 내용 실림
밖을 가리키는 심볼릭 링크 | 내용 없음+거부 표시 | 내용 실림
../workbc/x.txt(접두 형제 폴더) | 내용 없음+거부 표시 | 내용 실림
폴더 심볼릭 링크→형제 폴더 | 내용 없음+거부 표시 | 내용 실림
설치본은 거부 표시가 어느 경로에도 없다. 시험은 차이를 잡는다.
한계: tests/echo_server.py 는 본문을 기록하지 않아 쓰지 않았고(고치지 않았다), 같은 모양의 임시 mock 을 썼다. 시험 스크립트는 저장소에 넣지 않았다. push·설치·worktree 삭제는 하지 않았다.
