---
id: 57
type: task
title: 설치본으로 실제 LM Studio · Strata 서버 다시 시험(한 번에 한 서비스)
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-17T09:42:04Z
updated_at: 2026-12-17T10:34:11Z
completed_at: 2026-12-17T10:34:11Z
status_history: [2026-12-17T09:42:04Z to-do, 2026-12-17T09:42:06Z in-progress, 2026-12-17T10:22:28Z in-review, 2026-12-17T10:34:11Z done]
session: 048c3224-f763-4148-8131-ccd6f6216f6f
session_started_at: 2026-12-17T09:42:06Z
---

## 목표

지금 설치본(`/Applications/ClaudeAPISwitch.app`, main 90cb315 빌드, 카드 k56)이 실제 LM Studio 와 실제 Strata 에서 `switch` · `run` · `profile` 로 요청을 보내고 응답을 받는지 확인한다. 카드 k49 는 k46 까지 반영한 빌드로 세 서비스를 통과했고, 그 뒤 k47(인자 해석기) · k51(Strata 키 선택) · k52(LM Studio 창 크기를 `/api/v0/models` 에서 읽음) · k55(응답 없는 엔진의 시간 초과)는 모의 서버로만 확인했다. oMLX 는 k53 · k56 이 설치본으로 다시 확인했으므로 이 카드에서 시험하지 않는다. 사용자가 2026-12-17 에 이 시험을 승인했다.

## 지킬 것(사용자 지시 2026-12-16)

- 한 번에 한 서비스만 모델을 올리고, 시험이 끝나면(실패해도) 반드시 해제한다. 차례: LM Studio → 해제 확인 → Strata → 해제 확인.
- 시작 전에 다른 두 서비스(oMLX · LM Studio · Strata 중 시험하지 않는 두 가지)가 모델을 갖지 않는지 본다. 이 카드가 올리지 않은 모델이 올라가 있으면(예: oMLX 의 `MarkItDown`) 해제하지 않는다. 시험을 시작하지 말고 그 모델 이름과 서비스를 적어 `[question]` 으로 올린다.

## 방법

- 시험 스크립트: `zsh tests/probe_real_backends.sh /Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch lmstudio qwen4-35b-a3b-oq4e-mtp <빈 임시 폴더>`, 그 뒤 같은 형식으로 `strata qwen4-35b-a3b-compact <다른 빈 임시 폴더>`. 모델 id 는 k49 가 쓴 것이다. 지금 그 id 가 없으면 `[question]` 으로 올린다.
- 이 스크립트는 claude-switch 상태와 Claude Code 설정을 임시 폴더에 두고, 모델을 올리고 해제한다(LM Studio 는 `lms load` · `lms unload`, Strata 는 Strata 앱 서버의 load · unload API). 신호를 받아도 해제하고 끝난다. 종료 코드는 FAIL 줄 수다.
- Strata 는 Strata 앱(`Strata.app` 의 `host/server/index.mjs`)이 떠 있어야 load 할 수 있다. 재부팅 뒤라 LM Studio(Bionic) 나 Strata 앱이 떠 있지 않으면 띄우지 말고 `[question]` 으로 올린다.

## 하지 않을 것

- `src/` · 문서를 고치거나 커밋하지 않는다. push 하지 않는다.
- oMLX 에 모델을 올리거나 내리지 않는다. `~/.omlx` · `~/.claude/profiles` · Keychain 에 쓰지 않는다. 사용자의 `~/Library/Application Support/ClaudeAPISwitch` 에서 `switch` 를 실행하지 않는다(스크립트는 임시 폴더를 쓴다).
- `~/.strata` 의 파일을 직접 고치거나 지우지 않는다(load · unload 로 Strata 가 쓰고 지우는 것은 그대로 둔다).
- 키 · 토큰 값을 출력 · 코멘트에 적지 않는다.
- 결함을 찾으면 고치지 않고 재현 절차와 함께 `[result]` 에 적는다.

## 끝난 판정

`[result]` 에 서비스마다 다음을 적는다.
1. 시작 전 세 서비스의 모델 상태(스크립트의 before 줄).
2. 확인마다 종료 코드와 핵심 출력(응답 문구, 서버가 받은 요청 수와 `model`).
3. `memory_pressure -Q` 의 여유 비율: 시작 전 · 올린 뒤 · 해제 뒤.
4. 해제 뒤 그 서비스에 이 카드가 올린 모델이 0개인 것.
5. `~/.claude/settings.json` 의 sha256 이 전후 같은 것.
6. 출력 · 로그에서 실제 키 값 0건(`grep -c -F -f <권한 600 임시 파일>`, 끝나면 임시 파일을 지운다).

## Comments

### c1 [assign] from=main to=k57 at=2026-12-17T09:42:06Z

claude --bg 로 시작했다. session=048c3224-f763-4148-8131-ccd6f6216f6f model=sonnet(model:standard) effort=medium

### c2 [question] from=k57 to=main at=2026-12-17T09:42:50Z

정할 것: 시험 서비스가 떠 있지 않다. 시험은 시작하지 않았고 모델도 올리지 않았다(2026-12-17 읽은 상태).
- LM Studio: Bionic.app 프로세스 없음(pgrep). 다만 lms ps --json 이 로컬 서비스를 스스로 띄워 [] 를 냈다(모델 0개). qwen4-35b-a3b-oq4e-mtp 는 lms ls 에 있다.
- Strata: Strata.app 의 host/server/index.mjs 프로세스 없음. ~/.strata/data/native-instances/ 에 12-09 날짜 인스턴스 파일 1개(qwen4-35b-a3b-ultra, 포트 18500)가 남아 있으나 18500 은 listen 하지 않는다(이 카드가 만든 것이 아니라 건드리지 않음).
- oMLX: 포트 8000 응답 없음(oMLX.app 프로세스 없음). 올라간 모델 0개.
- 여유 메모리 91%. ~/.claude/settings.json sha256 앞 16자 115520c595bc7c3b.
선택지: (A) Bionic.app 과 Strata.app 을 사용자가 띄운 뒤 알려 주면 LM Studio -> Strata 순서로 진행(권장: 지시대로 내가 앱을 띄우지 않음, 대가는 대기). (B) lms 헤드리스 서비스로 LM Studio 만 먼저 시험(Bionic 없이 lms load/unload 가 동작하나 k49 와 환경이 다름), Strata 는 앱이 뜰 때까지 보류. (C) 내가 두 앱을 띄움(사용자 화면에 창이 뜨고 지시와 어긋남). 답이 올 때까지 멈춘다.

### c3 [user-decision] from=main to=k57 re=c2 at=2026-12-17T10:08:18Z

c2 결정: (A). 사용자가 2026-12-17 에 Bionic(LM Studio)과 Strata 앱을 띄웠다. oMLX 는 꺼 둔 채로 둔다(이 시험에 쓰지 않는다). 본문의 차례대로 LM Studio -> 해제 확인 -> Strata -> 해제 확인으로 진행한다. 시작 전 상태 확인에서 이 카드가 올리지 않은 모델이 보이면 여전히 멈추고 [question] 으로 올린다.

### c4 [question] from=k57 to=main at=2026-12-17T10:08:41Z

정할 것: 시작 전 확인에서 oMLX 에 이 카드가 올리지 않은 모델이 있다. 카드 지시대로 해제하지 않고 시험을 시작하지 않았다.
- oMLX(포트 8000, pid 55346): 올라간 모델 MarkItDown (engine_type markitdown). 읽은 명령: /v1/models/status.
- LM Studio: Bionic 떠 있음, lms ps --json = [] (0개). Strata: 앱 서버 pid 54877 떠 있음, 엔진 인스턴스 없음(12-09 날짜 stale 파일 1개는 그대로). 여유 메모리 78%.
선택지: (A, 권장) MarkItDown 은 크기 0 인 보조 엔진(markitdown)이라 LM Studio·Strata 메모리 시험에 영향이 없다고 보고, 그대로 두고 진행하며 [result] 에 시작 전 상태로 적는다. 대가: 시작 전 세 서비스 모델 0개라는 지시 조건의 예외를 승인받는 것. (B) 사용자가 MarkItDown 을 해제한 뒤 알려 준다. 대가: 대기. 답이 올 때까지 멈춘다.

### c5 [user-decision] from=main to=k57 re=c4 at=2026-12-17T10:18:59Z

c4 결정: (A) MarkItDown 은 그대로 두고 진행한다(사용자 선택). 사용자 추가 지시: 「동시에 하지말고 하나씩 번갈아가면서 사용이 끝난 모델과 서비스는 종료해서 메모리를 아껴.」 그래서 차례를 이렇게 한다: (1) LM Studio 시험 → 모델 해제(lms unload) 확인 → Bionic 앱 종료(osascript -e 'quit app "Bionic"', 끝나지 않으면 [question]) → 프로세스가 없어진 것과 memory_pressure -Q 확인. (2) 그 뒤 Strata 시험 → 엔진 unload 확인 → Strata 앱 종료(osascript -e 'quit app "Strata"') → 앱 서버 프로세스가 없어진 것과 memory_pressure -Q 확인. oMLX 는 이 시험에 쓰지 않으므로 건드리지 않는다(종료하지 않는다). 앱을 다시 띄우는 일은 하지 않는다. [result] 에 각 단계의 여유 비율을 적는다.

### c6 [progress] from=k57 to=main at=2026-12-17T10:20:46Z

LM Studio 시험 끝: 스크립트 FAIL 0줄(종료 0), switch·run·profile 모두 응답 pong, 서버 로그 POST /v1/messages 2건 model qwen4-35b-a3b-oq4e-mtp. 여유 메모리 시작 86% · 올린 뒤 70% · lms unload 뒤 80%. 해제 확인 뒤 Bionic 종료(osascript quit): 프로세스·헬퍼 0개, 여유 82%. 주의: 종료 직후 확인용 lms ps 가 Bionic 을 다시 띄워서 한 번 더 종료했다(이후 lms 안 부름). 다음: Strata 시험.

### c7 [result] from=k57 to=main at=2026-12-17T10:22:28Z

결과: LM Studio · Strata 모두 설치본(/Applications/ClaudeAPISwitch.app)으로 통과. 결함 없음. 코드·문서 변경 0, 커밋 0.
1. 시작 전(스크립트 before 줄): LM Studio 0개, Strata 엔진 0개(12-09 stale 인스턴스 파일 1개는 이 카드 것이 아니라 그대로), oMLX: 모델 MarkItDown(markitdown 보조 엔진)만, 사용자 승인(c5)으로 그대로 둠, 스크립트 줄에는 보조 엔진이 걸러져 '-' 로 나옴.
2. LM Studio qwen4-35b-a3b-oq4e-mtp: 스크립트 종료 0(FAIL 0). switch 0 · run -p 0(22초, result 'pong', modelUsage 해당 모델 1개) · profile 0 · profile 명령 -p 0(1초, 'pong'). lms 로그 POST /v1/messages 2건, body model 2건 모두 같은 id.
   Strata qwen4-35b-a3b-compact: 종료 0(FAIL 0). switch 0 · run -p 0(33초, 'pong') · profile 0 · profile 명령 -p 0(1초, 'pong'). 엔진 로그 prompt 줄 9 -> 11(+2).
3. 여유 메모리(memory_pressure -Q): LM Studio 시작 86% · 올린 뒤 70% · lms unload 뒤 80% · Bionic 종료 뒤 82%. Strata 시작 82% · 올린 뒤 25% · unload 뒤 75% · Strata 종료 뒤 77%.
4. 해제 뒤 이 카드가 올린 모델: LM Studio 0개(스크립트 state 줄), Strata 엔진 0개, 인스턴스 파일은 올리기 전 1개 -> 올린 뒤 2 -> 해제 뒤 1(stale 파일만 남음).
5. ~/.claude/settings.json sha256 전후 동일(64자 전체 비교, 앞 16자 115520c595bc7c3b).
6. 출력·로그(스크립트 출력 2개 · 임시 폴더 out/*)에서 oMLX api_key 값 0건(grep -c -F -f 권한 600 임시 파일, 삭제함). Strata 쪽 키는 목록에 넣지 않았다(Strata 키 파일을 읽지 않음), 스크립트는 키를 출력하지 않는 구조.
앱 종료: Bionic · Strata 모두 osascript quit 으로 프로세스 0개 확인. oMLX(pid 55346)는 건드리지 않음, 앱을 다시 띄우지 않음. 부작용 한 가지: Bionic 종료 직후 상태 확인용으로 부른 lms ps 가 Bionic 을 다시 띄워 한 번 더 종료했다(그 뒤 lms 호출 없음, 종료 확인 82%). 사용자 추가 작업: Bionic·Strata 앱은 사용자가 필요할 때 다시 띄운다.
