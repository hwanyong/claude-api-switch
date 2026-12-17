#!/bin/zsh
# Card k47 run: every subcommand with one normal call and three usage errors (unknown flag, valued
# flag without its value, unknown kind), on two claude-switch binaries side by side.
# usage: zsh tests/probe_cli_args.sh <before binary> <after binary> <empty work folder>
# Each binary gets its own folder tree under the work folder (CLAUDE_CONFIG_DIR, AppSupport,
# Keychain stand-in file, Strata instances, oMLX, Codex, CFFIXED_USER_HOME), so no real file and no
# Keychain item is read or written. One tests/mock_strata_models.py serves as Strata for both; the
# Console base is a port nothing listens on. Output: one table row per call and binary
# (exit code, first stdout line, first stderr line), then the stdout diff of the normal calls with
# the work folder and the port replaced. Rows marked `json` check that stdout parses as JSON.
B1=$1 B2=$2 T=$3
REPO=${0:A:h:h}
[[ -x $B1 && -x $B2 && -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <before> <after> <empty work folder>" >&2; exit 2; }
mkdir -p $T; T=${T:A}
for v in ${(k)parameters[(I)ANTHROPIC_*|CLAUDE*]}; do unset $v; done
free_port() { python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])'; }
P=$(free_port) DEAD=$(free_port)
python3 -I $REPO/tests/mock_strata_models.py $P 0 $T/mock.log 2>>$T/mock.err & MOCK=$!
trap "kill $MOCK" EXIT
python3 -I $REPO/tests/wait_port.py $P || exit 1

# The calls: name, json (1 when stdout must parse), arguments. `NORMAL` rows are diffed.
typeset -a ROWS
row() { ROWS+=("$1"$'\t'"$2"$'\t'"${(j:\x1f:)@[3,-1]}"); }
row "help" 0 help
row "status" 0 status
row "status --json" 1 status --json
row "status unknown flag --json" 1 status --bogus --json
row "list" 0 list
row "list unknown flag" 0 list --bogus
row "switch strata" 0 switch strata --no-autostart
row "switch unknown flag" 0 switch strata --bogus
row "switch --model without value" 0 switch strata --model
row "switch --model followed by a flag" 0 switch strata --model --no-autostart
row "switch --model=--x" 0 switch strata --no-autostart --model=--x
row "switch --model -1" 0 switch strata --no-autostart --model -1
row "switch unknown kind" 0 switch nosuch
row "switch kind unknown" 0 switch unknown
row "run strata -- --version" 0 run strata -- --version
row "run unknown flag" 0 run strata --bogus
row "run unknown kind" 0 run nosuch
row "models strata" 0 models strata
row "models unknown flag" 0 models strata --bogus
row "models unknown kind" 0 models nosuch
row "models official" 0 models official
row "check strata" 0 check strata
row "check unknown flag" 0 check strata --bogus
row "check unknown kind" 0 check nosuch
row "profile strata" 0 profile strata
row "profile unknown flag" 0 profile strata --bogus
row "profile --model without value" 0 profile strata --model
row "profile --model followed by a flag" 0 profile strata --model --statusline
row "profile unknown kind" 0 profile nosuch
row "profile --tool value not a flag" 0 profile strata --tool --model
row "policy" 0 policy
row "policy strata --json" 1 policy strata --json
row "policy unknown flag --json" 1 policy strata --bogus --json
row "policy --window without value --json" 1 policy strata --json --window
row "policy unknown kind --json" 1 policy nosuch --json
row "ask -l" 0 ask -l
row "ask unknown flag --json" 1 ask --bogus --json
row "ask -s without value --json" 1 ask --json -s
row "ask -s followed by --json" 1 ask -s --json
row "sessions --json" 1 sessions --json
row "sessions unknown flag --json" 1 sessions --bogus --json
row "sessions --limit without value --json" 1 sessions --json --limit
row "sessions --limit not a number --json" 1 sessions --limit x --json
row "install-cli" 0 install-cli --dir @T@/bin
row "install-cli unknown flag" 0 install-cli --bogus
row "install-cli --dir without value" 0 install-cli --dir
row "console show (none)" 0 console show
row "console set --key" 0 console set --key k47-console-test
row "console set unknown flag" 0 console set --bogus
row "console set --model without value" 0 console set --model
row "console unknown subcommand" 0 console nosuch
row "console clear" 0 console clear
row "custom set" 0 custom set --base http://127.0.0.1:@P@ --title mock
row "custom show" 0 custom show
row "custom set unknown flag" 0 custom set --bogus
row "custom set --base without value" 0 custom set --base
row "custom clear" 0 custom clear
row "lmstudio token set" 0 lmstudio token set --token k47-lms-test
row "lmstudio token show" 0 lmstudio token show
row "lmstudio token set unknown flag" 0 lmstudio token set --bogus
row "lmstudio token set --token without value" 0 lmstudio token set --token
row "lmstudio token clear" 0 lmstudio token clear
row "local status --json" 1 local status --json
row "local status unknown flag --json" 1 local status --bogus --json
row "local status --kind without value --json" 1 local status --json --kind
row "local status unknown kind --json" 1 local status --kind nosuch --json
row "local status --kind followed by --json" 1 local status --kind --json
row "local command strata json" 1 local command strata --format json
row "local command unknown flag json" 1 local command strata --format json --bogus
row "local command --model without value json" 1 local command strata --format json --model
row "local command unknown kind json" 1 local command nosuch --format json
row "local run strata -- --version" 0 local run strata -- --version
row "local run unknown flag" 0 local run strata --bogus
row "local run unknown kind" 0 local run nosuch
row "local check strata --json" 1 local check strata --json
row "local check unknown flag --json" 1 local check strata --bogus --json
row "local check --timeout without value --json" 1 local check strata --json --timeout
row "local check unknown kind --json" 1 local check nosuch --json
row "local unknown subcommand --json" 1 local nosuch --json
row "watch --json" 1 watch --json
row "watch unknown flag --json" 1 watch --bogus --json
row "watch --minutes without value --json" 1 watch --json --minutes
row "statusline" 0 statusline
row "keychain-key (none)" 0 keychain-key
row "backend-key strata --for" 0 backend-key strata --for http://127.0.0.1:@P@
row "backend-key unknown flag" 0 backend-key strata --bogus
row "backend-key --for without value" 0 backend-key strata --for
row "backend-key unknown kind" 0 backend-key nosuch --for http://127.0.0.1:@P@
row "mcp-server unknown flag" 0 mcp-server --bogus
row "unknown command" 0 nosuchcommand

setup() {  # setup <label>: a folder tree and a Strata instance file naming the mock
  local D=$T/$1
  mkdir -p $D/claude "$D/app" $D/strata $D/omlx $D/codex $D/home $D/out $D/cwd
  print -r -- '{"host":"127.0.0.1","port":'$P',"api_key":"k47-strata-test","model_name":"mock-model"}' > $D/strata/p.json
}
call() {  # call <label> <binary> <index> <args...>: one call in that label's tree; prints exit code
  local L=$1 BIN=$2 n=$3; shift 3
  local D=$T/$L
  ( cd $D/cwd && CLAUDE_CONFIG_DIR=$D/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$D/app CLAUDE_SWITCH_STRATA_INSTANCES=$D/strata \
    CLAUDE_SWITCH_OMLX_HOME=$D/omlx CODEX_HOME=$D/codex CLAUDE_SWITCH_KEYCHAIN_FILE=$D/kc CFFIXED_USER_HOME=$D/home \
    CLAUDE_SWITCH_CONSOLE_BASE=http://127.0.0.1:$DEAD CLAUDE_SWITCH_BIN_DIR=$D/bin \
    $BIN "$@" < /dev/null > $D/out/$n.out 2> $D/out/$n.err )
  echo $?
}
first() { head -1 $1 | cut -c1-90 | sed "s#$T/[ab]#<T>#g; s#$P#<P>#g; s#|#/#g"; }

setup a; setup b
cp $B1 $T/a/claude-switch; cp $B2 $T/b/claude-switch
echo "| call | before exit | before stdout | before stderr | after exit | after stdout | after stderr | after stdout JSON |"
echo "|---|---|---|---|---|---|---|---|"
n=0
for r in $ROWS; do
  n=$((n+1))
  local name=${r%%$'\t'*} rest=${r#*$'\t'}
  local json=${rest%%$'\t'*} argstr=${rest#*$'\t'}
  local -a cells=()
  for L in a b; do
    local -a args=("${(@s:\x1f:)argstr}")
    args=("${(@)args//@T@/$T/$L}"); args=("${(@)args//@P@/$P}")
    local rc=$(call $L $T/$L/claude-switch $n "${args[@]}")
    cells+=("$rc" "\`$(first $T/$L/out/$n.out)\`" "\`$(first $T/$L/out/$n.err)\`")
  done
  local parse=-
  if [[ $json == 1 ]]; then
    python3 -I -m json.tool < $T/b/out/$n.out > /dev/null 2>&1 && parse=parses || parse="NOT JSON"
  fi
  echo "| $name | ${(j: | :)cells} | $parse |"
  print -r -- "$name" > $T/a/out/$n.name
done

echo
echo "stdout diff of every call (work folder, port, time stamps and elapsed_ms replaced):"
for i in $(seq 1 $n); do
  for L in a b; do
    # JSONSerialization without .sortedKeys writes keys in a different order in each process.
    python3 -I -c 'import json,sys
t=open(sys.argv[1]).read()
try: print(json.dumps(json.loads(t), sort_keys=True, indent=1, ensure_ascii=False))
except ValueError: sys.stdout.write(t)' $T/$L/out/$i.out |
      sed "s#$T/$L#<T>#g; s#$P#<P>#g; s#\"generated_at\": \"[^\"]*\"#\"generated_at\": <time>#; s#\"elapsed_ms\": [0-9]*#\"elapsed_ms\": <ms>#" > $T/$L/out/$i.norm
  done
  if ! cmp -s $T/a/out/$i.norm $T/b/out/$i.norm; then
    echo "--- differs: $(cat $T/a/out/$i.name)"
    diff $T/a/out/$i.norm $T/b/out/$i.norm | head -8
  fi
done
exit 0
