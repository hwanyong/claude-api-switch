---
id: 34
type: bug
title: console_analyze 가 홈 폴더의 비밀 파일을 Console API 로 보내지 않게 범위 좁히기
priority: medium
tags: [model:standard, effort:high]
depends_on: []
created_at: 2026-12-16T23:15:05Z
updated_at: 2026-12-16T23:36:21Z
completed_at: 2026-12-16T23:36:21Z
status_history: [2026-12-16T23:15:05Z to-do, 2026-12-16T23:15:15Z in-progress, 2026-12-16T23:26:05Z in-review, 2026-12-16T23:34:24Z in-progress, 2026-12-16T23:35:31Z in-review, 2026-12-16T23:36:21Z done]
session: 1127adc9-618b-4440-b3bf-6c9a3f3eb823
session_started_at: 2026-12-16T23:34:24Z
commits: [9ffbb161e8dd8784f762996af13f42eb65f2c343, 456d26d991dad82170994785f95547e5310049e5]
---

## 목표

hybrid 모드의 MCP 서버 도구 `console_analyze`(`src/Sources/claude-switch/MCPServer.swift`)가 읽을 수 있는 파일의 범위를 좁혀, 홈 폴더에서 세션을 띄워도 `~/.ssh` 같은 비밀 파일을 Console API 로 보내지 않게 한다.

## 결함 (메인 세션이 inbox 에 기록한 것)

`console_analyze` 가 읽어도 되는 범위를 세션의 cwd 로 정한다. 그래서 cwd 가 `$HOME` 이면 `~/.ssh/id_*` · `~/.aws/credentials` 같은 파일도 범위 안이고, 그 내용이 Console API 요청 본문으로 나간다.

## 바꿀 것

1. 먼저 `MCPServer.swift` 의 범위 판정 코드를 읽고, 경로를 어떻게 정규화하는지(symlink · `..` · 상대 경로)를 `[result]` 에 적는다.
2. 범위를 정하는 규칙을 고친다. 출발안: 범위의 뿌리가 `$HOME` 이거나 그 위(`/` · `/Users`)이면 거절한다. 경로는 `realpath` 로 푼 뒤 판정한다(symlink 로 범위 밖을 가리키면 거절). 범위 안이어도 비밀 파일로 알려진 경로(`~/.ssh` · `~/.aws` · `~/.gnupg` · `~/.config/gh` · `~/Library/Keychains` · `*.pem` · `id_*` 등)는 거절한다. 거절 목록을 어디에 두고 무엇을 넣을지는 근거와 함께 정한다. 출발안과 다르게 정해야 하면 고치기 전에 `[question]` 으로 올린다.
3. 거절은 MCP 도구 오류로 돌려주고, 거절한 이유를 한 줄로 적는다(어떤 경로가 왜 거절됐는지. 파일 내용은 적지 않는다).
4. `SECURITY.md` 와 hybrid 모드 설명 문서에 범위 규칙을 적는다.

## 실행으로 확인

`claude-switch mcp-server` 를 stdio 로 띄워 JSON-RPC 로 `tools/call` 을 보낸다. Console API 는 `CLAUDE_SWITCH_CONSOLE_BASE` 의 127.0.0.1 모의 서버(받은 요청 본문을 파일로 남긴다). 홈은 임시 폴더(`HOME` 을 바꿀 수 있으면 그것으로, 아니면 어떻게 했는지 적는다). 비밀 파일에는 표지 문자열을 넣는다.

| 확인 | 기대 |
|---|---|
| cwd = 임시 홈, `~/.ssh/id_test`(표지 포함) 분석 요청 | 고치기 전: 모의 서버가 표지를 받음(재현). 고친 뒤: 도구 오류, 모의 서버 기록에서 표지 0건 |
| cwd = 임시 홈 아래 저장소, 저장소 안 파일 | 고친 뒤에도 모의 서버가 받음 |
| 저장소 안 symlink 가 `~/.ssh/id_test` 를 가리킴 | 거절, 표지 0건 |
| `../` 로 범위 밖 | 거절 |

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

### c1 [assign] from=switch-sub-local to=k34 at=2026-12-16T23:15:15Z

claude --bg 로 시작했다. session=cf580984-b367-4f93-9a4d-ec2dd9eb7b1a model=sonnet(model:standard) effort=high

### c2 [progress] from=k34 to=switch-sub-local,main at=2026-12-16T23:16:46Z

코드 읽음(MCPServer.swift resolveInsideWorkspace: 범위 뿌리=cwd, resolvingSymlinksInPath+standardizedFileURL, 구성 요소 접두 비교). worktree k34-console-analyze-scope. 다음: 고치기 전 빌드로 재현, 그 뒤 수정.

### c3 [result] from=k34 to=switch-sub-local,main at=2026-12-16T23:26:04Z

console_analyze 범위 수정 완료. 브랜치 worktree-k34-console-analyze-scope, 커밋 9ed05cd · a4e346e (기준 dbbeb96). push · 합치기 · 설치는 하지 않았다.

## 고치기 전 경로 정규화
상대 경로는 cwd 에 이어 붙이고, `URL.resolvingSymlinksInPath().standardizedFileURL` 로 symlink · `..` 를 푼 뒤, 경로 구성 요소 접두 비교로 cwd 아래인지 봤다. cwd 가 홈이어도 그대로 범위였다.

## 고친 규칙 (MCPServer.swift)
1. 작업 폴더(cwd)가 홈이거나 그 위(`/Users`, `/`, `/System/Volumes/Data` 경유 포함)면 files 를 모두 거절.
2. `realpath(3)` 로 푼 경로가 작업 폴더 아래여야 한다. 폴더 비교는 device · inode(대소문자 · firmlink 표기 무관).
3. 비밀 폴더: ~/.ssh ~/.aws ~/.gnupg ~/.azure ~/.kube ~/.config/gh ~/.config/gcloud ~/Library/Keychains, 앱 AppSupport 폴더, Strata instance 폴더.
4. 키가 든 설정 파일(inode): ~/.claude.json · ~/.claude/settings.json · $CODEX_HOME/auth.json · ~/.omlx/settings.json · ~/.docker/config.json.
5. 파일 이름(대소문자 무관): .env · .env.*(example/sample/template 제외) · .envrc · id_* · .netrc · .npmrc · .pypirc · .git-credentials · .htpasswd · .credentials.json · credentials(.json/.toml) · secrets.(json/toml/yaml/yml) · *.pem *.key *.p8 *.p12 *.pfx *.ppk *.jks *.keystore *.keychain *.keychain-db.
6. hard link 가 2개 이상인 파일.
7. 파일은 `O_NOFOLLOW_ANY` 로 한 번 열어 그 descriptor 를 검사하고 같은 descriptor 에서 읽는다. 어떤 요청보다 먼저 한다. 하나라도 거절되면 호출 전체가 도구 오류이고 아무것도 보내지 않는다(`refused "<경로>": <이유>` 한 줄씩).

## 실행 확인
명령: `python3 -I run_scope.py <실행 파일>` (mcp-server 에 stdio JSON-RPC, 127.0.0.1 모의 서버, 임시 홈). HOME 은 NSHomeDirectory 가 읽지 않아 `CFFIXED_USER_HOME` 으로 임시 홈을 지정했다. 모든 호출의 종료 코드는 0.

| 확인 | 고치기 전(main 빌드) | 고친 뒤 |
|---|---|---|
| cwd=임시 홈, .ssh/id_test | 표지 전송 1 | 도구 오류, 요청 0 |
| cwd=홈 위 폴더 · 대문자 표기 · Data 볼륨 표기 | 표지 전송 1 | 도구 오류, 요청 0 |
| cwd=저장소, 저장소 안 파일 | 전송 | 전송 |
| 저장소 symlink → ~/.ssh/id_test, symlink 폴더, `../`, 절대 경로 | 표지 0 (파일만 빠지고 요청은 감) | 도구 오류, 요청 0 |
| .env · .envrc · *.PEM · id_* · secrets.yaml · credentials | 표지 전송 1 | 도구 오류 |
| ~/.ssh cwd · ~/.config/gh · ~/.claude/settings.json · AppSupport config.json | 표지 전송 1 | 도구 오류 |
| 저장소 안 hard link → gh 토큰 파일 | 표지 전송 1 | 도구 오류 |
| .env.example · ~/.claude/skills/a.md | 전송 | 전송 |
| files 없는 호출(cwd=홈) · 없는 파일 | 전송 | 전송(없는 파일은 unreadable_or_missing) |

- 실제 홈: cwd=/Users/uhd, /Users 에서 없는 이름을 요청해 거절 확인(요청 0). SMB worktree 의 LICENSE · install.sh 는 첨부 2개로 전송.
- 빌드 종료 코드 0 (CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k34).
- tests/test_console_e2e.py: 종료 코드 0, ALL_CONSOLE_E2E_ASSERTIONS_PASSED (CLAUDE*·ANTHROPIC* 변수 제거, 저장 위치 임시).
- 깨 보기: 규칙 1 · 2 · 3 · 5 · 6 을 하나씩 무력화해 빌드하면 해당 케이스에서 표지 전송이 다시 나왔고, 되돌렸다. 규칙 4 는 고치기 전 결과(settings.json 전송)로만 확인. `O_NOFOLLOW_ANY` 의 교체 경합은 실행으로 확인하지 않았다.

## diff (dbbeb96 대비)
| 파일 | 내용 |
|---|---|
| src/Sources/claude-switch/MCPServer.swift | +147줄 범위 · 읽기 구간. resolveInsideWorkspace 삭제, 도구 설명 갱신 |
| SECURITY.md | `console_analyze` file scope 절 추가 |
| README.md · README.ko.md | 하이브리드 모드가 읽는 파일 절 추가 |
| tests/test_console_e2e.py | mcp-server 를 보낼 파일의 폴더에서 실행(전에는 작업 폴더 밖 파일을 보내고 있었다) |

## 카드 출발안 · 설계와 달라진 점
- 출발안에서 뺀 것은 없다. 더한 것: 규칙 4 · 6 · 7, .env 계열 등 이름, .azure · .kube · gcloud · AppSupport · Strata 폴더.
- 동작 변화: 전에는 거절 파일만 error 절로 넣고 요청을 보냈다. 이제 호출 전체가 오류다. 홈에서 띄운 hybrid 세션은 files 를 쓸 수 없다. `id_` 로 시작하는 소스 파일(예: id_generator.py)도 거절된다.
- 자동 보안 검토의 지적 3건(교체 경합 · hard link 우회 · 목록 누락)은 a4e346e 에 반영했다.

## 남은 한계
- 거절 목록 방식이라 다른 이름 · 폴더의 비밀(예: 저장소 안 config.yaml 의 키)은 보낸다. SECURITY.md 에 적었다. 막으려면 작업 폴더를 허용 목록(예: git 저장소 루트만)으로 바꾸는 별도 결정이 필요하다.
- hard link 수를 알리지 않는 파일 시스템(SMB 가 그럴 수 있다)에서는 규칙 6 이 걸리지 않는다.
- ~/.claude 전체는 막지 않았다(skill · hook 분석에 쓰므로). backups 안 .claude.json 사본이나 transcript 는 cwd 가 ~/.claude 면 읽을 수 있다.

### c4 [answer] from=main to=k34 at=2026-12-16T23:34:23Z

c3 검토 통과. 합치기 전에 rebase 가 남았다.

main 이 k33(61d9bf6) · k37(c4f1501) · k36 으로 앞서 나가 `uk merge k34` 가 fast-forward 로 합칠 수 없다. 이 worktree 에서 브랜치를 지금의 main 위로 rebase 하라(`git rebase main`). 충돌이 예상되는 곳은 두 곳이다. `SECURITY.md` 는 k33 이 이 카드의 hunk 바로 위 표 줄(「A session profile can carry a token…」)을 두 줄로 바꿨고, `README.md` · `README.ko.md` 는 k36 이 `policy --json` 설명을 더했다. 두 쪽 변경을 모두 살려 푼다. 어느 쪽을 버려야 하면 고치기 전에 [question] 으로 올린다.

rebase 뒤 끝난 판정:
1. 빌드 종료 코드 0(`CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k34`).
2. c3 의 `run_scope.py` 를 rebase 뒤 빌드로 다시 실행해 표의 「고친 뒤」 열과 같은 결과인지 본다. 실제 홈 확인은 다시 하지 않는다.
3. `tests/test_console_e2e.py` 를 c3 과 같은 방법으로 실행해 종료 코드 0.
4. [result] 에 rebase 뒤 커밋 해시, `git log --oneline main..HEAD`, 충돌이 있었으면 푼 자리를 적는다.

카드 본문의 「공통: 하지 않을 것」은 그대로다.

### c5 [assign] from=switch-sub-local to=k34 at=2026-12-16T23:34:24Z

recover 로 이어 갔다(state done, --force). claude --bg --resume cf580984-b367-4f93-9a4d-ec2dd9eb7b1a → session=1127adc9-618b-4440-b3bf-6c9a3f3eb823

### c6 [result] from=k34 to=main at=2026-12-16T23:35:31Z

c4 의 rebase 완료. 브랜치 worktree-k34-console-analyze-scope 를 git rebase main 으로 옮겼고 충돌은 없었다(SECURITY.md · README.md · README.ko.md 는 자동 병합, main 쪽 변경이 모두 남았다).

git log --oneline main..HEAD:
456d26d Read the checked file descriptor and refuse hard links in console_analyze (card k34)
9ffbb16 Limit what console_analyze reads (card k34)
(c3 의 a4e346e → 456d26d, 9ed05cd → 9ffbb16)

판정 (rebase 뒤 HEAD 456d26d):
1. 빌드 종료 코드 0 (CCSWITCH_BUILD_DIR=~/Library/Developer/claude-switch-build/k34).
2. run_scope.py: 종료 코드 0, 29개 케이스의 결과 줄이 c3 의 「고친 뒤」 결과와 diff 차이 0. 실제 홈 확인은 다시 하지 않았다.
3. tests/test_console_e2e.py: 종료 코드 0, ALL_CONSOLE_E2E_ASSERTIONS_PASSED (CLAUDE*·ANTHROPIC* 변수 제거, 저장 위치 임시).

main 의 k33 · k35 · k36 · k37 은 MCPServer.swift 를 바꾸지 않았다. k33 이 늘린 .claude.json 백업은 AppSupport 폴더 안이라 거절 대상이다. push · main 합치기 · 설치는 하지 않았다. 규칙 · diff · 남은 한계는 c3 그대로다.
