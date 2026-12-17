---
id: 56
type: task
title: main 90cb315(k54 · k55)을 Applications 에 설치
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-17T05:44:49Z
updated_at: 2026-12-17T05:47:28Z
completed_at: 2026-12-17T05:47:28Z
status_history: [2026-12-17T05:44:49Z to-do, 2026-12-17T05:44:50Z in-progress, 2026-12-17T05:47:03Z in-review, 2026-12-17T05:47:28Z done]
session: 524908c9-7219-411e-9e64-d4fbee172e69
session_started_at: 2026-12-17T05:44:50Z
---

## 목표

main(90cb315)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 카드 k54(`switch omlx` 가 티어마다 다른 모델을 `opus=…, sonnet=…, haiku=…` 로 알림) · k55(응답 없는 엔진 앞에서 `fetchModels` 가 첫 시간 초과 뒤 나머지 인증 헤더를 시도하지 않음)가 설치본에 들어간다. 사용자가 2026-12-16 에 승인했다(「합치고 나면 설치하고 푸시까지 진행해」). push 는 이 카드가 하지 않는다. 메인 세션이 이 카드의 `[result]` 를 본 뒤 한다.

## 배경

- 지금 설치본은 카드 k53 이 2026-12-17 에 설치한 main 12c7002 빌드다(앱 pid 60280 이었다). 그 결과는 카드 k53 c3 에 있다. 설치 전후 비교의 기준으로 쓴다.
- 빌드 · 설치 방법(카드 k38): `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19). `install.sh` 의 `open` 은 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다.
- k46 의 새 판은 프로세스가 시작할 때마다 `config.json` 의 `custom.token` · `lmstudioToken` 을 Keychain 으로 옮긴다. 카드 k53 이 2026-12-17 에 키 이름만 읽어 보니 지금 `config.json` 의 최상위 키는 `modelFor` · `policyFor` 뿐이라 옮길 토큰이 없다. 설치 뒤에도 그 두 키뿐인지 확인한다.
- k45 의 새 판은 `~/.claude/settings.json` · `~/.claude.json` 을 쓰지 않는다. `~/.claude.json` 은 Claude Code 가 수시로 고치므로 파일 sha256 대신 `mcpServers`(최상위와 `projects.*`)의 해시를 비교한다(k38 c3).
- `~/.claude/profiles/` 의 네 파일은 사용자가 보관하는 파일이다. 읽기만 한다.
- 실제 서버 시험 규칙(사용자 지시 2026-12-16): 한 번에 한 서비스만 모델을 올리고 시험 뒤 반드시 해제한다. `tests/probe_real_backends.sh` 가 이 차례를 지킨다(시작 전 다른 두 서비스가 모델을 갖지 않는지 확인, 끝나거나 실패해도 해제). 상태는 임시 폴더에 둔다.

## 할 일

1. 프로젝트 루트(main)에서 `git rev-parse --short HEAD` 가 `90cb315` 이고 추적 파일 변경이 0 인지 본다. 다르면 빌드하지 말고 `[question]` 으로 올린다.
2. 설치 전 기록(키 값 없이):
   - `stat -f '%Lp %N'` 으로 앱 폴더(`~/Library/Application Support/ClaudeAPISwitch`)의 폴더 · 일반 파일 권한, 권한별 개수.
   - `config.json` 의 키 이름 목록(값은 적지 않는다).
   - `security find-generic-password -s ClaudeAPISwitch.console` · `.custom` · `.lmstudio` 의 종료 코드만(`-w` · `-g` 를 쓰지 않는다).
   - `~/.claude/settings.json` 의 권한과 sha256, `~/.claude.json` 의 권한과 `mcpServers` 해시.
   - `~/.claude/profiles/*.json` 의 sha256.
   - 지금 설치본의 `claude-switch status` 출력에서 백엔드 줄 앞까지(옛 판이 남긴 항목이 있으면 그 이름).
3. 빌드, `codesign --verify --strict`.
4. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-$(date +%Y%m%d)-pre-k54k55.app`. 기존 백업은 그대로 둔다.
5. 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) `zsh install.sh`. 옛 pid · 새 pid.
6. 설치된 실행 파일로 확인한다.
   - `cmp` 설치본 · 빌드본 종료 코드 0, 설치본 `codesign --verify --strict` 0.
   - 앱 폴더: 폴더 700, 일반 파일 600, 2 에 있던 파일이 빠지지 않았다.
   - `config.json` 의 키 이름이 2 와 같다. Keychain 세 항목의 종료 코드가 2 와 같다. `claude-switch lmstudio token show` 의 출력(stored 또는 none)과 종료 코드.
   - `~/.claude/settings.json` 의 sha256 · `~/.claude.json` 의 `mcpServers` 해시가 2 와 같다.
   - `claude-switch status` 의 백엔드 줄 앞까지가 2 와 같은 항목 이름을 낸다.
   - `claude-switch nosuchcommand` 종료 코드 64.
   - k54: `zsh tests/probe_switch_model.sh /Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch installed <빈 임시 폴더>`(모의 서버) 종료 코드 0, oMLX 줄의 `switch` 문구가 티어별 모델을 적는다.
   - k55: `zsh tests/probe_models_timeout.sh /Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch installed <빈 임시 폴더> 1`(모의 서버) 에서 응답 없는 엔진 앞의 `local command strata` 가 약 5 초, 401 다음 Bearer 로 모델 목록을 받는 줄이 통과.
   - `policy omlx --json | python3 -m json.tool` 종료 코드 0.
   - 실제 oMLX 한 번: `zsh tests/probe_real_backends.sh /Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch omlx Qwen4-35B-A3B-oQ4e-mtp <빈 임시 폴더>` 종료 코드 0(FAIL 0줄). 시작 전 · 올린 뒤 · 해제 뒤 `memory_pressure -Q` 의 여유 비율과, 끝난 뒤 oMLX 에 올라간 모델이 0개인 것을 적는다. LM Studio · Strata 는 이 카드에서 시험하지 않는다.
   - `~/.claude/profiles/*.json` 의 sha256 이 2 와 같고 그 폴더에 새 파일 0개.
   - 위 모든 출력 · 빌드와 설치 로그에서 실제 oMLX 키 0건(`grep -c -F -f <권한 600 임시 파일>`, 끝나면 임시 파일을 지운다).

## 하지 않을 것

- 파일을 고치거나 커밋하지 않는다. `git push` 를 하지 않는다.
- 빌드 결과물을 `~/LOCAL` 아래(SMB)에 쓰지 않는다.
- 설치본으로 `claude-switch switch …` 를 실제 설정 폴더에서 실행하지 않는다(사용자의 `config.json` 의 선택이 바뀐다). `run` · `switch` 는 위 시험 스크립트 안에서만, 임시 폴더로 실행된다.
- oMLX 설정을 바꾸거나 다시 시작하지 않는다. Strata · LM Studio 에 모델을 올리지 않는다. 실제 Console API 에 요청을 보내지 않는다.
- `~/.claude/profiles/` · `~/.codex` · `~/.omlx` · `~/.strata` 에 쓰지 않는다. Keychain 항목을 만들거나 지우지 않는다(설치본이 옮길 토큰이 있으면 옮기는 것은 앱의 동작이므로 그 결과만 적는다).
- 화면 확인을 하지 않는다(Mac Studio 에 창을 띄우지 않는다. 메뉴 확인은 사용자 일로 남아 있다).
- 설치나 새 앱 실행이 실패하면 4 의 백업을 `/Applications` 에 되돌리고 다시 띄운 뒤 `[question]` 으로 올린다.

## 끝난 판정

- 설치본 실행 파일이 3 에서 빌드한 것과 같다(`cmp` 종료 코드 0).
- 새 pid 의 앱이 떠 있다.
- 6 의 확인이 기대대로다. 기대와 다른 항목은 그대로 적는다.

`[result]` 에 1 의 HEAD 해시, 빌드 · 설치 명령과 종료 코드, 백업 경로, 옛 pid · 새 pid, `cmp` 결과, 2 와 6 의 결과(키 값 없이)를 적는다.

## Comments

### c1 [assign] from=main to=k56 at=2026-12-17T05:44:50Z

claude --bg 로 시작했다. session=524908c9-7219-411e-9e64-d4fbee172e69 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k56 to=main at=2026-12-17T05:45:17Z

1 HEAD 90cb315 확인(추적 파일 변경은 .uhd-kanban/.gitignore 1개, 시작 전부터). 2 설치 전 기록을 임시 파일에 저장함(앱 폴더 700, 일반 파일 33개 600, config 키 modelFor·policyFor, Keychain console 0 · custom 44 · lmstudio 44). 다음: 빌드

### c3 [result] from=k56 to=main at=2026-12-17T05:47:02Z

k54·k55 가 설치본에 들어갔다.
1 HEAD 90cb315. 추적 파일 변경은 .uhd-kanban/.gitignore 1개(시작 전부터).
3 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 0, codesign --verify --strict 0.
4 백업: ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261216-pre-k54k55.app (codesign 0, 기존 백업 그대로).
5 설치: osascript quit 로 끝남, 같은 변수로 zsh install.sh 종료 0. 옛 pid 60280, 새 pid 1134.
6 확인(설치 전 2 와 비교):
- cmp 설치본·빌드본 0, 설치본 codesign 0.
- 앱 폴더 700, 일반 파일 33개 전부 600, 폴더 5개 700. 설치 전과 같다.
- config.json 최상위 키 modelFor·policyFor 그대로. Keychain console 0 · custom 44 · lmstudio 44 설치 전후 같다. lmstudio token show 는 'lmstudio token: none', 종료 1.
- ~/.claude/settings.json sha256 115520c5… 644 그대로. ~/.claude.json mcpServers 해시 37d27f11… 그대로.
- ~/.claude/profiles 네 파일 sha256 그대로, 파일 4개(새 파일 0).
- status 항목: official serving, console stopped, hybrid stopped, lmstudio serving, strata stopped, omlx serving, custom absent. 설치 전과 같다. 이 판의 status 출력에는 백엔드 줄이 없어 전체 항목 줄을 비교했다.
- nosuchcommand 종료 64. policy omlx --json | python3 -m json.tool 종료 0.
- k54 probe_switch_model.sh(모의 서버) 종료 0. oMLX 줄: 선택 완료 → oMLX · opus=Qwen4-35B-A3B-oQ8e-mtp, sonnet=Qwen4-35B-A3B-oQ4e-mtp, haiku=Qwen4-35B-A3B-oQ4e-mtp. 세션 요청 모델도 티어별로 갈렸다.
- k55 probe_models_timeout.sh(모의 서버, 1) 종료 0. 응답 없는 엔진 앞의 local command strata 5018 ms. 응답 없고 파일 두 개인 backend-key 10017 ms(파일 수만큼 시간 초과 한 번씩, 이 줄은 local command 가 아님). 401 다음 Bearer 로 모델 목록: exit 0, mock-model 1건.
- 실제 oMLX probe_real_backends.sh … omlx Qwen4-35B-A3B-oQ4e-mtp 종료 0, fails=0. memory_pressure 여유: 시작 전 87%, 올린 뒤 74%, 해제 뒤 87%. 해제 뒤 oMLX 가 올린 모델 목록(/v1/models/status)에 Qwen4 두 모델은 없다. 다만 MarkItDown 1개가 loaded 로 나온다. 시험 시작 전 probe 출력 'omlx: -' 에는 없었고 이 카드가 올린 것이 아니다(다른 도구가 올렸을 가능성, 확인하지 않았고 건드리지 않았다). 판정 '모델 0개'는 Qwen 기준으로만 참이다.
- 키 누출: 출력·로그 파일 7개와 모의 시험 폴더 grep -c -F -f 0건. 임시 키 파일 삭제함.
기대와 다른 항목: (1) MarkItDown 위 항목. (2) status 에 백엔드 줄이 없음. 나머지는 기대대로. 메뉴 화면 확인은 사용자 일. push 는 하지 않았다.
