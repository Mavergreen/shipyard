#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- a registered producer contract binds every dependency's bytes; a familiar action URL or script name is insufficient.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/trusted-producer.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
files='.github/actions/required-gate/action.yml scripts/required-gate.sh scripts/policy/required-gate-library.awk scripts/policy/required-gate-runtime.awk scripts/policy/structured/read.sh scripts/policy/structured/json-library.awk scripts/policy/structured/json.awk scripts/policy/structured/validate.awk scripts/policy/format.sh'
# spec: scripts/policy/workflow/producer.sh -- a missing registered dependency is a failed setup, never an empty successful check.
for path in $files;do
 mkdir -p "$r/$(dirname "$path")"
 if [ -f "$here/$path" ];then cp "$here/$path" "$r/$path";fi
done
run() {
 want=$1;name=$2;contract=${3:-required-gate/v1}
 if [ "${stage:-yes}" = yes ];then git -C "$r" add .;fi
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 rc=0;sh "$here/scripts/policy/workflow/model.sh" producer --root "$r" --snapshot "$w/$name.snapshot" --contract "$contract" --out "$w/$name.producer" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/err";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.producer" ];else grep '^end' "$w/$name.producer" >/dev/null;fi
}
run 0 exact-registered-source
awk -F '\t' '$1=="source" {n++} $1=="identity" && $2=="contract" && $3=="required-gate/v1" {id=1} END{exit !(n==9 && id)}' "$w/exact-registered-source.producer"
cp "$r/scripts/required-gate.sh" "$w/gate"
PRODUCER_EXECUTION_MARKER=$w/executed;export PRODUCER_EXECUTION_MARKER
printf '#!/bin/sh\ntouch "$PRODUCER_EXECUTION_MARKER"\nexit 0\n' > "$r/scripts/required-gate.sh"
run 2 same-name-malicious-helper
[ ! -e "$w/executed" ]
cp "$w/gate" "$r/scripts/required-gate.sh"
cp "$r/scripts/policy/structured/json-library.awk" "$w/json-library"
printf '\n' >> "$r/scripts/policy/structured/json-library.awk"
run 2 changed-transitive-dependency
cp "$w/json-library" "$r/scripts/policy/structured/json-library.awk"
rm "$r/scripts/policy/structured/json.awk"
run 2 missing-transitive-dependency
cp "$here/scripts/policy/structured/json.awk" "$r/scripts/policy/structured/json.awk"
run 2 unknown-contract required-gate/future
run 0 restored
mv "$r/.github/actions/required-gate" "$r/moved-gate"
ln -s ../../moved-gate "$r/.github/actions/required-gate"
stage=no
run 2 linked-action-ancestry
printf 'PASS: policy-trusted-producer\n'
