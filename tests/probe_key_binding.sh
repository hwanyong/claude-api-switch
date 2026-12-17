#!/bin/zsh
# Card k30 run: which key reaches which address, with two mocks (tests/mock_cred_origin.py) on
# 127.0.0.1 and a real `claude -p` per session.
# usage: zsh tests/probe_key_binding.sh <claude-switch binary> <label> <empty work folder>
# Every claude-switch and Claude Code folder is under the work folder. Prints only key names,
# exit codes and byte counts; the keys are random per run and stay in <work folder>/keys.tsv and
# the files claude-switch reads them from. The last block counts them in every output, profile and
# mock log with grep -c -F -f.
BIN=$1 LABEL=$2 T=$3
REPO=${0:A:h:h}
[[ -n $T && ( ! -e $T || -z "$(ls -A $T)" ) ]] || { echo "usage: $0 <binary> <label> <empty work folder>" >&2; exit 2; }
mkdir -p $T/claude $T/app $T/omlx $T/codex $T/strata $T/out
read PA PB <<< "$(python3 -I -c 'import socket
s=[socket.socket() for _ in range(2)]
[x.bind(("127.0.0.1",0)) for x in s]
p=sorted(x.getsockname()[1] for x in s); print(*p)')"
A=http://127.0.0.1:$PA B=http://127.0.0.1:$PB
rnd() { python3 -I -c 'import secrets;print(secrets.token_hex(12))'; }
TA=k30-TA-$(rnd) TB=k30-TB-$(rnd) K1=k30-K1-$(rnd) K2=k30-K2-$(rnd) KO=k30-KO-$(rnd)
printf 'TA\t%s\nTB\t%s\nK1\t%s\nK2\t%s\nKO\t%s\n' $TA $TB $K1 $K2 $KO > $T/keys.tsv
cut -f2 $T/keys.tsv > $T/keys.only
print -r -- '{"ClaudeAPISwitch.console":"kc-unused"}' > $T/kc
python3 -I $REPO/tests/mock_cred_origin.py $PA A $T/keys.tsv $T/mock.log & MA=$!
python3 -I $REPO/tests/mock_cred_origin.py $PB B $T/keys.tsv $T/mock.log & MB=$!
trap "kill $MA $MB 2>/dev/null" EXIT
python3 -I $REPO/tests/wait_port.py $PA $PB || exit 1
export CLAUDE_CONFIG_DIR=$T/claude CLAUDE_SWITCH_APPSUPPORT_DIR=$T/app CLAUDE_SWITCH_OMLX_HOME=$T/omlx \
  CODEX_HOME=$T/codex CLAUDE_SWITCH_STRATA_INSTANCES=$T/strata CLAUDE_SWITCH_KEYCHAIN_FILE=$T/kc \
  CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 DISABLE_AUTOUPDATER=1
n=0
cs() { n=$((n+1)); $BIN "$@" > $T/out/$n.cs.out 2> $T/out/$n.cs.err; local rc=$?; local -a shown=(); local prev=""; for a in "$@"; do [[ $prev == --token ]] && shown+=("<key>") || shown+=("$a"); prev=$a; done
  echo "  claude-switch ${shown[*]} -> exit $rc"; return $rc; }
# Names of the credentials each mock received since the mark, by server and header, for /v1/messages.
mark() { : > $T/mock.log; }
seen() { grep ' POST /v1/messages' $T/mock.log | awk '{print $1": "$4" "$5}' | sort | uniq -c | sed 's/^/    /'; [[ -s $T/mock.log ]] || echo "    (no request)"; }
session() {  # session <profile> <tag>
  n=$((n+1)); mark
  (cd $T && timeout 90 claude --settings $1 -p "say hi" < /dev/null > $T/out/$n.claude.out 2> $T/out/$n.claude.err)
  local rc=$?
  echo "  claude -p ($2) -> exit $rc, stdout: $(head -c 80 $T/out/$n.claude.out | tr '\n' ' ')"
  seen
}
helper() {  # helper <profile json> : run its apiKeyHelper with sh, stdout kept only as a byte count
  n=$((n+1)); local h=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["apiKeyHelper"])' $1)
  sh -c "$h" > $T/out/$n.helper.secret 2> $T/out/$n.helper.err; local rc=$?
  local which=$(grep -x -F -f $T/keys.only $T/out/$n.helper.secret | while read k; do grep -F -- "$k" $T/keys.tsv | cut -f1; done)
  echo "  apiKeyHelper -> exit $rc, stdout $(wc -c < $T/out/$n.helper.secret | tr -d ' ') bytes (key: ${which:-none}), stderr: $(cat $T/out/$n.helper.err)"
  rm -f $T/out/$n.helper.secret
}
shape() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["apiKeyHelper"].replace(sys.argv[2],"<bin>"))' $1 $BIN; }

echo "## $LABEL  (A=$A, B=$B)"
echo "### custom"
cs custom set --base $A --token $TA --model mock-model
cs profile custom
cp $T/app/profiles/claude/custom.json $T/custom-A.json
echo "  profile apiKeyHelper: $(shape $T/custom-A.json)"
cs custom set --base $B --token $TB --model mock-model
helper $T/custom-A.json
session $T/custom-A.json "base A profile after custom set B"
cs profile custom
cp $T/app/profiles/claude/custom.json $T/custom-B.json
session $T/custom-B.json "profile written again (base B)"

echo "### strata"
print -r -- '{"host":"127.0.0.1","port":'$PB',"api_key":"'$K2'","model_name":"mock-model"}' > $T/strata/p2.json
cs profile strata
cp $T/app/profiles/claude/strata.json $T/strata-P2.json
echo "  profile base: $(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["env"]["ANTHROPIC_BASE_URL"])' $T/strata-P2.json)"
print -r -- '{"host":"127.0.0.1","port":'$PA',"api_key":"'$K1'","model_name":"mock-model"}' > $T/strata/p1.json
helper $T/strata-P2.json
session $T/strata-P2.json "P2 profile, instance files P1 and P2"
rm $T/strata/p2.json
helper $T/strata-P2.json
session $T/strata-P2.json "P2 profile, P2 instance file removed"

echo "### omlx"
print -r -- '{"server":{"port":'$PA'},"auth":{"api_key":"'$KO'"},"claude_code":{"opus_model":"Qwen4-35B-A3B-oQ8e-mtp","sonnet_model":"Qwen4-35B-A3B-oQ4e-mtp","haiku_model":"Qwen4-35B-A3B-oQ4e-mtp"},"integrations":{"codex_model":"Qwen4-35B-A3B-oQ8e-mtp"}}' > $T/omlx/settings.json
cs profile omlx
cp $T/app/profiles/claude/omlx.json $T/omlx-A.json
echo "  profile apiKeyHelper: $(shape $T/omlx-A.json)"
helper $T/omlx-A.json
cs profile omlx --tool codex && echo "  codex auth: $(grep -E '^(command|args|base_url)' $T/codex/ccswitch-omlx.config.toml | sed "s|$BIN|<bin>|")"
cs local command omlx --tool codex --format json && echo "  secret.helper: $(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["secret"]["helper"])' $T/out/$n.cs.out | sed "s|$BIN|<bin>|")"
cs local command custom --format json && echo "  custom secret.helper: $(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["secret"]["helper"])' $T/out/$n.cs.out | sed "s|$BIN|<bin>|")"
python3 -I - $T/omlx/settings.json $PB <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); d["server"]["port"] = int(sys.argv[2]); json.dump(d, open(sys.argv[1], "w"))
EOF
echo "  oMLX settings.json port -> B"
helper $T/omlx-A.json

echo "### old-form helper"
for k in custom strata omlx; do
  n=$((n+1)); $BIN backend-key $k > $T/out/$n.old.secret 2> $T/out/$n.old.err; rc=$?
  echo "  backend-key $k -> exit $rc, stdout $(wc -c < $T/out/$n.old.secret | tr -d ' ') bytes, stderr: $(cat $T/out/$n.old.err)"
  rm -f $T/out/$n.old.secret
done

echo "### test keys in outputs, profiles, mock log (grep -c -F -f)"
for f in $T/out/* $T/app/profiles/claude/*.json $T/*.json $T/codex/*.toml $T/mock.log; do
  c=$(grep -c -F -f $T/keys.only $f); [[ $c != 0 ]] && echo "  $f: $c"
done
echo "  total files: $(ls $T/out/* $T/app/profiles/claude/*.json $T/*.json $T/codex/*.toml $T/mock.log 2>/dev/null | wc -l | tr -d ' '), lines with a key: $(cat $T/out/* $T/app/profiles/claude/*.json $T/*.json $T/codex/*.toml $T/mock.log 2>/dev/null | grep -c -F -f $T/keys.only)"
