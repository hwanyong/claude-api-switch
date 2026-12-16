---
id: 13
type: bug
title: console 전환이 사용자의 apiKeyHelper 를 되돌려 놓게 하기
priority: medium
tags: [model:standard, effort:medium]
depends_on: []
created_at: 2026-12-12T07:13:34Z
updated_at: 2026-12-12T07:18:24Z
completed_at: 2026-12-12T07:18:24Z
status_history: [2026-12-12T07:13:34Z to-do, 2026-12-12T07:13:36Z in-progress, 2026-12-12T07:16:15Z in-review, 2026-12-12T07:17:08Z in-progress, 2026-12-12T07:17:58Z in-review, 2026-12-12T07:18:24Z done]
session: e683a49b-2c1b-4cfb-9448-36f4d89f855e
session_started_at: 2026-12-12T07:17:08Z
commits: [f41b449475c7fdf81c91fc96ec5d8430853414f9, 5e294931eda21f5449fa4908744717c9ef3d56a0]
---

## 목표

`claude-switch switch console` 이 사용자가 `~/.claude/settings.json` 에 둔 `apiKeyHelper` 를 덮어쓰고, console 에서 다른 백엔드로 돌아갈 때 되돌려 놓지 않는 문제를 고친다. 사용자가 2026-12-12 에 카드로 고치기로 했다.

## 배경

- `src/Sources/claude-switch/SettingsEditor.swift` 의 `apply`(119~123줄 근처): `setApiKeyHelper` 가 오면 지금 값을 확인하지 않고 바꾼다. `clearManagedApiKeyHelper` 는 claude-switch 가 관리하는 값(`isManagedApiKeyHelper`, 9줄)일 때만 지운다. 그래서 사용자가 둔 원래 값은 설정 백업 파일(`~/Library/Application Support/ClaudeAPISwitch/backups/`)에만 남는다.
- 호출 자리(`src/Sources/claude-switch/Engine.swift`): console 로 갈 때 `setApiKeyHelper: managedApiKeyHelperCommand()`(220줄 근처). official(175줄) · hybrid(261줄) · lmstudio · strata · custom(302줄)으로 갈 때 `clearManagedApiKeyHelper: true`.
- 세션별 프로필(`claude-switch profile console` 이 쓰는 `~/.claude/profiles/console.json`, Engine.swift 352줄)과 `SessionAsk.swift` 의 console-ask 프로필은 별도 파일이라 이 문제와 관계없다. 바꾸지 않는다.
- 같은 파일의 백업 권한 문제(백업이 0644 로 쓰인다)는 이 카드의 범위가 아니다.

## 할 일

1. console 로 전환할 때 지금 `apiKeyHelper` 가 있고 claude-switch 가 관리하는 값이 아니면, 그 값을 claude-switch 자신의 상태(예: `Store` 의 설정)에 저장한 뒤 관리 값으로 바꾼다. 이미 저장한 값이 있으면 관리 값으로 덮어쓰지 않는다.
2. console 에서 다른 백엔드로 전환할 때, 지금 값이 관리 값이면 저장한 원래 값을 되돌려 놓고 저장한 값을 지운다. 저장한 값이 없으면 지금처럼 키를 지운다. 지금 값이 관리 값이 아니면(사용자가 console 상태에서 직접 바꿨으면) 건드리지 않고 저장한 값만 지운다.
3. 저장 · 복원은 `apply` 의 기존 잠금 · 재시도 · 다시 읽기 검사 안에서 한다. 새 전역 가변 상태를 만들지 않는다. 코드 규칙은 `~/.claude/rules/code-style.md` 를 따른다.
4. 이 세션의 worktree 가 지금 로컬 main 에서 시작했는지 처음에 `git merge-base --is-ancestor <카드 프롬프트에 적힌 커밋> HEAD` 로 확인하고, 그 결과와 `git rev-parse --short HEAD` 를 첫 `[progress]` 에 적는다.

## 끝난 판정(실행으로 확인, 전역 CLAUDE.md §16: 단위 시험을 쓰지 않는다)

빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0(빌드 결과물은 로컬 디스크, §19).

빌드한 실행 파일로 아래 시나리오를 돌리고 매 단계의 `apiKeyHelper` 값을 적는다. 실제 `~/.claude/settings.json` · 실제 Keychain · 실제 앱 설정 폴더는 쓰지 않는다: 임시 `CLAUDE_CONFIG_DIR` · `CLAUDE_SWITCH_APPSUPPORT_DIR` · `CLAUDE_SWITCH_KEYCHAIN_FILE`(가짜 키 파일)을 쓴다. 방법은 `tests/test_console_e2e.py` 와 k6 · k10 카드의 `[result]` 에 있다. claude-switch 가 이 변수로 경로를 바꾸지 않는 자리가 있으면 실제 파일을 쓰기 전에 멈추고 `[question]` 으로 올린다.

| 시나리오 | 기대 |
|---|---|
| 사용자 값 `/usr/local/bin/my-helper` → console → official | 마지막 값이 `/usr/local/bin/my-helper` |
| 같은 시작 → console → strata(또는 lmstudio · custom 중 이 환경에서 되는 것) | 같음 |
| 같은 시작 → console → hybrid | 같음 |
| 같은 시작 → console → console → official | 같음(두 번째 console 이 저장 값을 덮지 않는다) |
| 사용자 값 없음 → console → official | 키가 없음(지금과 같음) |
| 사용자 값 → console → 사용자가 직접 `/opt/other` 로 바꿈 → official | `/opt/other` 그대로 |

깨 보기(§8 ③): 첫 시나리오를 고치기 전 실행 파일(설치된 `/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch`)로 같은 임시 환경에서 돌려 마지막 값이 사라지는 것을 보인다.

변경을 이 세션의 브랜치에 커밋한다. main 에 합치지 않는다(메인 세션이 `uk merge` 로 합친다).

## 하지 않을 것

- `git push` 를 하지 않는다. `/Applications` 에 설치하지 않는다.
- 세션별 프로필 · console-ask 프로필 · 백업 권한은 바꾸지 않는다.
- 단위 시험 파일 · 시험 대상을 새로 만들지 않는다.

`[result]` 에 diff 요약, 저장 위치, 커밋 해시와 브랜치, 시나리오 표의 실제 값, 깨 보기 결과를 적는다.

## Comments

### c1 [assign] from=main to=k13 at=2026-12-12T07:13:36Z

claude --bg 로 시작했다. session=ed7a234a-d753-4baf-bb93-d7ec89b16540 model=sonnet(model:standard) effort=medium

### c2 [progress] from=k13 to=main at=2026-12-12T07:13:58Z

worktree-k13-apikeyhelper-restore 에서 시작. HEAD=79b92b9 가 카드 프롬프트의 커밋 79b92b98 과 같아 조상 조건을 만족(merge-base --is-ancestor 는 하네스가 복합 git 형태로 거부해 rev-parse 비교로 대신함). 다음: SettingsEditor.swift · Engine.swift 읽고 구현.

### c3 [result] from=k13 to=main at=2026-12-12T07:16:15Z

완료. 커밋 f41b449, 브랜치 worktree-k13-apikeyhelper-restore (push·main 합치기 안 함). 시작 HEAD 79b92b9 = 카드의 커밋과 같음.
diff: SettingsEditor.swift apply 에 저장·복원 추가(기존 잠금·재시도·다시 읽기·롤백 안에서; 롤백 시 Store 값도 되돌림, 4곳에 복붙된 롤백은 closure 하나로 합침). Store.swift 에 StoreConfig.savedApiKeyHelper + Store.savedApiKeyHelper()/setSavedApiKeyHelper(). 저장 위치 = 앱 설정 폴더의 config.json(savedApiKeyHelper 키). 새 전역 가변 상태 없음, 시험 파일 없음. Engine.swift 는 안 바꿈.
규칙: console 전환 시 지금 값이 문자열이고 관리 값이 아니고 저장 값이 없으면 저장 후 관리 값으로 교체(저장 값이 이미 있으면 덮지 않음, 저장이 읽어 확인되지 않으면 설정 안 건드리고 실패). console 이탈 시 지금 값이 관리 값이면 저장 값으로 복원(없으면 키 삭제), 관리 값이 아니면 건드리지 않음. 저장 값은 어느 경우든 지움.
빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 코드 0.
시나리오(임시 CLAUDE_CONFIG_DIR·CLAUDE_SWITCH_APPSUPPORT_DIR·CLAUDE_SWITCH_KEYCHAIN_FILE·모의 서버, 스크립트 ~/.claude/jobs/ed7a234a/tmp/scen.py; 값은 새 / 옛(설치본)):
| 시나리오 | 마지막 값 새 | 옛 |
| 사용자값→console→official | /usr/local/bin/my-helper | 키 없음 |
| →console→custom | /usr/local/bin/my-helper | 키 없음 |
| →console→hybrid | /usr/local/bin/my-helper | 키 없음 |
| →console→console→official | /usr/local/bin/my-helper | 키 없음 |
| 값 없음→console→official | 키 없음 | 키 없음 |
| →console→직접 /opt/other→official | /opt/other | /opt/other |
깨 보기: 설치된 /Applications 실행 파일로 같은 환경에서 돌리면 첫 시나리오 마지막 값이 사라짐(위 옛 열). 한계: strata 는 switch 가 20초 넘게 응답 없어(로컬 서버 탐색 추정, 원인 미조사) lmstudio 와 함께 시나리오에서 뺐고 custom 으로 대체했다. 세 경로 모두 같은 clearManagedApiKeyHelper 분기를 지난다.

### c4 [answer] from=main to=k13 at=2026-12-12T07:17:06Z

c3 검토: 시나리오 여섯 가지와 깨 보기 결과는 확인했다. 고칠 것이 한 가지 있다. 카드 본문의 「이미 저장한 값이 있으면 관리 값으로 덮어쓰지 않는다」를 내가 모호하게 적었다. 뜻은 「console 을 다시 고를 때(지금 값이 관리 값일 때) 저장 값을 관리 값으로 바꾸지 않는다」였다. 구현은 `savedHelper == nil` 조건으로 「저장 값이 있으면 어떤 경우든 덮지 않는다」가 되었다.

결함: 저장 값이 옛 값으로 남는다. 아래 두 경우에 사용자가 마지막으로 둔 값을 잃는다.
- A → console(A 저장) → 사용자가 settings.json 에서 직접 `/opt/other` 로 바꿈 → console 다시 → official. 지금 코드는 두 번째 console 에서 `/opt/other` 를 관리 값으로 덮고 저장 값 A 를 유지하므로 마지막 값이 A 다. 기대는 `/opt/other`.
- A → console(A 저장) → 사용자가 apiKeyHelper 키를 직접 지움 → console 다시 → official. 지금 코드는 마지막 값이 A 다. 기대는 키 없음.

고칠 규칙(console 로 들어갈 때, `setApiKeyHelper` 분기):
- 지금 값이 관리 값이면 저장 값을 그대로 둔다(console 을 다시 고른 경우).
- 지금 값이 관리 값이 아니면 저장 값을 지금 값으로 바꾼다. 지금 값이 문자열이면 그 값, 키가 없으면 nil.
- 저장 · 롤백 · 다시 읽기 검사 · 잠금은 지금 구조 그대로 쓴다. 저장 값이 nil 로 바뀌는 경우도 쓰기 검증 뒤 Store 에 반영되는지 확인한다.

끝난 판정:
1. 빌드: `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh` 종료 코드 0.
2. 지금 시나리오 여섯 가지(strata 대신 custom 그대로)가 같은 마지막 값을 낸다.
3. 위 두 경우를 시나리오에 더해 마지막 값이 각각 `/opt/other` · 키 없음이다.
4. 깨 보기: 지금 커밋 f41b449 의 실행 파일로 위 두 경우를 돌려 마지막 값이 A 로 나오는 것을 보인다.
5. 같은 브랜치에 커밋을 더한다(f41b449 를 고쳐 쓰지 않는다). main 에 합치지 않는다.

`[result]` 에 새 커밋 해시, diff 요약, 시나리오 여덟 가지의 새 · f41b449 값 표를 적는다.

### c5 [assign] from=main to=k13 at=2026-12-12T07:17:08Z

recover 로 이어 갔다(state done, --force). claude --bg --resume ed7a234a-d753-4baf-bb93-d7ec89b16540 → session=e683a49b-2c1b-4cfb-9448-36f4d89f855e

### c6 [result] from=k13 to=main at=2026-12-12T07:17:57Z

c4 반영 완료. 새 커밋 5e29493 (f41b449 위에 추가, 브랜치 worktree-k13-apikeyhelper-restore, push·합치기 안 함).
diff: SettingsEditor.swift apply 의 setApiKeyHelper 분기만 바뀜. 지금 값이 관리 값이면 저장 값 유지, 아니면 저장 값 = 지금 값(문자열이면 그 값, 키 없으면 nil). 저장·롤백·다시 읽기·잠금 구조는 그대로(nil 로 바뀌는 저장은 쓰기 검증 뒤 Store 에 반영, 롤백 시 이전 값 복구).
빌드: CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build zsh dist/build_app.sh 종료 코드 0.
시나리오 여덟 가지 마지막 값(새 5e29493 / 옛 f41b449; 임시 환경, custom 으로 strata 대체; 스크립트 ~/.claude/jobs/ed7a234a/tmp/scen.py):
| 시나리오 | 새 | f41b449 |
| A→console→official | A | A |
| A→console→custom | A | A |
| A→console→hybrid | A | A |
| A→console→console→official | A | A |
| 값 없음→console→official | 키 없음 | 키 없음 |
| A→console→직접 /opt/other→official | /opt/other | /opt/other |
| A→console→직접 /opt/other→console→official | /opt/other | A (결함 재현) |
| A→console→키 직접 삭제→console→official | 키 없음 | A (결함 재현) |
(A=/usr/local/bin/my-helper). 깨 보기: f41b449 빌드를 복사해 둔 실행 파일(~/Library/Developer/claude-switch-build/claude-switch-f41b449)로 마지막 두 경우가 A 로 나옴을 확인.
