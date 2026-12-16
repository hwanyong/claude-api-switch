---
id: 32
type: task
title: main(e63dab7) 빌드를 /Applications 에 설치(k30 · k31)
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-16T22:48:33Z
updated_at: 2026-12-16T22:51:22Z
completed_at: 2026-12-16T22:51:22Z
status_history: [2026-12-16T22:48:33Z to-do, 2026-12-16T22:48:37Z in-progress, 2026-12-16T22:50:36Z in-review, 2026-12-16T22:51:22Z done]
session: 26a4c3a9-7d6b-4c0a-8c6c-359b1ce999d8
session_started_at: 2026-12-16T22:48:37Z
---

## 목표

main(e63dab7)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 카드 k30(`backend-key <kind> --for <base URL>`)과 k31(세션 프로필을 `<AppSupport>/profiles/claude/` 에 씀)이 설치본에 들어간다. 사용자가 2026-12-16 에 승인했다(「합치고 나면 설치하고 푸시까지 진행해」). push 는 이 카드가 하지 않는다. 메인 세션이 이 카드의 `[result]` 를 본 뒤 한다.

## 배경

- 지금 설치본은 카드 k29 가 2026-12-15 10:52 에 설치한 main eb0fb3b 빌드다.
- 빌드 · 설치 방법(카드 k27 · k29): `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19). `install.sh` 의 `open` 은 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다.
- k30 을 설치하면 옛 형식 helper(`backend-key <kind>`, `--for` 없음)는 종료 코드 1 로 거절된다. 메인 세션이 2026-12-15 에 읽어 본 바로는 이 Mac 에 옛 형식을 쓰는 파일이 없다: `~/.claude/profiles/` 의 `console.json` · `console-ask.json` 은 `keychain-key`, `lmstudio.json` · `strata.json` 은 helper 없음, `~/.codex/ccswitch-*.config.toml` 없음, 전역 모드 official.
- `~/.claude/profiles/` 의 네 파일은 사용자가 보관하는 파일이다(사용자 결정 2026-12-15). 읽기만 하고 바꾸지 않는다.

## 할 일

1. 프로젝트 루트(main)에서 `git rev-parse --short HEAD` 가 `e63dab7` 이고 추적 파일 변경이 0 인지 본다. 다르면 빌드하지 말고 `[question]` 으로 올린다.
2. 설치 전 기록: `~/.claude/profiles/*.json` 의 sha256, `~/.claude/settings.json` 의 `apiKeyHelper` 값 형식(값의 실행 파일 뒤 인자만, 키 없음), `ls ~/.codex/ccswitch-*.config.toml`(없으면 없다고), `claude-switch status` 첫 두 줄.
3. 빌드, `codesign --verify --strict`.
4. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261216-pre-k30k31.app`. 기존 백업은 그대로 둔다.
5. 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) `zsh install.sh`. 옛 pid · 새 pid.
6. 설치된 실행 파일로 확인한다.
   - `status` 첫 두 줄이 2 와 같다.
   - `claude-switch profile omlx` 를 실제 설정으로 한 번 실행한다(앱 전용 폴더에 쓰는 앱의 보통 동작이다). 출력 둘째 줄의 경로가 `~/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json` 인지, 그 파일 권한이 600 인지, 그 파일의 `apiKeyHelper` 가 `backend-key omlx --for 'http://127.0.0.1:8000'` 형식인지(키 없음) 본다.
   - 그 줄 그대로 `claude -p "Reply with the single word OK."` 를 붙여 한 번 실행한다(공백 경로, 실제 oMLX). 종료 코드 0.
   - `local check omlx --tool claude --json < <(sleep 600)` · `--tool codex --json < <(sleep 600)` 둘 다 종료 코드 0(설정 폴더 `CLAUDE_CONFIG_DIR` · `CODEX_HOME` · `CLAUDE_SWITCH_APPSUPPORT_DIR` 는 임시 폴더). codex 쪽 모델이 `Qwen4-35B-A3B-oQ8e-mtp` 인지 본다(oMLX Integrations 의 Codex 모델, 사용자가 2026-12-15 에 정함).
   - `~/.claude/profiles/*.json` 의 sha256 이 2 와 같다. 그 폴더에 새 파일 0개.
   - 위 모든 출력과 새 프로필에서 실제 oMLX 키 0건(`grep -c -F -f <mode 600 임시 파일>`, 끝나면 임시 파일을 지운다).

## 하지 않을 것

- 파일을 고치거나 커밋하지 않는다. `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다.
- `claude-switch switch …` 로 전역 모드를 바꾸지 않는다. oMLX 설정을 바꾸거나 다시 시작하지 않는다. Strata 에 요청을 보내지 않는다(`local status` 를 쓰면 `--kind omlx`).
- `~/.claude/profiles/` · `~/.codex` · `~/.omlx` · Keychain 에 쓰지 않는다.
- 설치나 새 앱 실행이 실패하면 4 의 백업을 `/Applications` 에 되돌리고 다시 띄운 뒤 `[question]` 으로 올린다.

## 끝난 판정

- `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch` 가 3 에서 빌드한 실행 파일과 같다(`cmp` 종료 코드 0).
- 새 pid 의 앱이 떠 있다.
- 6 의 확인이 기대대로다.

`[result]` 에 1 의 HEAD 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, `cmp` 결과, 2 와 6 의 결과(키 값 없이)를 적는다.

## Comments

### c1 [assign] from=switch-sub-local to=k32 at=2026-12-16T22:48:37Z

claude --bg 로 시작했다. session=26a4c3a9-7d6b-4c0a-8c6c-359b1ce999d8 model=sonnet(model:standard) effort=medium

### c2 [result] from=k32 to=switch-sub-local,main at=2026-12-16T22:50:36Z

main e63dab7 빌드를 /Applications/ClaudeAPISwitch.app 에 설치했다. 커밋 · push · 파일 수정 0.
1) HEAD e63dab7, 추적 파일 변경 0.
2) 설치 전: ~/.claude/profiles 4개 sha256 기록, settings.json apiKeyHelper 없음, ~/.codex/ccswitch-*.config.toml 없음, status = 'current: official / official serving'.
3) CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh rc=0, codesign --verify --strict rc=0.
4) 백업 ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261216-pre-k30k31.app (ditto rc=0, verify rc=0).
5) osascript quit rc=0(kill 불필요), 같은 변수로 zsh install.sh rc=0. pid 23220 -> 79788. 빌드 실행 파일과 cmp rc=0.
6) status 첫 두 줄 동일. profile omlx rc=0, 둘째 줄 경로 = ~/Library/Application Support/ClaudeAPISwitch/profiles/claude/omlx.json, 권한 600, apiKeyHelper = "/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch" backend-key omlx --for 'http://127.0.0.1:8000'. 그 줄 + claude -p rc=0, stdout 'OK'(stderr 에 claude.ai connectors 비활성 경고, unrecognized_model 로그). local check omlx claude rc=0 ok=true / codex rc=0 ok=true, 두 쪽 model = Qwen4-35B-A3B-oQ8e-mtp(임시 설정 폴더). ~/.claude/profiles sha256 동일, 새 파일 0. 확인 출력 · 새 프로필 · 임시 설정 폴더에서 실제 oMLX 키 0건, 키 임시 파일은 지움.
