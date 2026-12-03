#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/structured/bind-source.sh -- a complete model is accepted only for the requested regular source path, exact bytes and format, including literal path escapes.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/model-binding.XXXXXX");trap 'rm -rf "$w"' EXIT
printf '{"answer":42}\n' > "$w/input"
sh "$here/scripts/policy/structured/read.sh" read-json "$w/input" --out "$w/model"
binder=$here/scripts/policy/structured/bind-source.sh
check() {
 want=$1;shift;rc=0
 sh "$binder" "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] && [ ! -s "$w/out" ] || { echo "FAIL: model binding exit $rc, want $want";cat "$w/error";exit 1; }
}
check 0 "$w/model" "$w/input" json
cp "$w/input" "$w/other"
check 2 "$w/model" "$w/other" json
printf '{"answer":43}\n' > "$w/input"
check 2 "$w/model" "$w/input" json
cp "$w/other" "$w/input"
check 2 "$w/model" "$w/input" yaml
check 2 "$w/model" "$w/input" unknown
sed '$d' "$w/model" > "$w/truncated"
check 2 "$w/truncated" "$w/input" json
ln -s "$w/input" "$w/source-link"
check 2 "$w/model" "$w/source-link" json
weird=$w/'name \t%.json'
printf '{"answer":42}\n' > "$weird"
sh "$here/scripts/policy/structured/read.sh" read-json "$weird" --out "$w/weird-model"
check 0 "$w/weird-model" "$weird" json
printf 'on: push\njobs:\n  build:\n    runs-on: ubuntu-latest\n    steps: [{run: '\'':'\''}]\n' > "$w/workflow"
sh "$here/scripts/policy/workflow/model.sh" read "$w/workflow" --out "$w/yaml-model"
check 0 "$w/yaml-model" "$w/workflow" yaml
mkdir -p "$w/fault/policy"
cp -R "$here/scripts/policy/structured" "$w/fault/policy/structured"
cp "$here/scripts/policy/format.sh" "$w/fault/policy/format.sh"
awk '/^shasum -a 256/ {print ": \"${SHIPYARD_BINDING_CRASH_FIXTURE:?intentional binding fixture expansion failure}\""} {print}' "$here/scripts/policy/structured/bind-source.sh" > "$w/fault/policy/structured/bind-source.sh"
unset SHIPYARD_BINDING_CRASH_FIXTURE
binder=$w/fault/policy/structured/bind-source.sh
check 2 "$w/model" "$w/input" json
grep -q 'intentional binding fixture expansion failure' "$w/error" || { echo 'FAIL: binding crash fixture failed for the wrong reason';exit 1; }
printf 'PASS: policy-model-binding\n'
