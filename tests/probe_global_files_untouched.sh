#!/bin/zsh
# Card k45 run: switching a backend never writes Claude Code's settings.json and .claude.json, and
# `claude-switch run` starts claude on the selected backend (docs/05_session_profile_switch.md 5.9).
# usage: zsh tests/probe_global_files_untouched.sh <claude-switch binary> <label> <empty work folder>
# One mock (tests/mock_cred_origin.py) per backend on 127.0.0.1, each logging under the kind's name,
# so a request that arrives names the backend it reached. Every claude-switch, Claude Code, Codex,
# oMLX, Strata and LM Studio folder is under the work folder; CFFIXED_USER_HOME moves LM Studio's.
# Sections 1-3 run a stand-in `claude` that prints its arguments, because the real one writes
# .claude.json itself; section 4 runs the real one. Prints names, hashes, exit codes and counts; the
# keys are random per run and stay in the work folder. Exit code = number of FAIL rows.
SRC=$1 LABEL=$2 T=$3
REPO=${0:A:h:h}
[[ -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder>" >&2; exit 2; }
mkdir -p $T; T=${T:A}
APP="$T/app support" CFG=$T/claude LMS=$T/home/.lmstudio/bin/lms
mkdir -p $CFG "$APP" $T/omlx $T/codex $T/strata $T/out $T/cwd $T/standin ${LMS:h}
BIN=$T/claude-switch
cp $SRC $BIN
for v in ${(k)parameters[(I)ANTHROPIC_*|CLAUDE*]}; do unset $v; done

KINDS=(console hybrid lmstudio strata custom omlx)
typeset -A PORT KEY
ports=($(python3 -I -c 'import socket
s=[socket.socket() for _ in range(5)]
[x.bind(("127.0.0.1",0)) for x in s]
print(*(x.getsockname()[1] for x in s))'))
i=0 pids=()
for k in console lmstudio strata custom omlx; do
  PORT[$k]=${ports[$((++i))]}
  KEY[$k]=k45-$k-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
  printf '%s-key\t%s\n' $k ${KEY[$k]} >> $T/keys.tsv
done
cut -f2 $T/keys.tsv > $T/keys.only
for k in ${(k)PORT}; do
  python3 -I $REPO/tests/mock_cred_origin.py ${PORT[$k]} $k $T/keys.tsv $T/mock.log & pids+=($!)
done
trap "kill $pids 2>/dev/null" EXIT
python3 -I $REPO/tests/wait_port.py ${(v)PORT} || exit 1
at() { print -r -- http://127.0.0.1:${PORT[$1]}; }

print -r -- '{"ClaudeAPISwitch.console":"'${KEY[console]}'"}' > $T/kc
print -r -- '{"lmstudioToken":"'${KEY[lmstudio]}'"}' > "$APP/config.json"
print -r -- '{"host":"127.0.0.1","port":'${PORT[strata]}',"api_key":"'${KEY[strata]}'","model_name":"mock-model"}' > $T/strata/s.json
print -r -- '{"server":{"port":'${PORT[omlx]}'},"auth":{"api_key":"'${KEY[omlx]}'"},"claude_code":{"opus_model":"Qwen4-35B-A3B-oQ8e-mtp","sonnet_model":"Qwen4-35B-A3B-oQ4e-mtp","haiku_model":"Qwen4-35B-A3B-oQ4e-mtp"}}' > $T/omlx/settings.json
print -r -- "#!/bin/sh
echo 'The server is running on port ${PORT[lmstudio]}.'" > $LMS
print -r -- '#!/bin/sh
for a in "$@"; do printf "arg: %s\n" "$a"; done' > $T/standin/claude
chmod +x $LMS $T/standin/claude
export CLAUDE_CONFIG_DIR=$CFG CLAUDE_SWITCH_APPSUPPORT_DIR="$APP" CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_SWITCH_CONSOLE_BASE=$(at console) CFFIXED_USER_HOME=$T/home \
  CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
REAL_PATH=$PATH
export PATH=$T/standin:$PATH

fails=0 n=0
check() {  # check <text> <status of the condition>
  if (( $2 == 0 )); then echo "PASS  $1"; else echo "FAIL  $1"; (( fails++ )); fi
}
cs() { n=$((n+1)); $BIN "$@" < /dev/null > $T/out/$n.out 2> $T/out/$n.err; rc=$?; }
row() { cs "$@"; [[ $rc == 0 ]]; check "claude-switch $* -> exit $rc" $?; }
# sha256, mode, inode and mtime (fractional seconds) of the two global files; "absent" without one.
sig() {
  local f
  for f in $CFG/settings.json $CFG/.claude.json; do
    [[ -e $f ]] && echo "${f:t} $(shasum -a 256 < $f | cut -c1-16) $(stat -f '%Lp inode=%i mtime=%Fm' $f)" || echo "${f:t} absent"
  done
}
unchanged() {  # unchanged <text> <sig before>
  local now=$(sig)
  [[ $now == "$2" ]]; local ok=$?
  check "$1" $ok
  (( ok == 0 )) || diff <(print -r -- "$2") <(print -r -- "$now") | grep '^[<>]' | sed 's/^/        /'
}
every_kind() {
  cs custom set --base $(at custom) --token ${KEY[custom]} --model mock-model
  for k in $KINDS; do
    local before=$(sig)
    row switch $k --no-autostart
    unchanged "  global files after switch $k" "$before"
    row profile $k
    row run -- -p "say hi"
  done
  row switch official
  row run -- -p "say hi"
  row switch hybrid
  row console clear
  [[ $($BIN status --json | python3 -I -c 'import json,sys;print(json.load(sys.stdin).get("selected",{}).get("kind"))') == official ]]
  check "console clear while hybrid is selected -> selected is official" $?
  # Only the Console item comes back: the custom and LM Studio items stay in the file.
  python3 -I -c 'import json,sys
p,k=sys.argv[1:]; d=json.load(open(p)); d["ClaudeAPISwitch.console"]=k; json.dump(d,open(p,"w"))' $T/kc ${KEY[console]}
}

echo "## $LABEL"
echo "### 1. user global files present, stand-in claude"
print -r -- '{"hooks":{"PreToolUse":[]},"env":{"MYPRESERVED":"alive"},"permissions":{"allow":["Read"]}}' > $CFG/settings.json
print -r -- '{"userID":"u","mcpServers":{"mine":{"type":"stdio","command":"/usr/bin/true","args":[]}}}' > $CFG/.claude.json
chmod 640 $CFG/settings.json; chmod 600 $CFG/.claude.json
sig | sed 's/^/    /'
first=$(sig)
every_kind
unchanged "both global files after every command above" "$first"
[[ ! -e $CFG/.ccswitch.lock ]]; check "no .ccswitch.lock" $?
[[ -z $(print -r -- "$APP"/backups/**/*(N.)) ]]; check "no new file in <AppSupport>/backups" $?

echo "### 2. no global files, stand-in claude"
rm -f $CFG/settings.json $CFG/.claude.json $CFG/.ccswitch.lock
every_kind
unchanged "claude-switch created no global file" "$(print 'settings.json absent\n.claude.json absent')"

echo "### 3. arguments of run, refusals and status"
cs run hybrid -- -p "say hi"
[[ $(sed "s|$APP|<AppSupport>|" $T/out/$n.out) == $'arg: --mcp-config\narg: <AppSupport>/profiles/claude/hybrid.mcp.json\narg: --settings\narg: <AppSupport>/profiles/claude/hybrid.json\narg: -p\narg: say hi' ]]
check "run hybrid: --mcp-config <file> --settings <file> -p 'say hi'" $?
cs run official -- --settings x
[[ $rc == 0 && $(cat $T/out/$n.out) == $'arg: --settings\narg: x' ]]; check "run official -- --settings x -> exit $rc, arguments passed as given" $?
cs run custom -- --settings x
[[ $rc == 64 && ! -s $T/out/$n.out ]]; check "run custom -- --settings x -> exit $rc, claude not started" $?
cs run custom -- --settings=x
[[ $rc == 64 && ! -s $T/out/$n.out ]]; check "run custom -- --settings=x -> exit $rc, claude not started" $?
cs switch strata --no-autostart
mv $T/strata/s.json $T/strata.off
cs run -- -p "say hi"
[[ $rc != 0 && $rc != 2 && ! -s $T/out/$n.out ]]; check "run while the selected backend does not serve -> exit $rc, claude not started" $?
cs switch custom; cs switch strata --no-autostart
[[ $rc == 1 ]]; check "switch strata while it does not serve -> exit $rc" $?
[[ $($BIN status --json | python3 -I -c 'import json,sys;print(json.load(sys.stdin).get("selected",{}).get("kind"))') == custom ]]
check "the selection stays custom after the refused switch" $?
mv $T/strata.off $T/strata/s.json

# What an older claude-switch left: managed env, the key helper and the console-credit server.
print -r -- '{"env":{"MYPRESERVED":"alive","ANTHROPIC_BASE_URL":"'$(at strata)'","ANTHROPIC_AUTH_TOKEN":"'${KEY[strata]}'","ANTHROPIC_MODEL":"leftover-model-id"},"apiKeyHelper":"\"/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch\" keychain-key"}' > $CFG/settings.json
print -r -- '{"mcpServers":{"mine":{"command":"/usr/bin/true"},"console-credit":{"type":"stdio","command":"/Applications/ClaudeAPISwitch.app/Contents/MacOS/claude-switch","args":["mcp-server"]}}}' > $CFG/.claude.json
python3 -I -c 'import json,sys
p=sys.argv[1]; d=json.load(open(p)); d["savedApiKeyHelper"]="/opt/saved-helper-value"; json.dump(d,open(p,"w"))' "$APP/config.json"
left=$(sig)
cs status
for name in "env.ANTHROPIC_BASE_URL" "env.ANTHROPIC_AUTH_TOKEN" "env.ANTHROPIC_MODEL" "settings.json apiKeyHelper" "mcpServers.console-credit" "claude mcp remove console-credit -s user" savedApiKeyHelper; do
  grep -q -F -- "$name" $T/out/$n.out; check "status names: $name" $?
done
# The notice is the lines from its first item to the first detected backend.
sed -n '/^  - settings.json/,/^  official/p' $T/out/$n.out > $T/out/notice
lines=$(grep -c . $T/out/notice)
(( lines > 5 )) && ! grep -q -F -f $T/keys.only -e leftover-model-id -e 127.0.0.1 $T/out/notice
check "the notice ($lines lines) holds no value of the items" $?
! grep -q -F -f $T/keys.only -e /opt/saved-helper-value $T/out/$n.out; check "status prints no key and no saved apiKeyHelper" $?
! grep -q MYPRESERVED $T/out/$n.out; check "status does not name the user's own env key" $?
$BIN status --json > $T/out/status.json
python3 -I -c 'import json,sys;sys.exit(len(json.load(open(sys.argv[1])).get("leftovers",[]))!=5)' $T/out/status.json
check "status --json: 5 leftovers" $?
cs switch official
grep -q -F "claude-switch status" $T/out/$n.out; check "switch official says that plain claude still uses the leftovers" $?
unchanged "both global files after status and switch official" "$left"
echo '{}' > $CFG/settings.json; echo '{}' > $CFG/.claude.json
cs status; ! grep -q "mcp remove" $T/out/$n.out; check "no leftover lines when nothing is left" $?
cs switch official; ! grep -q -F "claude-switch status" $T/out/$n.out; check "switch official adds no such line when nothing is left" $?

echo "### 4. real claude -p: which backend received POST /v1/messages"
export PATH=$REAL_PATH
cd $T/cwd
arrival() {  # arrival <kind> <label> <command...>
  local k=$1 label=$2; shift 2
  : > $T/mock.log; n=$((n+1))
  "$@" < /dev/null > $T/out/$n.out 2> $T/out/$n.err; rc=$?
  local got=$(grep ' POST /v1/messages' $T/mock.log | awk '{print $1" "$4" "$5}' | sort | uniq -c | sed 's/^ *//')
  [[ $rc == 0 && -n $got && -z $(grep ' POST /v1/messages' $T/mock.log | grep -v "^$k .*=$k-key") ]]
  check "$label -> exit $rc, received: ${got:-none}" $?
}
for k in console lmstudio strata custom omlx; do
  cs profile $k
  arrival $k "claude --settings <$k profile> -p" claude --settings "$APP/profiles/claude/$k.json" -p "say hi"
  cs switch $k --no-autostart
  arrival $k "switch $k; claude-switch run -- -p" $BIN run -- -p "say hi"
done
# Hybrid talks to the official API, and this folder has no login: the exit code is claude's own.
# The init event names the MCP servers claude started before that.
cs switch hybrid; n=$((n+1))
$BIN run -- -p "say hi" --output-format stream-json --verbose < /dev/null > $T/out/$n.out 2> $T/out/$n.err; rc=$?
state=$(python3 -I -c 'import json,sys
for line in open(sys.argv[1]):
    e=json.loads(line)
    if e.get("subtype")=="init": print(*(s["name"]+"="+s["status"] for s in e["mcp_servers"]))' $T/out/$n.out)
[[ $state == *console-credit=(connected|pending)* ]]; check "switch hybrid; claude-switch run -- -p (exit $rc, no login): mcp_servers ${state:-none}" $?

! cat $T/out/*.(out|err) | grep -q -F -f $T/keys.only; check "no test key in any output" $?
echo "FAIL rows: $fails"
exit $fails
