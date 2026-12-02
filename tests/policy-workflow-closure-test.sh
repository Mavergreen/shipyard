#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- local reusable models are frozen transitively; cycles, malformed callees and missing remote producer contracts never disappear.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-closure.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
mkdir -p "$r/.github/workflows"
printf 'on: [push, workflow_call]\njobs:\n  ci:\n    uses: ./.github/workflows/lib.yml\n' > "$r/.github/workflows/ci.yml"
printf 'on: workflow_call\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps: [{run: "true"}]\n' > "$r/.github/workflows/lib.yml"
git -C "$r" add .
S=$here/scripts/policy/workflow/model.sh
run() {
 want=$1;name=$2
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 rc=0;sh "$S" closure --root "$r" --snapshot "$w/$name.snapshot" --entry .github/workflows/ci.yml --out "$w/$name" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
}
run 0 local
awk -F '\t' '$1=="workflow" {n++} $1=="call" && $4=="local" {called=1} $1=="end" {end=1} END {exit !(n==2 && called && end)}' "$w/local/manifest.tsv"
run 0 repeated
cmp -s "$w/local/manifest.tsv" "$w/repeated/manifest.tsv" || { echo 'FAIL: unchanged local closure is nondeterministic';exit 1; }
printf 'on: workflow_call\njobs:\n  back:\n    uses: ./.github/workflows/ci.yml\n' > "$r/.github/workflows/lib.yml"
run 2 cycle
[ ! -e "$w/cycle" ] || { echo 'FAIL: cyclic closure published';exit 1; }
printf 'on: push\njobs:\n  test:\n    runs-on: ubuntu-latest\n' > "$r/.github/workflows/lib.yml"
run 2 not-reusable
[ ! -e "$w/not-reusable" ] || exit 1
printf 'on:\n  workflow_call: false\njobs:\n  test:\n    runs-on: ubuntu-latest\n' > "$r/.github/workflows/lib.yml"
run 2 invalid-call-declaration
[ ! -e "$w/invalid-call-declaration" ] || { echo 'FAIL: invalid workflow_call was accepted';exit 1; }
printf 'on: workflow_call\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps: [{run: "true"}]\n' > "$r/.github/workflows/lib.yml"
printf 'on: push\njobs:\n  ci:\n    uses: ./.github/workflows/lib.yml\n    steps: [{run: "true"}]\n' > "$r/.github/workflows/ci.yml"
run 2 invalid-caller-shape
[ ! -e "$w/invalid-caller-shape" ] || { echo 'FAIL: reusable caller also accepted executable steps';exit 1; }
printf 'on: push\njobs:\n  ci:\n    uses: Mavergreen/shipyard/.github/workflows/linux-host.yml@v1\n' > "$r/.github/workflows/ci.yml"
run 2 unbound-remote
awk -F '\t' '$1=="gap" && $4=="remote-producer-contract" {gap=1} $1=="end" {end=1} END {exit !(gap && end)}' "$w/unbound-remote/manifest.tsv"
printf 'PASS: policy-workflow-closure\n'
