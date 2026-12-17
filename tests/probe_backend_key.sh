#!/bin/zsh
# backend-key exit-code table. Prints no key value: only byte counts, exit codes, and
# grep -c -F -f counts of the key in stdout/stderr.
# usage: zsh tests/probe_backend_key.sh <claude-switch binary>
# Every source is a temporary copy (CLAUDE_SWITCH_OMLX_HOME, CLAUDE_SWITCH_STRATA_INSTANCES,
# CLAUDE_SWITCH_APPSUPPORT_DIR, CLAUDE_SWITCH_KEYCHAIN_FILE, CFFIXED_USER_HOME for ~/.lmstudio);
# the real ~/.omlx, ~/.strata, ~/.lmstudio, ~/Library and the login Keychain are not read.
BIN=$1
T=$(mktemp -d)
trap 'rm -rf $T' EXIT
FAKE="probe-fake-backend-key-0123456789"
print -r -- "$FAKE" > $T/fake.key

row() {  # row <label> <omlx-home> <args...>
  local label=$1 home=$2; shift 2
  env CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CODEX_HOME=$T/codex \
      CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc.json CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CFFIXED_USER_HOME=$T/home \
      CLAUDE_SWITCH_OMLX_HOME=$home $BIN "$@" > $T/out 2> $T/err
  local rc=$?
  printf '| %s | `%s` | %s | %s | %s | %s |\n' "$label" "${*[1,-1]}" $rc \
    $(wc -c < $T/out | tr -d ' ') $(wc -c < $T/err | tr -d ' ') \
    "$(grep -c -F -f $T/fake.key $T/out)/$(grep -c -F -f $T/fake.key $T/err)"
}

mk() {  # mk <dir> <json>
  mkdir -p $1; print -r -- "$2" > $1/settings.json
}
mk $T/ok        '{"server":{"port":8000},"auth":{"api_key":"'$FAKE'"}}'
mk $T/noauth    '{"server":{"port":8000}}'
mk $T/nokey     '{"server":{"port":8000},"auth":{}}'
mk $T/empty     '{"auth":{"api_key":""}}'
mk $T/blank     '{"auth":{"api_key":"   "}}'
mk $T/number    '{"auth":{"api_key":12345}}'
mk $T/broken    '{"auth":{"api_key":"'$FAKE'"'
mkdir -p $T/absent
O=http://127.0.0.1:8000

echo '| 경우 | 명령 | 종료 코드 | stdout 바이트 | stderr 바이트 | 키 출현 stdout/stderr |'
echo '|---|---|---|---|---|---|'
row "omlx: 주소 같음"                       $T/ok      backend-key omlx --for $O
row "omlx: 끝에 /"                          $T/ok      backend-key omlx --for $O/
row "omlx: Codex base_url(/v1)"             $T/ok      backend-key omlx --for $O/v1
row "omlx: scheme · host 대문자"            $T/ok      backend-key omlx --for HTTP://127.0.0.1:8000
row "omlx: port 다름"                        $T/ok      backend-key omlx --for http://127.0.0.1:8001
row "omlx: host 이름 다름(localhost)"        $T/ok      backend-key omlx --for http://localhost:8000
row "omlx: path 다름"                        $T/ok      backend-key omlx --for $O/v2
row "omlx: URL 아님"                         $T/ok      backend-key omlx --for not-a-url
row "omlx: 옛 형식(--for 없음)"              $T/ok      backend-key omlx
row "omlx: auth 없음"                        $T/noauth  backend-key omlx --for $O
row "omlx: auth 에 api_key 없음"             $T/nokey   backend-key omlx --for $O
row "omlx: api_key 빈 문자열"                $T/empty   backend-key omlx --for $O
row "omlx: api_key 공백만"                   $T/blank   backend-key omlx --for $O
row "omlx: api_key 가 숫자"                  $T/number  backend-key omlx --for $O
row "omlx: settings.json 이 JSON 아님"       $T/broken  backend-key omlx --for $O
row "omlx: settings.json 없음"               $T/absent  backend-key omlx --for $O
for k in official console hybrid; do
  row "키가 없는 kind"                       $T/ok      backend-key $k --for $O
done
row "strata: instance 파일 없음"             $T/ok      backend-key strata --for http://127.0.0.1:18500
mkdir -p $T/strata
print -r -- '{"host":"127.0.0.1","port":18400,"api_key":"other-instance-key"}' > $T/strata/a.json
print -r -- '{"host":"127.0.0.1","port":18500,"api_key":"'$FAKE'"}' > $T/strata/b.json
row "strata: 두 번째 instance 의 주소"       $T/ok      backend-key strata --for http://127.0.0.1:18500
row "strata: 어느 instance 의 주소도 아님"    $T/ok      backend-key strata --for http://127.0.0.1:18501
row "strata: 옛 형식"                        $T/ok      backend-key strata
row "custom: 선언 없음"                      $T/ok      backend-key custom --for http://127.0.0.1:9
env CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CODEX_HOME=$T/codex \
  CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc.json CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CFFIXED_USER_HOME=$T/home \
  $BIN custom set --base http://127.0.0.1:9 --token $FAKE > /dev/null 2>&1
row "custom: 선언한 base"                    $T/ok      backend-key custom --for http://127.0.0.1:9
row "custom: base 끝에 /"                    $T/ok      backend-key custom --for http://127.0.0.1:9/
row "custom: 다른 port"                      $T/ok      backend-key custom --for http://127.0.0.1:10
row "custom: 옛 형식"                        $T/ok      backend-key custom
row "kind 없음"                              $T/ok      backend-key
row "모르는 kind"                            $T/ok      backend-key foo --for $O
row "--for 값 없음"                          $T/ok      backend-key omlx --for
row "인자 두 개(--for 아님)"                 $T/ok      backend-key omlx extra

# The rows with exit 0 print exactly the key: stdout compared with the key file (cmp, no print).
# LM Studio: the token of an earlier config.json, moved to the Keychain file by the first command;
# its server config port is 18600 (the stand-in ~/.lmstudio, no `lms`), and 1234 is always tried.
mkdir -p $T/home/.lmstudio/.internal
print -r -- '{"port":18600}' > $T/home/.lmstudio/.internal/http-server-config.json
row "lmstudio: 저장한 토큰 없음"             $T/ok      backend-key lmstudio --for http://127.0.0.1:18600
python3 -I -c 'import json,sys
p,k=sys.argv[1:]; d=json.load(open(p)); d["lmstudioToken"]=k; json.dump(d,open(p,"w"))' $T/app/config.json $FAKE
row "lmstudio: server config 의 port"        $T/ok      backend-key lmstudio --for http://127.0.0.1:18600
row "lmstudio: 1234"                         $T/ok      backend-key lmstudio --for http://127.0.0.1:1234
row "lmstudio: 다른 port"                    $T/ok      backend-key lmstudio --for http://127.0.0.1:18601
row "lmstudio: 옛 형식"                      $T/ok      backend-key lmstudio
echo "config.json 의 lmstudioToken · custom.token 키 수: $(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); print(int("lmstudioToken" in d) + int("token" in d.get("custom",{})))' $T/app/config.json)"

for args in "omlx --for $O" "strata --for http://127.0.0.1:18500" "custom --for http://127.0.0.1:9" \
            "lmstudio --for http://127.0.0.1:18600"; do
  env CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata \
    CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc.json CFFIXED_USER_HOME=$T/home \
    CLAUDE_SWITCH_OMLX_HOME=$T/ok $BIN backend-key ${=args} | cmp -s - $T/fake.key
  echo "backend-key $args: stdout == key file: cmp exit $?"
done
echo "usage stderr: $(env CLAUDE_SWITCH_OMLX_HOME=$T/ok $BIN backend-key 2>&1 >/dev/null)"
