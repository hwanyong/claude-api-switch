---
id: 53
type: task
title: main 12c7002(k42~k52)을 Applications 에 설치
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-17T05:25:04Z
updated_at: 2026-12-17T05:27:23Z
completed_at: 2026-12-17T05:27:23Z
status_history: [2026-12-17T05:25:04Z to-do, 2026-12-17T05:25:05Z in-progress, 2026-12-17T05:26:49Z in-review, 2026-12-17T05:27:23Z done]
session: 877c0ca2-0f7e-44f6-918e-8182ebd146a7
session_started_at: 2026-12-17T05:25:05Z
---

## 목표

main(12c7002)을 빌드해 `/Applications/ClaudeAPISwitch.app` 을 바꿔 넣는다. 카드 k42~k52 가 설치본에 들어간다: 전역 파일을 쓰지 않고 세션 프로필만 쓰는 구조(k45), custom · LM Studio 토큰의 Keychain 보관과 메뉴 항목(k46), 인자 해석기 하나와 종료 코드 64 · 66 · 69 · 73(k47), 남은 Strata instance 파일 판정(k51 · k52), LM Studio 창 크기(k52), 문서 출력 생성(k48). 사용자가 2026-12-16 에 승인했다(「합치고 나면 설치하고 푸시까지 진행해」). push 는 이 카드가 하지 않는다. 메인 세션이 이 카드의 `[result]` 를 본 뒤 한다.

## 배경

- 지금 설치본은 카드 k38 이 2026-12-16 에 설치한 main 456d26d 빌드다.
- 빌드 · 설치 방법(카드 k38): `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 뒤 같은 변수로 `zsh install.sh`. 빌드 결과물은 로컬 디스크에 쓴다(전역 CLAUDE.md §19). `install.sh` 의 `open` 은 떠 있는 앱을 다시 시작하지 않으므로 설치 전에 앱을 끝낸다.
- k46 의 새 판은 프로세스가 시작할 때마다 `config.json` 의 `custom.token` · `lmstudioToken` 을 Keychain 으로 옮긴다. 2026-12-17 에 메인 세션이 키 이름만 읽어 보니 지금 `config.json` 의 최상위 키는 `modelFor` · `policyFor` 뿐이라 옮길 토큰이 없다. 설치 뒤에도 그 두 키뿐인지 확인한다.
- k45 의 새 판은 `~/.claude/settings.json` · `~/.claude.json` 을 쓰지 않는다. `~/.claude.json` 은 Claude Code 가 수시로 고치므로 파일 sha256 대신 `mcpServers`(최상위와 `projects.*`)의 해시를 비교한다(k38 c3).
- `~/.claude/profiles/` 의 네 파일은 사용자가 보관하는 파일이다. 읽기만 한다.
- 실제 서버 시험 규칙(사용자 지시 2026-12-16): 한 번에 한 서비스만 모델을 올리고 시험 뒤 반드시 해제한다. `tests/probe_real_backends.sh` 가 이 차례를 지킨다(시작 전 다른 두 서비스가 모델을 갖지 않는지 확인, 끝나거나 실패해도 해제). 상태는 임시 폴더에 둔다.

## 할 일

1. 프로젝트 루트(main)에서 `git rev-parse --short HEAD` 가 `12c7002` 이고 추적 파일 변경이 0 인지 본다. 다르면 빌드하지 말고 `[question]` 으로 올린다.
2. 설치 전 기록(키 값 없이):
   - `stat -f '%Lp %N'` 으로 앱 폴더(`~/Library/Application Support/ClaudeAPISwitch`)의 폴더 · 일반 파일 권한, 권한별 개수.
   - `config.json` 의 키 이름 목록(값은 적지 않는다).
   - `security find-generic-password -s ClaudeAPISwitch.console` · `.custom` · `.lmstudio` 의 종료 코드만(`-w` · `-g` 를 쓰지 않는다).
   - `~/.claude/settings.json` 의 권한과 sha256, `~/.claude.json` 의 권한과 `mcpServers` 해시.
   - `~/.claude/profiles/*.json` 의 sha256.
   - 지금 설치본의 `claude-switch status` 출력에서 백엔드 줄 앞까지(옛 판이 남긴 항목이 있으면 그 이름).
3. 빌드, `codesign --verify --strict`.
4. 백업: `ditto /Applications/ClaudeAPISwitch.app ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-$(date +%Y%m%d)-pre-k42k52.app`. 기존 백업은 그대로 둔다.
5. 앱을 끝내고(`osascript -e 'quit app "ClaudeAPISwitch"'`, 안 끝나면 kill) `zsh install.sh`. 옛 pid · 새 pid.
6. 설치된 실행 파일로 확인한다.
   - `cmp` 설치본 · 빌드본 종료 코드 0, 설치본 `codesign --verify --strict` 0.
   - 앱 폴더: 폴더 700, 일반 파일 600, 2 에 있던 파일이 빠지지 않았다.
   - `config.json` 의 키 이름이 2 와 같다. Keychain 세 항목의 종료 코드가 2 와 같다. `claude-switch lmstudio token show` 의 출력(stored 또는 none)과 종료 코드.
   - `~/.claude/settings.json` 의 sha256 · `~/.claude.json` 의 `mcpServers` 해시가 2 와 같다.
   - `claude-switch status` 의 백엔드 줄 앞까지가 2 와 같은 항목 이름을 낸다.
   - `claude-switch nosuchcommand` 종료 코드 64, `claude-switch switch strata --model --no-autostart` 종료 코드 64(k47 이 설치본에 들어갔는지).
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

### c1 [assign] from=main to=k53 at=2026-12-17T05:25:05Z

claude --bg 로 시작했다. session=877c0ca2-0f7e-44f6-918e-8182ebd146a7 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k53 to=main at=2026-12-17T05:25:37Z

1(HEAD 12c7002, 추적 변경 0)·2(설치 전 기록, 앱 pid 708) 끝. 다음: 3 빌드

### c3 [result] from=k53 to=main at=2026-12-17T05:26:49Z

설치 완료. HEAD 12c7002(추적 파일 변경 0).
- 빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 코드 0, codesign --verify --strict 0. 설치: 같은 변수로 zsh install.sh 종료 코드 0.
- 백업: ~/Library/Developer/claude-switch-backup/ClaudeAPISwitch-20261216-pre-k42k52.app. 옛 pid 708, 새 pid 60280. 설치본 cmp 종료 코드 0, 설치본 codesign 0.
- 앱 폴더: 설치 전·후 폴더 5개 700, 일반 파일 33개 600, 파일 목록 동일. config.json 키 이름 [modelFor, policyFor] 전후 동일. Keychain console 0 · custom 44 · lmstudio 44 전후 동일. lmstudio token show: none, 종료 코드 1.
- ~/.claude/settings.json sha256(115520c5…) · ~/.claude.json mcpServers 해시(37d27f11…) · profiles 4개 sha256 전후 동일, profiles 새 파일 0개.
- nosuchcommand 64, switch strata --model --no-autostart 64, policy omlx --json | json.tool 0.
- status 출력은 전후 차이가 의도한 표시뿐: current 줄이 selected/current 두 줄로, LM Studio 모델에 (N ctx) 추가. 항목 이름은 같다. status 는 백엔드 줄 마커가 없어 전체를 비교했다(status 가 console 에 요청해 note: http 401 이 나오는 것은 전후 동일, 이 카드가 보낸 것이 아니라 status 의 기존 동작).
- 실제 oMLX(Qwen4-35B-A3B-oQ4e-mtp) tests/probe_real_backends.sh 종료 코드 0, FAIL 0줄. memory_pressure free 86% (시작 전) → 73% (올린 뒤) → 86% (해제 뒤). 스크립트의 해제 뒤 읽기에서 omlx 모델 0개.
- 관찰 2건: ① probe 의 switch 출력은 "oMLX · Qwen4-35B-A3B-oQ8e-mtp" 를 선택했다고 쓰는데 run 의 modelUsage 는 oQ4e 였다(PASS 처리, 원인 미조사). ② 카드 종료 후 따로 읽은 /v1/models/status 에서 loaded 로 보인 항목은 MarkItDown 하나(probe 의 해제 뒤 읽기는 0개였고, 이 항목이 이전부터 있었는지는 확인하지 않았다).
- oMLX 키 grep -c -F -f 결과 모든 로그 0건, 임시 키 파일 삭제. 화면 확인은 하지 않았다(메뉴 확인은 사용자 일).
