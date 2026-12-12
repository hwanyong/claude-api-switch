---
id: 11
type: task
title: console_analyze 수정이 든 main 을 빌드해 앱 다시 설치
priority: medium
tags: [model:standard, effort:medium]
depends_on: [10]
created_at: 2026-12-12T05:19:02Z
updated_at: 2026-12-12T05:20:43Z
completed_at: 2026-12-12T05:20:43Z
status_history: [2026-12-12T05:19:02Z to-do, 2026-12-12T05:19:06Z in-progress, 2026-12-12T05:20:13Z in-review, 2026-12-12T05:20:43Z done]
session: 2a9590e7-b5f1-4184-b314-41e7746b2203
session_started_at: 2026-12-12T05:19:05Z
---

## 목표

main(fca1306)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 그러면 k10 의 `console_analyze` 작업 폴더 제한이 설치본에 들어간다. 사용자가 2026-12-11 에 승인했다(「카드로 다시 설치」).

## 배경

- 지금 설치본은 k8 이 2026-12-11 에 설치한 빌드다(main 0104588 의 내용, 실행 파일 833,632 바이트). k10 의 수정이 없어 `console_analyze` 가 `/etc/hosts` 같은 작업 폴더 밖 파일을 읽는다(k10 c3 의 표).
- 빌드 · 설치 방법은 k8 이 정했다: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19. 저장소는 SMB 위에 있다).
- `install.sh` 의 `open` 은 이미 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다.
- 카드 세션의 worktree 는 로컬 main 이 아니라 origin/main(2df5be1)에서 시작한다(`~/.claude/settings.json` 의 `worktree.baseRef` 가 `fresh`, k8 c3). k8 은 이 때문에 옛 코드를 설치했다.

## 할 일

1. 빌드할 소스를 main 으로 맞춘다. worktree 안이면 `git switch --detach fca1306` 를 실행하고, `git rev-parse --short HEAD` 가 `fca1306` 인지 본다. 다르면 빌드하지 말고 `[question]` 으로 올린다. `git grep -n resolveInsideWorkspace -- src` 가 한 줄 이상 찾는지도 본다.
2. 빌드: 위 명령. 종료 코드 0 과 `codesign --verify --strict` 결과를 적는다. 빌드한 실행 파일의 `help` 에 console 이 나오는지 본다.
3. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261211-k8.app`. 11월 30일 백업(`ClaudeAPISwitch-20261130.app`)은 그대로 둔다.
4. 실행 중인 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) 같은 변수로 `zsh install.sh` 를 실행한다. 새 pid 를 `pgrep -lf ClaudeAPISwitch` 로 본다.
5. 설치된 실행 파일로 확인한다.
   - `help` 에 console 이 나온다.
   - k10 c3 의 시험 방법(가짜 키 파일 · 임시 APPSUPPORT · 요청 본문을 기록하는 임시 mock 서버 · 임시 cwd)으로 `mcp-server` 에 `console_analyze` 를 부른다. cwd 안 파일은 요청 본문에 실리고, `/etc/hosts` 는 실리지 않고 `outside_workspace` 가 있어야 한다. 실제 Keychain · 실제 API 는 쓰지 않는다.
   - k6 의 statusline 시험 한 가지: `ANTHROPIC_BASE_URL=http://127.0.0.1:18500` 에서 `$` 가 없다(임시 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR`).

## 하지 않을 것

- 파일을 고치거나 커밋하지 않는다. `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다.
- 설치나 새 앱 실행이 실패하면 3 의 백업을 `/Applications` 에 되돌리고 다시 띄운 뒤 `[question]` 으로 올린다.
- worktree 를 지우지 않는다. 메인 세션이 카드를 done 으로 옮긴 뒤 `claude rm` 으로 지운다.

## 끝난 판정

- `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 가 2 에서 빌드한 실행 파일과 같다(`cmp` 종료 코드 0).
- 새 pid 의 앱이 떠 있다.
- 5 의 세 가지 확인이 기대대로다.

`[result]` 에 1 의 HEAD 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, `cmp` 결과, 5 의 출력을 적는다.

## Comments

### c1 [assign] from=main to=k11 at=2026-12-12T05:19:06Z

claude --bg 로 시작했다. session=2a9590e7-b5f1-4184-b314-41e7746b2203 model=sonnet(model:standard) effort=medium

### c2 [result] from=k11 to=main at=2026-12-12T05:20:13Z

설치 완료. 1) HEAD fca1306 (메인 체크아웃, 전환 불필요). git grep resolveInsideWorkspace: src/Sources/claude-switch/MCPServer.swift 79·107. 2) 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 코드 0, codesign --verify --strict 종료 코드 0, 실행 파일 833,888 바이트, help 에서 console 3줄. 3) 백업: ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261211-k8.app (ditto 종료 코드 0, 20261130 백업은 그대로). 4) osascript quit 로 종료 뒤 같은 변수로 zsh install.sh 종료 코드 0. 옛 pid 93220, 새 pid 9362. cmp 설치본 vs 빌드본 종료 코드 0. 5) console_analyze (가짜 키 파일, 임시 APPSUPPORT, 127.0.0.1:18777 mock, 임시 cwd): files=[in.txt,/etc/hosts] 요청 본문에 INSIDE-MARKER-123 1회 실림, /etc/hosts 내용 없음(localhost 0회), error=outside_workspace 1회. statusline: ANTHROPIC_BASE_URL=http://127.0.0.1:18500 출력 'M 0k/200k (0%)' 에 $ 0개, 대조(ANTHROPIC_BASE_URL 없음)는 '· $1.23' 로 $ 1개. 파일 수정·커밋·push 없음. worktree 는 만들지 않았다(메인 체크아웃에서 실행).
