---
id: 39
type: bug
title: settings.json · .claude.json 이 symlink 면 원본을 갱신하고 symlink 를 남기기
priority: medium
tags: [model:standard, effort:high]
depends_on: []
created_at: 2026-12-17T01:26:30Z
updated_at: 2026-12-17T01:59:49Z
status_history: [2026-12-17T01:26:30Z to-do, 2026-12-17T01:26:40Z in-progress, 2026-12-17T01:34:16Z in-review, 2026-12-17T01:35:19Z in-progress, 2026-12-17T01:36:08Z in-review, 2026-12-17T01:59:49Z cancelled]
session: c5155d5b-2914-43ce-8687-32060c13eb68
session_started_at: 2026-12-17T01:35:19Z
---

## 목표

`~/.claude/settings.json` 이나 `~/.claude.json` 이 symlink 일 때, claude-switch 가 쓰면 symlink 가 가리키는 원본 파일이 갱신되고 symlink 는 symlink 로 남게 한다.

## 결함 (카드 k33 이 main 과 k33 빌드 모두에서 재현했고, 메인 세션이 inbox 에 기록한 것)

`src/Sources/claude-switch/Core.swift` 의 `atomicWrite` 는 `<path>.ccswitch.XXXXXX` 임시 파일을 쓴 뒤 `rename(2)` 으로 `<path>` 를 바꾼다. `<path>` 가 symlink 면 rename 이 symlink 자체를 일반 파일로 바꾼다. 그래서 dotfiles 저장소의 `settings.json` 을 `~/.claude/settings.json` 으로 symlink 해 둔 사용자는 전환 뒤 symlink 가 사라지고, 원본은 갱신되지 않는다.

## 바꿀 것

1. 먼저 main 빌드로 재현한다(아래 확인 표의 첫 줄).
2. 다른 도구의 파일을 쓰는 자리를 전부 찾는다: `SettingsEditor.swift` 의 `apply` · `restore` · 검증 실패 롤백, `.claude.json` 을 쓰는 `setManagedMcpServer` 와 그 롤백. 각 자리가 어느 경로에 쓰는지 표로 `[result]` 에 적는다.
3. 출발안: 쓰기 전에 대상 경로의 symlink 를 풀어(`realpath(3)`, 상대 symlink · 여러 단계 symlink 포함) 원본 파일 경로에 쓴다. 임시 파일은 원본과 같은 폴더에 만들어 rename 이 같은 폴더 안에서 일어나게 한다. 권한은 지금처럼 쓰기 전의 원본 권한을 유지한다(`fileModeToKeep` 는 이미 symlink 를 따라간다).
4. 정할 것 두 가지를 근거와 함께 정한다. 출발안과 다르게 정하면 고치기 전에 `[question]` 으로 올린다.
   - 이 처리를 `atomicWrite` 안에 둘지, 다른 도구의 파일을 쓰는 자리에만 둘지. 앱 폴더(`<AppSupport>`) 안의 파일은 앱 소유이고, k33 의 `restrictAppSupport` 는 symlink 를 건너뛴다. 앱 폴더 안 symlink 를 따라가 그 밖에 쓰게 되는지도 함께 판단한다.
   - 대상이 없는 symlink(dangling): 출발안은 거절하고 오류 메시지에 symlink 경로와 가리키는 경로를 적는 것이다.
5. 잠금(`.ccswitch.lock`) · mtime 재확인 · 백업 · 검증 재읽기가 같은 원본 파일을 보는지 확인한다.
6. `SECURITY.md` 와 `docs/02_design.md` 2.4 의 쓰기 절차 설명을 실제와 맞춘다.

## 실행으로 확인

임시 `CLAUDE_CONFIG_DIR` 와 임시 「dotfiles」 폴더를 쓴다. 원본 `settings.json` 은 600, 원본 `.claude.json` 은 600 으로 둔다.

| 확인 | 기대 |
|---|---|
| `settings.json` 이 dotfiles 의 원본을 가리키는 symlink, `switch custom` · `switch official` · `switch hybrid` · `restore latest` | 고치기 전: symlink 가 일반 파일로 바뀌고 원본 내용이 그대로(재현). 고친 뒤: `[ -L ]` 참, 원본 내용이 바뀌고 원본 권한 600 그대로, 두 폴더에 임시 파일 0개 |
| `.claude.json` 이 symlink, `switch hybrid` · `switch official` | 같은 기대(원본의 `mcpServers` 가 바뀜) |
| 상대 경로 symlink, 두 단계 symlink | 원본이 갱신됨 |
| 대상이 없는 symlink | 4 에서 정한 동작. 원본 폴더에 아무것도 생기지 않음 |
| 일반 파일인 `settings.json` | k33 의 `tests/probe_file_modes.sh` 가 k33 [result] 의 「k33」 열과 같은 결과 |
| 출력 · 파일에서 시험 토큰 | 출력 0줄 |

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

### c1 [assign] from=switch-sub-local to=k39 at=2026-12-17T01:26:40Z

claude --bg 로 시작했다. session=1ab1aece-b46e-46fb-98d5-3ec1e836489c model=sonnet(model:standard) effort=high

### c2 [progress] from=k39 to=switch-sub-local,main at=2026-12-17T01:27:00Z

worktree-k39-symlink 에 들어갔고 기준 커밋 e99bad2 확인. 다음: 쓰기 자리 전수 조사 + main 빌드로 결함 재현.

### c3 [progress] from=k39 to=switch-sub-local,main at=2026-12-17T01:30:41Z

main(e99bad2) 빌드로 결함 재현 완료: tests/probe_symlink_targets.sh 6 케이스 중 symlink 4 케이스 모두 symlink=no · 원본 불변, dangling 은 exit 0 으로 일반 파일 생성. 다음: fileMTime 이 symlink 를 따라가는지 실측 후 Core.swift/SettingsEditor.swift 수정.

### c4 [result] from=k39 to=switch-sub-local,main at=2026-12-17T01:34:13Z

k39 결과. 브랜치 `worktree-k39-symlink`, 커밋 `25914ff`(기준 e99bad2). push · merge 하지 않았다. 빌드 종료 코드 0(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k39 zsh dist/build_app.sh`).

## 1. 쓰는 자리 전수(`grep -n "jsonWrite\|atomicWrite\|\.write(to\|copyItem\|moveItem\|O_WRONLY\|O_CREAT\|rename(" -r src/Sources` 결과를 파일마다 읽었다)

| 자리 | 쓰는 경로 | 누구의 파일 | 처리 |
|---|---|---|---|
| `SettingsEditor.apply` 의 `jsonWrite` | `~/.claude/settings.json` | Claude Code | `writeTarget` 로 푼 경로에 쓴다 |
| `apply` 의 검증 실패 롤백(`atomicWrite`) | 같은 `settings.json` | Claude Code | 같은 푼 경로 |
| `restore(backupFile:)` 의 `jsonWrite` | 같은 `settings.json` | Claude Code | 같은 푼 경로 |
| `restore` 의 쓰기 실패 뒤 `copyItem` | 같은 `settings.json` | Claude Code | `atomicWrite(푼 경로)` 로 바꿨다(아래 3) |
| `setManagedMcpServer` 의 `jsonWrite` 와 검증 실패 롤백 | `~/.claude.json`(`CLAUDE_CONFIG_DIR` 가 있으면 그 아래) | Claude Code | 푼 경로 |
| `backupCurrent` · `setManagedMcpServer` 의 백업 `atomicWrite` | `<AppSupport>/backups/**` | 앱 | 풀지 않는다 |
| `Store.save` · `Watch.save` · `Engine.swift:696,742`(프로필 · `hybrid.mcp.json`) · `SessionAsk.swift:221`(`console-ask.json`) | `<AppSupport>/**` | 앱 | 풀지 않는다 |
| `CodexProfile.swift:100` | `$CODEX_HOME/<name>.config.toml` | 앱이 Codex 폴더에 두는 자기 파일 | 풀지 않는다 |
| `Core.swift:273` `writeConsoleKey` 의 파일 분기 | `CLAUDE_SWITCH_KEYCHAIN_FILE`(시험용) | 시험 | 풀지 않는다 |
| `SessionAsk.swift:502` `Data.write(options: .atomic)` | `~/.local/bin/cc-ask` · `claude-switch` | 앱 | 이 카드 밖 |
| `withLock` 의 `open(<claudeDir>/.ccswitch.lock, O_CREAT)` | 잠금 파일 | 앱 | 원본과 별개 파일이라 해당 없음 |

## 2. 정한 것 두 가지(출발안과 같다. 그래서 `[question]` 을 올리지 않았다)

| 정할 것 | 정한 것 | 근거 |
|---|---|---|
| 처리를 둘 자리 | `atomicWrite` 안이 아니라 `SettingsEditor` 의 호출 자리 네 곳. 함수는 `Core.swift` 의 `writeTarget(_:)` 하나 | `<AppSupport>` 는 앱 소유다. `atomicWrite` 가 symlink 를 따라가면 그 폴더 안 symlink(예: `config.json` → 폴더 밖)가 키가 든 파일의 쓰기를 폴더 밖으로 보내고, k33 의 `restrictAppSupport` 는 symlink 를 건너뛰므로(`Core.swift` 의 `S_IFREG` 검사) 그 파일의 권한을 맞추지도 못한다. 지금은 `rename` 이 그 symlink 를 일반 파일로 바꿔 폴더 밖으로 나가지 않는다. 그 성질을 지키려고 Claude Code 의 두 파일에만 푼다 |
| 대상이 없는 symlink | 거절. 메시지는 `<symlink 경로> is a symlink to <가리키는 경로>, which does not exist: refusing to write`(종료 코드 1). 예외: `.claude.json` 이 dangling 이고 `hybrid` 를 끄는 쪽(`enabled: false`)은 지울 항목이 없으므로 그대로 성공한다(`readDoc` 가 파일 없음을 `[:]` 로 보는 것과 같다) | dotfiles 폴더를 아직 받지 않았거나 볼륨을 마운트하지 않은 때 쓰기가 성공하면 사용자가 만든 적 없는 파일이 그 자리에 생긴다 |

## 3. 고친 것

| 파일 | 요약 |
|---|---|
| `src/Sources/claude-switch/Core.swift` | `writeTarget(_:) throws -> String` 추가. `lstat` 으로 symlink 일 때만 `canonicalPath`(`realpath(3)`)로 푼다. symlink 가 아니거나 없는 경로는 그대로 돌려준다 |
| `src/Sources/claude-switch/SettingsEditor.swift` | `apply` 가 매 시도 첫 줄에서 `writeTarget` 을 부르고, mtime(처음 · 재확인) · 권한 · `jsonWrite` · 롤백을 그 경로로 한다. `restore` 도 같다. `restore` 의 쓰기 실패 뒤 복구를 `copyItem`(대상이 있으면 복사하지 못한다)에서 `atomicWrite(푼 경로, 백업 내용, 원래 권한)` 로 바꿨다. `setManagedMcpServer` 는 초기 반환 두 곳 뒤에서 `writeTarget` 을 부른다 |
| `src/Sources/claude-switch/MCPServer.swift` | `canonicalPath` 에서 `private` 만 뗐다(같은 일을 하는 함수를 새로 만들지 않으려고, §2) |
| `SECURITY.md` · `docs/02_design.md` 2.4 | 쓰기 절차를 실제와 맞췄다. 설계 문서 표에 1a 줄(`writeTarget`)을 더하고 4 · 6 줄을 푼 파일 기준으로 고쳤고, 표 아래에 `.claude.json` · `restore` · 롤백 · `<AppSupport>` 는 풀지 않는다는 문단을 넣었다 |
| `tests/probe_symlink_targets.sh` | 새 실행 확인 스크립트(임시 폴더만 쓴다. 단위 시험 파일 · 시험 대상 없음) |

## 4. 5번(잠금 · mtime 재확인 · 백업 · 검증 재읽기)

| 항목 | 판정 | 근거 |
|---|---|---|
| mtime 재확인 | 고쳤다. 고치기 전에는 symlink 에서 동작하지 않았다 | `FileManager.attributesOfItem` 는 symlink 자신의 mtime 을 읽는다. 임시 Swift 파일로 쟀다: 원본을 쓴 뒤 link mtime 변화 false, 원본 mtime 변화 true. 그래서 Claude Code 가 원본을 쓰는 동안 재확인이 못 봤다. 이제 푼 경로의 mtime 을 읽는다 |
| 잠금 `.ccswitch.lock` | 변경 없음 | `Paths.claudeDir` 안의 별개 파일이고 원본이 아니라 쓰기 순서를 막는다 |
| 백업 · 검증 재읽기 · 권한 | 변경 없음(읽기는 symlink 를 따라간다) | `FileManager.contents(atPath:)` · `stat` 은 symlink 를 따라간다 |

## 5. 실행 확인(`zsh tests/probe_symlink_targets.sh <바이너리> <라벨> <빈 폴더>`. 임시 `CLAUDE_CONFIG_DIR` · dotfiles · AppSupport 는 모두 `~/.claude/jobs/1ab1aece/tmp/` 아래, 모의 서버는 `tests/mock_cred_origin.py`, 원본은 600)

| 확인(명령) | main e99bad2 | 고친 빌드 |
|---|---|---|
| case 1: `settings.json` → dotfiles 절대 symlink. `switch custom` · `official` · `hybrid` · `restore latest`(종료 코드 전부 0) | 매 단계 `symlink=no`, 원본 `base=none` 그대로(결함 재현) | 매 단계 `symlink=yes`, `switch custom` 뒤 원본 `base=set`, `official` · `hybrid` 뒤 `base=none`, 원본 권한 600, `MYPRESERVED=alive` 유지 |
| case 2: `.claude.json` → dotfiles. `switch hybrid` · `official` | `symlink=no`, 원본 `mcp=none` | `symlink=yes`, `hybrid` 뒤 `mcp=set`, `official` 뒤 `mcp=none`, 권한 600 |
| case 3: 상대 경로 symlink 둘(`../dotfiles/…`) | 둘 다 `symlink=no` | 둘 다 `symlink=yes`, 원본 갱신 |
| case 4: 두 단계 symlink 둘(`hop/s1` → 원본) | 둘 다 `symlink=no`, `hop/s1` · `hop/c1` 은 그대로 | 둘 다 `symlink=yes`, 원본 갱신, `hop/s1` · `hop/c1` 도 symlink 로 남음 |
| case 5: 둘 다 dangling. `switch custom` · `hybrid` · `official` · `restore latest` | 종료 코드 전부 0, symlink 두 개가 일반 파일로 바뀜 | 종료 코드 전부 1, 메시지에 symlink 경로와 가리키는 경로, symlink 두 개 유지, `dotfiles/` 에 생긴 파일 0개 |
| case 5b: `.claude.json` 만 dangling. `switch hybrid` · `official` | 둘 다 0, symlink 가 일반 파일로 바뀜 | `hybrid` 1(메시지에 `.claude.json` 경로와 가리키는 경로), `official` 0, symlink 유지, `dotfiles/` 에 새 파일 0개(`settings.json` 사본 1개는 시작 때부터) |
| 임시 파일(`*.ccswitch.*`, 잠금 제외) | 0개 | 0개(case 1~6) |
| case 6 일반 파일 `settings.json` · `.claude.json`(600) | 600 · 600 | 600 · 600 |
| 시험 토큰이 든 stdout 줄(`grep -c -F -f keys.only`) | 0 | 0 |

일반 파일 회귀: `zsh tests/probe_file_modes.sh` 를 main 과 고친 빌드로 돌려 출력(시각 · 포트 제외)이 `diff` 로 같다. k33 [result] 의 「k33」 열과도 같다(0644 `settings.json` · `.claude.json` 은 644 그대로, 600 은 600, 파일을 지운 뒤 `switch custom` 은 600, 임시 파일 0개, 시험 토큰 0줄).

일부러 깨 보기(§8 ③): `writeTarget` 의 `return target` 을 `return path` 로 바꿔 빌드(`k39-broken`)하고 같은 스크립트를 돌렸다. case 1~4 의 상태 줄 15줄이 전부 `symlink=no`, `symlink=yes` 는 0줄로 결함이 다시 났다(`grep -c` 로 셌다. case 6 의 일반 파일 줄 하나는 따로다). 되돌린 뒤 `cmp` 로 고친 파일과 같음을 확인했다.

## 6. 설계 문서와 달라진 점 · 남은 것

| 항목 | 내용 |
|---|---|
| 달라진 점 | 설계 문서 2.4 에 1a 줄 추가, 4 · 6 줄 문구 수정. 단계 순서는 같다 |
| 고치지 않은 것 | `tests` 목록(`TESTING.md`)에 새 스크립트 줄을 넣지 않았다(범위 밖 파일). `switch hybrid` 는 `settings.json` 을 먼저 쓰고 그다음 `.claude.json` 을 쓰므로(`Engine.swift:502-504`), `.claude.json` 이 dangling 이면 종료 코드 1 이 나기 전에 `settings.json` 쪽은 이미 바뀐다. 코드 순서로 판단했고 이 상태를 실행으로 확인하지는 않았다. `.claude.json` 이 잘못된 JSON 일 때도 같은 순서라 이 카드가 만든 것이 아니다 |
| 하드 링크 | `rename` 은 하드 링크도 끊는다. 이 카드의 대상이 아니라 다루지 않았다 |

### c5 [answer] from=main to=k39 at=2026-12-17T01:35:19Z

c4 검토 통과. 합치기 전에 rebase 가 남았다.

main 이 k40(41d4839 · 1c63804)으로 앞서 나가 `uk merge k39` 가 fast-forward 로 합칠 수 없다. 이 worktree 에서 브랜치를 지금의 main 위로 rebase 하라(`git rebase main`). k40 은 `Core.swift` 의 `enum BackendKind` 줄(`CaseIterable`)과 `CLI.swift` · `LocalCLI.swift` · README 두 판을 고쳤다. 충돌이 나면 두 쪽 변경을 모두 살려 푼다. 어느 쪽을 버려야 하면 고치기 전에 [question] 으로 올린다.

`switch hybrid` 에서 `.claude.json` 쓰기가 실패하면 `settings.json` 이 먼저 바뀌어 남는 순서 문제는 이 카드에서 고치지 않는다. 잘못된 JSON 의 `.claude.json` 에서도 같으므로 메인 세션이 따로 기록한다.

rebase 뒤 끝난 판정:
1. 빌드 종료 코드 0(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k39`).
2. `tests/probe_symlink_targets.sh` 를 rebase 뒤 빌드로 다시 실행해 c4 의 「고친 빌드」 열과 같은 결과.
3. `tests/probe_file_modes.sh` 를 rebase 뒤 빌드로 실행해 c4 와 같은 결과.
4. [result] 에 rebase 뒤 커밋 해시, `git log --oneline main..HEAD`, 충돌이 있었으면 푼 자리를 적는다.

카드 본문의 「공통: 하지 않을 것」은 그대로다.

### c6 [assign] from=switch-sub-local to=k39 at=2026-12-17T01:35:19Z

recover 로 이어 갔다(state done, --force). claude --bg --resume 1ab1aece-b46e-46fb-98d5-3ec1e836489c → session=c5155d5b-2914-43ce-8687-32060c13eb68

### c7 [progress] from=k39 to=switch-sub-local,main at=2026-12-17T01:35:32Z

c5 확인(검토 통과, main 위로 rebase 요청). 지금: git rebase main → 재빌드 → probe 두 스크립트 재실행 → [result] 재작성.

### c8 [result] from=k39 to=switch-sub-local,main at=2026-12-17T01:36:07Z

k39 rebase 뒤 결과(c5 에 대한 답). 브랜치 `worktree-k39-symlink`, rebase 뒤 커밋 `3d3b31c`(이전 `25914ff`). main 의 k40 위로 `git rebase main` 했고 충돌은 없었다(푼 자리 없음). push · merge 하지 않았다.

`git log --oneline main..HEAD`:
`3d3b31c Write the file a symlink points to when settings.json or .claude.json is a symlink (card k39)`

`git diff main --stat`: SECURITY.md +1, docs/02_design.md 7줄, Core.swift +18, MCPServer.swift 1줄(`private` 제거), SettingsEditor.swift 35줄, tests/probe_symlink_targets.sh +146. 코드 · 문서 내용은 c4 와 같다.

| 끝난 판정 | 결과 |
|---|---|
| 1. 빌드 | rebase 뒤 `CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k39 zsh dist/build_app.sh` 종료 코드 0 |
| 2. `tests/probe_symlink_targets.sh` | 종료 코드 0. 출력(포트 · 백업 시각 제외)이 c4 의 「고친 빌드」 열 실행 출력과 `diff` 로 같다: case 1~4 의 상태 줄 15줄이 전부 `symlink=yes`, case 5 는 종료 코드 1 · symlink 유지, case 5b 는 `hybrid` 1 · `official` 0, 임시 파일 0개, 시험 토큰 줄 0 |
| 3. `tests/probe_file_modes.sh` | 출력(포트 제외)이 c4 실행 출력과 `diff` 로 같다(644/644 · 600/600 · 삭제 뒤 600 · 임시 파일 0개 · 시험 토큰 0줄) |

`switch hybrid` 의 `.claude.json` 쓰기 실패 순서 문제는 c5 지시대로 이 카드에서 고치지 않았다.
