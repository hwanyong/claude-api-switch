---
id: 38
type: task
title: main 456d26d(k33~k37)을 /Applications 에 설치
priority: medium
tags: [model:standard, effort:high]
depends_on: []
created_at: 2026-12-16T23:39:05Z
updated_at: 2026-12-16T23:44:06Z
completed_at: 2026-12-16T23:44:06Z
status_history: [2026-12-16T23:39:05Z to-do, 2026-12-16T23:39:09Z in-progress, 2026-12-16T23:43:20Z in-review, 2026-12-16T23:44:06Z done]
session: b016e32b-fc20-4375-8437-a637b3410c2f
session_started_at: 2026-12-16T23:39:09Z
---

## 목표

main(456d26d)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 카드 k33(앱 폴더 파일 600 · 폴더 700, `settings.json` 권한 유지) · k34(`console_analyze` 범위) · k35(하위 프로세스 출력을 도는 동안 읽기) · k36(`policy --json` 이 JSON 문서 하나) · k37(문서 경로)이 설치본에 들어간다. 사용자가 2026-12-16 에 승인했다(「설치하고 push(권장)」 질문에 「권장대로」). push 는 이 카드가 하지 않는다. 메인 세션이 이 카드의 `[result]` 를 본 뒤 한다.

## 배경

- 지금 설치본은 카드 k32 가 2026-12-16 에 설치한 main e63dab7 빌드다(앱 pid 79788 이었다).
- 빌드 · 설치 방법(카드 k27 · k29 · k32): `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19). `install.sh` 의 `open` 은 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다.
- k33 의 새 판은 앱 폴더(`~/Library/Application Support/ClaudeAPISwitch`)에 쓸 때마다 그 폴더 · `backups` · `backups/mcp` · `profiles/claude` 의 일반 파일을 600, 폴더를 700 으로 맞춘다. 메뉴 앱은 시작할 때 `app.start` 를 기록하므로 새 앱이 뜨면 맞춰진다.
- `~/.claude/profiles/` 의 네 파일은 사용자가 보관하는 파일이다(사용자 결정 2026-12-15). 읽기만 하고 바꾸지 않는다.

## 할 일

1. 프로젝트 루트(main)에서 `git rev-parse --short HEAD` 가 `456d26d` 이고 추적 파일 변경이 0 인지 본다. 다르면 빌드하지 말고 `[question]` 으로 올린다.
2. 설치 전 기록(키 값 없이):
   - `stat -f '%Lp %N'` 으로 앱 폴더 자신, 그 바로 아래 파일 · 폴더, `backups` · `backups/mcp` · `profiles/claude` 의 일반 파일. 권한별 개수로 요약해도 된다.
   - `~/.claude/settings.json` · `~/.claude.json` 의 권한과 sha256.
   - `~/.claude/profiles/*.json` 의 sha256.
   - `claude-switch status` 첫 두 줄.
3. 빌드, `codesign --verify --strict`.
4. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-$(date +%Y%m%d)-pre-k33k37.app`. 기존 백업은 그대로 둔다.
5. 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) `zsh install.sh`. 옛 pid · 새 pid.
6. 설치된 실행 파일로 확인한다.
   - `status` 첫 두 줄이 2 와 같다.
   - 앱 폴더: 새 앱이 뜬 뒤 2 와 같은 목록을 다시 적는다. 폴더 700, 일반 파일 600 이고, 2 에 있던 파일이 빠지지 않았다(이름 목록 diff 에서 늘어난 것은 `switch.jsonl` 의 새 줄 같은 것뿐).
   - `~/.claude/settings.json` · `~/.claude.json` 의 권한과 sha256 이 2 와 같다(전역 모드를 바꾸지 않으므로 그대로여야 한다).
   - `claude-switch profile omlx` 를 실제 설정으로 한 번 실행한다. 경로가 `~/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json`, 권한 600. 그 줄 그대로 `claude -p "Reply with the single word OK."` 를 붙여 한 번 실행해 종료 코드 0.
   - `local check omlx --tool claude --json < <(sleep 600)` · `--tool codex --json < <(sleep 600)` 둘 다 종료 코드 0(설정 폴더 `CLAUDE_CONFIG_DIR` · `CODEX_HOME` · `CLAUDE_SWITCH_APPSUPPORT_DIR` 는 임시 폴더).
   - `policy omlx --json | python3 -m json.tool` 종료 코드 0, 최상위 키 `backends` · `command` · `schema_version`. kind 없는 `policy --json` 은 Strata 항목을 읽으므로 실행하지 않는다.
   - k34: 홈 폴더를 cwd 로 `claude-switch mcp-server` 를 띄워 stdio JSON-RPC 로 `initialize` 뒤 `tools/call`(`console_analyze`, `files` 에 없는 파일 이름 하나)을 보낸다. 이때 `CLAUDE_SWITCH_CONSOLE_BASE=http://127.0.0.1:<닫힌 포트>` 로 두어 어떤 요청도 밖으로 나가지 않게 한다. 기대: 도구 오류(`isError` true)이고 이유가 홈 폴더 거절이다.
   - `~/.claude/profiles/*.json` 의 sha256 이 2 와 같다. 그 폴더에 새 파일 0개.
   - 위 모든 출력과 새 프로필에서 실제 oMLX 키 0건(`grep -c -F -f <mode 600 임시 파일>`, 끝나면 임시 파일을 지운다).

## 하지 않을 것

- 파일을 고치거나 커밋하지 않는다. `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다.
- `claude-switch switch …` 로 전역 모드를 바꾸지 않는다. oMLX 설정을 바꾸거나 다시 시작하지 않는다. Strata 에 요청을 보내지 않는다(`local status` 를 쓰면 `--kind omlx`). 실제 Console API 에 요청을 보내지 않는다.
- `~/.claude/profiles/` · `~/.codex` · `~/.omlx` · Keychain 에 쓰지 않는다.
- 설치나 새 앱 실행이 실패하면 4 의 백업을 `/Applications` 에 되돌리고 다시 띄운 뒤 `[question]` 으로 올린다.

## 끝난 판정

- `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 가 3 에서 빌드한 실행 파일과 같다(`cmp` 종료 코드 0).
- 새 pid 의 앱이 떠 있다.
- 6 의 확인이 기대대로다.

`[result]` 에 1 의 HEAD 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, `cmp` 결과, 2 와 6 의 결과(키 값 없이)를 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k38 at=2026-12-16T23:39:09Z

claude --bg 로 시작했다. session=b016e32b-fc20-4375-8437-a637b3410c2f model=sonnet(model:standard) effort=high

### c2 [progress] from=k38 to=switch-sub-local,main at=2026-12-16T23:39:51Z

1~3단계 완료: HEAD 456d26d, 추적 변경 0. 설치 전 기록은 /Users/uhd/.claude/jobs/b016e32b/tmp/k38/before.* (앱 폴더 38항목). 빌드 종료 코드 0, codesign --verify --strict 0 (/Users/uhd/Library/Developer/claude-switch-build/ClaudeAPISwitch.app). 다음: 4 백업 · 5 설치.

### c3 [result] from=k38 to=switch-sub-local,main at=2026-12-16T23:43:16Z

main 456d26d 를 /Applications 에 설치했고 6단계 확인을 마쳤다. 기대와 다른 것은 ~/.claude.json 의 sha256 한 가지이고, mcpServers 는 같다. push 는 하지 않았다.

1. HEAD 456d26d, 추적 파일 변경 0 (설치 뒤에도 0). 파일 수정 · 커밋 0.
2·3. 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh → 종료 코드 0. codesign --verify --strict → 0.
4. 백업: /Users/uhd/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261216-pre-k33k37.app (설치 전 실행 파일과 cmp 0). 기존 백업은 그대로.
5. osascript quit 0 → 같은 변수로 zsh install.sh → 0. 옛 pid 79788, 새 pid 97178. cmp(설치본, 빌드본) 0. 설치본 codesign --verify --strict 0.

6.
- status 첫 두 줄: current: official / official serving. 설치 전과 같다.
- 앱 폴더 38항목: 전 600 1개 · 644 32개 · 755 5개 → 후 폴더 5개 700, 파일 33개 600. 이름 목록 diff 0.
- ~/.claude/settings.json: 644, sha256 115520c5… 전후 같다.
- ~/.claude.json: 권한 600 전후 같다. sha256 은 다르다(fe57d3e9… → b098395d…). claude-switch 명령을 실행하지 않은 45초 사이에도 sha256 과 mtime 이 바뀌었다(434f9d7e… → 7f9dab8f…, 16:40:33 → 16:41:12). claude-switch 가 쓰는 mcpServers(최상위 · projects.*) 해시는 설치 전과 같다. switch.jsonl 끝에 전환 이벤트 없음(설치 시점의 새 줄은 cli.install · app.start).
- profile omlx: 종료 0, ~/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json, 600. 그 줄에 -p "Reply with the single word OK." 를 붙여 실행: 종료 0, 출력 OK.
- local check omlx --tool claude --json: 종료 0, ok true, OK, 29498 ms. --tool codex: 종료 0, ok true, OK, 14364 ms.
- policy omlx --json | python3 -m json.tool: 종료 0, 최상위 키 backends · command · schema_version.
- k34: cwd=홈, CLAUDE_SWITCH_CONSOLE_BASE=http://127.0.0.1:64883 (닫힌 포트, connect_ex 61). console_analyze(files=없는 파일) → isError true, "console_analyze sent nothing. ... the workspace /Users/uhd is the home folder or above it".
- ~/.claude/profiles/*.json 4개 sha256 전후 같고 새 파일 0.
- oMLX 키: 위 출력 · 빌드/설치 로그 · 새 프로필 · switch.jsonl 에서 grep -c -F -f 0건(대조: ~/.omlx/settings.json 은 1건). 키 임시 파일(600)은 지웠다.
