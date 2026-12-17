#!/bin/zsh
# Card k46 run: the custom endpoint key and the LM Studio token are kept only in the Keychain.
# usage: zsh tests/probe_keychain_tokens.sh <claude-switch binary> <label> <empty work folder>
# The Keychain is the stand-in file CLAUDE_SWITCH_KEYCHAIN_FILE ($T/kc, outside <AppSupport>); every
# claude-switch, Claude Code, Strata and LM Studio folder is under the work folder, CFFIXED_USER_HOME
# moves ~/.lmstudio (a stand-in `lms` that names the mock's port). One tests/mock_cred_origin.py per
# kind logs which test key each request carried, by name. Prints names, counts and exit codes; the
# keys are random per run and stay in the work folder. Exit code = number of FAIL rows.
SRC=$1 LABEL=$2 T=$3
REPO=${0:A:h:h}
[[ -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder>" >&2; exit 2; }
mkdir -p $T; T=${T:A}
APP="$T/app support" CFG=$T/claude LMS=$T/home/.lmstudio/bin/lms
mkdir -p $CFG "$APP" $T/strata $T/omlx $T/codex $T/out $T/cwd ${LMS:h}
BIN=$T/claude-switch
cp $SRC $BIN
for v in ${(k)parameters[(I)ANTHROPIC_*|CLAUDE*]}; do unset $v; done

typeset -A PORT KEY
ports=($(python3 -I -c 'import socket
s=[socket.socket() for _ in range(2)]
[x.bind(("127.0.0.1",0)) for x in s]
print(*(x.getsockname()[1] for x in s))'))
i=0 pids=()
for k in lmstudio custom; do
  PORT[$k]=${ports[$((++i))]}
  KEY[$k]=k46-$k-$(python3 -I -c 'import secrets;print(secrets.token_hex(12))')
  printf '%s-key\t%s\n' $k ${KEY[$k]} >> $T/keys.tsv
  python3 -I $REPO/tests/mock_cred_origin.py ${PORT[$k]} $k $T/keys.tsv $T/mock.log & pids+=($!)
done
cut -f2 $T/keys.tsv > $T/keys.only
trap "kill $pids 2>/dev/null" EXIT
python3 -I $REPO/tests/wait_port.py ${(v)PORT} || exit 1
at() { print -r -- http://127.0.0.1:${PORT[$1]}; }

print -r -- "#!/bin/sh
echo 'The server is running on port ${PORT[lmstudio]}.'" > $LMS
chmod +x $LMS
export CLAUDE_CONFIG_DIR=$CFG CLAUDE_SWITCH_APPSUPPORT_DIR="$APP" CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_SWITCH_CONSOLE_BASE=http://127.0.0.1:9 CFFIXED_USER_HOME=$T/home \
  CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1

fails=0 n=0
check() {  # check <text> <status of the condition>
  if (( $2 == 0 )); then echo "PASS  $1"; else echo "FAIL  $1"; (( fails++ )); fi
}
cs() { n=$((n+1)); $BIN "$@" < /dev/null > $T/out/$n.out 2> $T/out/$n.err; rc=$?; }
# Names of the token keys config.json still holds ("none" without one).
cfgtokens() {
  python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1]))
n=[k for k in ("lmstudioToken",) if k in d] + ["custom.token" for _ in [0] if "token" in d.get("custom",{})]
print(",".join(n) or "none")' "$APP/config.json"
}
# Items of the Keychain file equal to the test keys, by name ("none" without one).
kcitems() {
  [[ -e $T/kc ]] || { echo none; return }
  python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); keys=dict(l.rstrip("\n").split("\t")[::-1] for l in open(sys.argv[2]))
print(",".join(sorted(f"{s}={keys[v]}" for s,v in d.items() if v in keys)) or "none")' $T/kc $T/keys.tsv 2>/dev/null || echo "not JSON"
}

echo "## $LABEL"
echo "### 1. an earlier config.json that holds both tokens"
print -r -- '{"lmstudioToken":"'${KEY[lmstudio]}'","custom":{"base":"'$(at custom)'","token":"'${KEY[custom]}'","model":"mock-model"}}' > "$APP/config.json"
echo "    before: config.json tokens: $(cfgtokens) · Keychain file: $(kcitems)"
cs status --json
echo "    status --json -> exit $rc, stderr $(wc -c < $T/out/$n.err | tr -d ' ') bytes"
# A $(…) in the text of `check` would run before $? is read and reset it: values go first.
held=$(cfgtokens) items=$(kcitems)
[[ $held == none ]]; check "config.json holds no token after the first command: $held" $?
[[ $items == "ClaudeAPISwitch.custom=custom-key,ClaudeAPISwitch.lmstudio=lmstudio-key" ]]
check "Keychain file holds both tokens: $items" $?
python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); sys.exit(d.get("custom",{}).get("base")!=sys.argv[2] or d["custom"].get("model")!="mock-model")' "$APP/config.json" $(at custom)
check "config.json keeps custom.base and custom.model" $?

echo "### 2. store, write profiles, run: no key under <AppSupport> or CLAUDE_CONFIG_DIR"
cs custom set --base $(at custom) --token ${KEY[custom]} --model mock-model
echo "    custom set --token -> exit $rc"
n=$((n+1)); print -r -- ${KEY[lmstudio]} | $BIN lmstudio token set --stdin > $T/out/$n.out 2> $T/out/$n.err; rc=$?
echo "    lmstudio token set --stdin -> exit $rc"
for k in lmstudio custom; do
  cs profile $k; echo "    profile $k -> exit $rc"
  cs switch $k --no-autostart; echo "    switch $k -> exit $rc"
done
files=$(grep -r -l -F -f $T/keys.only "$APP" $CFG | sed "s|$APP|<AppSupport>|;s|$CFG|<CLAUDE_CONFIG_DIR>|")
count=$(print -r -- "$files" | grep -c .)
(( count == 0 )); check "files holding a test key: $count" $?
[[ -n $files ]] && print -r -- "$files" | sed 's/^/        /'
for k in lmstudio custom; do
  python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); print(sys.argv[2], "apiKeyHelper:", (d.get("apiKeyHelper") or "\"\"").split("\" ",1)[-1],
  "· ANTHROPIC_AUTH_TOKEN:", "key" if d["env"].get("ANTHROPIC_AUTH_TOKEN") else "\"\"")' "$APP/profiles/claude/$k.json" $k | sed 's/^/    /'
done

echo "### 3. real claude: the credential the mock received (names, not values)"
cd $T/cwd
arrival() {  # arrival <kind> <label> <command...>
  local k=$1 label=$2; shift 2
  : > $T/mock.log; n=$((n+1))
  "$@" < /dev/null > $T/out/$n.out 2> $T/out/$n.err; rc=$?
  local got=$(grep ' POST /v1/messages' $T/mock.log | awk '{print $1" "$4" "$5}' | sort | uniq -c | sed 's/^ *//')
  [[ $rc == 0 && -n $got && -z $(grep ' POST /v1/messages' $T/mock.log | grep -v "^$k .*=$k-key") ]]
  check "$label -> exit $rc, received: ${got:-none}" $?
}
for k in lmstudio custom; do
  arrival $k "claude -p --settings <$k profile>" claude -p --settings "$APP/profiles/claude/$k.json" "say hi"
  arrival $k "claude-switch run $k -- -p" $BIN run $k -- -p "say hi"
done
! cat $T/out/*.(out|err) | grep -q -F -f $T/keys.only; check "no test key in any output" $?

echo "### 4. a Keychain write that fails leaves config.json as it was"
mkdir -p $T/ro
print -r -- '{"lmstudioToken":"'${KEY[lmstudio]}'","custom":{"base":"'$(at custom)'","token":"'${KEY[custom]}'"}}' > "$APP/config.json"
sum=$(shasum -a 256 < "$APP/config.json")
chmod 500 $T/ro
n=$((n+1))
CLAUDE_SWITCH_KEYCHAIN_FILE=$T/ro/kc $BIN list < /dev/null > $T/out/$n.out 2> $T/out/$n.err; rc=$?
chmod 700 $T/ro
echo "    list with an unwritable Keychain file -> exit $rc, stderr: $(sed "s|$APP|<AppSupport>|" $T/out/$n.err)"
held=$(cfgtokens)
[[ $(shasum -a 256 < "$APP/config.json") == $sum ]]; check "config.json unchanged: $held" $?
[[ -s $T/out/$n.err ]]; check "the failure is reported on stderr" $?
! grep -q -F -f $T/keys.only $T/out/$n.err; check "the report holds no key" $?
echo "### 5. lmstudio token show and clear, usage errors"
cs lmstudio token show
echo "    lmstudio token show -> exit $rc, stdout: $(cat $T/out/$n.out)"
! grep -q -F -f $T/keys.only $T/out/$n.out && ! grep -q -F -e "${KEY[lmstudio][1,4]}" -e "${KEY[lmstudio][-4,-1]}" $T/out/$n.out
check "show prints neither the token nor its first or last four characters" $?
cs lmstudio token clear
items=$(kcitems)
[[ $rc == 0 && $items != *ClaudeAPISwitch.lmstudio* ]]; check "lmstudio token clear -> exit $rc, Keychain file: $items" $?
cs lmstudio token show
said=$(cat $T/out/$n.out)
[[ $rc == 1 && $said == "lmstudio token: none" ]]; check "show after clear -> exit $rc, stdout: $said" $?
for args in "lmstudio token" "lmstudio token set" "lmstudio token show --token x" "lmstudio token set --token" "lmstudio token remove" "lmstudio" ; do
  cs ${=args}
  bytes=$(wc -c < $T/out/$n.out | tr -d ' ') said=$(head -1 $T/out/$n.err)
  [[ $rc == 64 && $bytes == 0 && -n $said ]]
  check "$args -> exit $rc, stdout $bytes bytes, stderr: $said" $?
done
echo "FAIL rows: $fails"
exit $fails
