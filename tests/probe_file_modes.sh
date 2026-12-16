#!/bin/zsh
# Card k33 run: with umask 022, every file claude-switch writes under <AppSupport> is 0600 (folders
# <AppSupport> and backups 0700), 0644 files of an earlier build included, and another tool's
# settings.json / .claude.json keep the mode they had.
# usage: zsh tests/probe_file_modes.sh <claude-switch binary> <label> <empty work folder>
# One mock (tests/mock_cred_origin.py) on 127.0.0.1 stands for the custom endpoint and the Console
# API. Every claude-switch and Claude Code folder is under the work folder. Prints only file names,
# modes, exit codes and counts; the keys are random per run and stay in the work folder.
SRC=$1 LABEL=$2 T=$3
REPO=${0:A:h:h}
[[ -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder>" >&2; exit 2; }
umask 022
APP="$T/app support"
CFG=$T/claude
mkdir -p $CFG "$APP/backups/mcp" $T/omlx $T/codex $T/strata $T/out
BIN=$T/claude-switch
cp $SRC $BIN
PA=$(python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
A=http://127.0.0.1:$PA
rnd() { python3 -I -c 'import secrets;print(secrets.token_hex(12))'; }
KT=k33-KT-$(rnd) KS=k33-KS-$(rnd) KC=sk-ant-api03-k33-$(rnd)
printf 'KT\t%s\nKS\t%s\nKC\t%s\n' $KT $KS $KC > $T/keys.tsv
cut -f2 $T/keys.tsv > $T/keys.only
print -r -- $KC > $T/kc
python3 -I $REPO/tests/mock_cred_origin.py $PA A $T/keys.tsv $T/mock.log & MA=$!
trap "kill $MA 2>/dev/null" EXIT
sleep 1
export CLAUDE_CONFIG_DIR=$CFG CLAUDE_SWITCH_APPSUPPORT_DIR="$APP" CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_SWITCH_CONSOLE_BASE=$A

# What an earlier build left behind, and the two files of Claude Code, all 0644.
print -r -- '{}' > "$APP/config.json"
print -r -- '{}' > "$APP/backups/x.json"
print -r -- '{}' > "$APP/backups/mcp/x.bak"
print -r -- '{}' > "$APP/switch.jsonl"
print -r -- '{"env":{"ANTHROPIC_AUTH_TOKEN":"'$KS'","MYPRESERVED":"alive"}}' > $CFG/settings.json
print -r -- '{"mcpServers":{}}' > $CFG/.claude.json
print -r -- 'x' > $T/outside
ln -s $T/outside "$APP/backups/link.json"

modes() {
  (cd $T && for f in "app support" "app support"/**/*(ND) claude/settings.json claude/.claude.json outside; do
    [[ -L $f ]] && continue
    stat -f '%Lp %N' "$f"
  done) | sed 's/^/    /; s/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}-[0-9]\{6\}/<time>/'
}
holders() {
  echo "  files under <work folder> holding a test key (mode):"
  (cd $T && grep -l -F -f keys.only "app support"/**/*(N.) claude/*(ND.) | while read -r f; do stat -f '%Lp %N' "$f"; done) \
    | sed 's/^/    /; s/[0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}-[0-9]\{6\}/<time>/'
}
n=0
cs() { n=$((n+1)); $BIN "$@" > $T/out/$n.out 2> $T/out/$n.err; echo "  claude-switch ${${*//$KT/<token>}//$A/<mock>} -> exit $?"; }

echo "## $LABEL  (umask $(umask), mock $A)"
echo "  before:"; modes
cs custom set --base $A --token $KT
cs switch custom
cs switch official
echo "  after custom set, switch custom, switch official:"; modes
holders

cs switch hybrid
cs profile custom
cs switch official
cs restore latest
echo "  after switch hybrid, profile custom, switch official, restore latest:"; modes

chmod 600 $CFG/settings.json $CFG/.claude.json
cs switch hybrid
cs switch custom
cs switch official
cs restore latest
echo "  settings.json and .claude.json set to 600, then hybrid, custom, official, restore:"
(cd $T && stat -f '    %Lp %N' claude/settings.json claude/.claude.json)

rm -f $CFG/settings.json
cs switch custom
echo "  settings.json removed, then switch custom:"
(cd $T && stat -f '    %Lp %N' claude/settings.json)

echo "  leftover temp files: $(print -rl -- $T/**/*.ccswitch.*(ND) | grep -v '\.ccswitch\.lock$' | grep -c .)"
echo "  lines with a test key in stdout/stderr, switch.jsonl, watch.json: $(cat $T/out/* "$APP"/switch.jsonl "$APP"/watch.json(N) | grep -c -F -f $T/keys.only)"
holders
