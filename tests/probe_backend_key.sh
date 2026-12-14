#!/bin/zsh
# backend-key exit-code table. Prints no key value: only byte counts, exit codes, and
# grep -c -F -f counts of the key in stdout/stderr.
# usage: zsh tests/probe_backend_key.sh <claude-switch binary>
# Reads the real ~/.omlx/settings.json once (read only) for the rows marked with the real file.
BIN=$1
T=$(mktemp -d)
# $T holds a copy of the real key for counting, so it is removed however the script ends.
trap 'rm -rf $T' EXIT
FAKE="probe-fake-omlx-key-0123456789"
print -r -- "$FAKE" > $T/fake.key

row() {  # row <label> <omlx-home or -> <args...>
  local label=$1 home=$2; shift 2
  local -a envs=(CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CODEX_HOME=$T/codex
                 CLAUDE_SWITCH_KEYCHAIN_FILE=$T/fake.key CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata)
  [[ $home != - ]] && envs+=(CLAUDE_SWITCH_OMLX_HOME=$home)
  env $envs $BIN "$@" > $T/out 2> $T/err
  local rc=$?
  local keyfile=$T/fake.key
  [[ $home == - ]] && keyfile=$T/real.key
  printf '| %s | `%s` | %s | %s | %s | %s |\n' "$label" "backend-key ${*[2,-1]}" $rc \
    $(wc -c < $T/out | tr -d ' ') $(wc -c < $T/err | tr -d ' ') \
    "$(grep -c -F -f $keyfile $T/out)/$(grep -c -F -f $keyfile $T/err)"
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

# The real key file only for counting: read by python, written to a mode-600 file, never printed.
python3 -I -c 'import json,os,sys; k=json.load(open(os.path.expanduser("~/.omlx/settings.json")))["auth"]["api_key"]; fd=os.open(sys.argv[1],os.O_WRONLY|os.O_CREAT,0o600); os.write(fd,k.encode())' $T/real.key

echo '| 경우 | 명령 | 종료 코드 | stdout 바이트 | stderr 바이트 | 키 출현 stdout/stderr |'
echo '|---|---|---|---|---|---|'
row "실제 ~/.omlx (읽기만)"           -          backend-key omlx
row "auth.api_key 있음"               $T/ok      backend-key omlx
row "auth 없음"                        $T/noauth  backend-key omlx
row "auth 에 api_key 없음"             $T/nokey   backend-key omlx
row "api_key 빈 문자열"                $T/empty   backend-key omlx
row "api_key 공백만"                   $T/blank   backend-key omlx
row "api_key 가 숫자"                  $T/number  backend-key omlx
row "settings.json 이 JSON 아님"       $T/broken  backend-key omlx
row "settings.json 없음"               $T/absent  backend-key omlx
for k in official console hybrid lmstudio strata custom unknown; do
  row "키가 없는 kind"                 $T/ok      backend-key $k
done
mkdir -p $T/strata; print -r -- '{"host":"127.0.0.1","port":18500,"api_key":"'$FAKE'"}' > $T/strata/probe.json
row "instance 파일에 api_key 있음"    $T/ok      backend-key strata
rm $T/strata/probe.json
env CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CODEX_HOME=$T/codex \
  CLAUDE_SWITCH_KEYCHAIN_FILE=$T/fake.key CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata \
  $BIN custom set --base http://127.0.0.1:9 --token $FAKE > /dev/null 2>&1
row "선언한 custom 에 token 있음"     $T/ok      backend-key custom
row "kind 없음"                        $T/ok      backend-key
row "모르는 kind"                      $T/ok      backend-key foo
row "인자 두 개"                       $T/ok      backend-key omlx extra

# The real-key run: stdout equals the key in ~/.omlx/settings.json (cmp, no print).
$BIN backend-key omlx | tr -d '\n' | cmp -s - $T/real.key; echo "real stdout == settings.json auth.api_key: cmp exit $?"
echo "usage stderr: $(env CLAUDE_SWITCH_OMLX_HOME=$T/ok $BIN backend-key 2>&1 >/dev/null)"
