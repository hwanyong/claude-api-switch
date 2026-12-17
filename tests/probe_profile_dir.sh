#!/bin/zsh
# Card k31 run: claude-switch writes session profiles under <AppSupport>/profiles/claude and never
# touches $CLAUDE_CONFIG_DIR/profiles, with an <AppSupport> path that holds a space.
# usage: zsh tests/probe_profile_dir.sh <claude-switch binary> <label> <empty work folder>
# One mock (tests/mock_cred_origin.py) on 127.0.0.1 stands for Strata, oMLX and the Console API.
# Every claude-switch and Claude Code folder is under the work folder. Prints only file names,
# sha256 values, exit codes and counts; the keys are random per run and stay in <work folder>/keys.tsv.
SRC=$1 LABEL=$2 T=$3
REPO=${0:A:h:h}
[[ -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder>" >&2; exit 2; }
APP="$T/app support"
mkdir -p $T/claude/profiles "$APP" $T/omlx $T/codex $T/strata $T/out "$T/bin dir"
# The binary runs from a folder with a space too: apiKeyHelper and statusLine name it.
BIN="$T/bin dir/claude-switch"
cp $SRC "$BIN"
PA=$(python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
A=http://127.0.0.1:$PA
rnd() { python3 -I -c 'import secrets;print(secrets.token_hex(12))'; }
KS=k31-KS-$(rnd) KO=k31-KO-$(rnd) KC=sk-ant-api03-k31-$(rnd)
printf 'KS\t%s\nKO\t%s\nKC\t%s\n' $KS $KO $KC > $T/keys.tsv
cut -f2 $T/keys.tsv > $T/keys.only
print -r -- '{"ClaudeAPISwitch.console":"'$KC'"}' > $T/kc
python3 -I $REPO/tests/mock_cred_origin.py $PA A $T/keys.tsv $T/mock.log & MA=$!
trap "kill $MA 2>/dev/null" EXIT
python3 -I $REPO/tests/wait_port.py $PA || exit 1
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR="$APP" CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_SWITCH_CONSOLE_BASE=$A CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
unset CLAUDECODE

# The user's files in the old folder: content that no claude-switch writes.
print -r -- '{"_kept_by_user":"strata"}' > $T/claude/profiles/strata.json
print -r -- '{"_kept_by_user":"console"}' > $T/claude/profiles/console.json
sums() { (cd $T/claude/profiles && shasum -a 256 strata.json console.json) }
sums > $T/sha.before
print -r -- '{"host":"127.0.0.1","port":'$PA',"api_key":"'$KS'","model_name":"mock-model"}' > $T/strata/s.json
print -r -- '{"server":{"port":'$PA'},"auth":{"api_key":"'$KO'"},"claude_code":{"opus_model":"Qwen4-35B-A3B-oQ8e-mtp","sonnet_model":"Qwen4-35B-A3B-oQ4e-mtp","haiku_model":"Qwen4-35B-A3B-oQ4e-mtp"}}' > $T/omlx/settings.json

n=0
cs() { n=$((n+1)); "$BIN" "$@" > $T/out/$n.cs.out 2> $T/out/$n.cs.err; local rc=$?; echo "  claude-switch $* -> exit $rc"; return $rc; }
# run <tag> <sh line>: one line exactly as printed, with a prompt appended.
run() { n=$((n+1)); (cd $T && timeout 90 sh -c "$2 -p 'say hi'" < /dev/null > $T/out/$n.run.out 2> $T/out/$n.run.err)
  echo "  sh -c <$1> -p -> exit $?, stdout: $(head -c 60 $T/out/$n.run.out | tr '\n' ' ')"; }

echo "## $LABEL  (mock $A, AppSupport: $APP)"
cs profile strata
cs profile omlx; OMLX_LINE=$(sed -n 2p $T/out/$n.cs.out)
cs local command strata; STRATA_LINE=$(cat $T/out/$n.cs.out)
cs local command omlx --tool claude; OMLX_SHELL=$(cat $T/out/$n.cs.out)
n=$((n+1)); (cd $T && timeout 90 "$BIN" ask "say hi" < /dev/null > $T/out/$n.ask.out 2> $T/out/$n.ask.err)
echo "  claude-switch ask -> exit $?, stdout: $(head -c 60 $T/out/$n.ask.out | tr '\n' ' ')"

echo "### printed lines"
echo "  profile omlx line 2: ${OMLX_LINE//$APP/<AppSupport>}"
echo "  local command omlx: ${OMLX_SHELL//$APP/<AppSupport>}"
run "profile omlx" "$OMLX_LINE"
run "local command strata" "$STRATA_LINE"
run "local command omlx --tool claude" "$OMLX_SHELL"
n=$((n+1)); SL=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["statusLine"]["command"])' "$APP/profiles/claude/omlx.json")
print -r -- '{"session_id":"k31","model":{"id":"Qwen4-35B-A3B-oQ8e-mtp"}}' | sh -c "$SL" > $T/out/$n.sl.out 2> $T/out/$n.sl.err
echo "  statusLine of omlx.json -> exit $?, stdout: $(head -c 60 $T/out/$n.sl.out)"

echo "### files"
sums > $T/sha.after
if cmp -s $T/sha.before $T/sha.after; then echo "  old folder sha256: unchanged"; else echo "  old folder sha256: CHANGED"; diff $T/sha.before $T/sha.after | sed 's/^/    /'; fi
echo "  old folder files: $(ls $T/claude/profiles | tr '\n' ' ')"
echo "  <AppSupport>/profiles/claude: $(ls "$APP/profiles/claude" 2>/dev/null | tr '\n' ' ')"
echo "  modes: $(stat -f '%Sp %N' "$APP"/profiles/claude/*(N) 2>/dev/null | sed "s|$APP|<AppSupport>|g" | tr '\n' ' ')"

echo "### test keys in outputs, profiles, mock log (grep -c -F -f)"
files=($T/out/* $T/claude/profiles/* "$APP"/profiles/claude/*(N) $T/mock.log)
echo "  files: ${#files}, lines with a key: $(cat $files | grep -c -F -f $T/keys.only)"
