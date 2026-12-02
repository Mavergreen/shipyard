#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- matrix expansion preserves typed axes and original-combination include/exclude semantics without executing source.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-matrix.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
printf '{}\n' > "$w/context"
run() {
 want=$1;name=$2;count=${3:-0}
 cat > "$w/workflow" <<'YAML'
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps: [{run: 'true'}]
YAML
 cat "$w/strategy" >> "$w/workflow"
 sh "$S" read "$w/workflow" --out "$w/$name.model"
 rc=0;sh "$S" matrix --model "$w/$name.model" --job build --context "$w/context" --out "$w/$name.report" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";cat "$w/error";exit 1; }
 if [ "$want" = 2 ];then [ ! -e "$w/$name.report" ];else
  awk -F '\t' -v want="$count" '$1=="tuple" {n++} $1=="end" {complete=($2==NR-2)} END{exit !(n==want && complete)}' "$w/$name.report"
 fi
}
: > "$w/strategy"
run 0 single-job 1
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        os: [linux, macos]
        arch: [x86_64, arm64]
YAML
run 0 axes 4
awk -F '\t' '$1=="scalar" {v[$2 "/" $3]=$5} END{exit !(v["0/$/os"]=="linux" && v["0/$/arch"]=="x86_64" && v["1/$/arch"]=="arm64" && v["2/$/os"]=="macos" && v["3/$/arch"]=="arm64")}' "$w/axes.report"
cat >> "$w/strategy" <<'YAML'
        include:
          - toolchain: stable
          - {arch: arm64, toolchain: preview}
          - {os: linux, package: native}
          - {os: bsd}
          - {os: bsd, arch: arm64}
YAML
run 0 include-originals 6
awk -F '\t' '$1=="scalar" {v[$2 "/" $3]=$5} END{exit !(v["0/$/toolchain"]=="stable" && v["0/$/package"]=="native" && v["1/$/toolchain"]=="preview" && v["3/$/toolchain"]=="preview" && v["4/$/os"]=="bsd" && !("4/$/arch" in v) && v["5/$/arch"]=="arm64")}' "$w/include-originals.report"
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        os: [linux, macos]
        arch: [x86_64, arm64]
        exclude: [{os: linux, arch: arm64}]
        include: [{os: linux, arch: arm64, toolchain: nightly}]
YAML
run 0 exclude-before-include 4
awk -F '\t' '$1=="scalar" {v[$2 "/" $3]=$5} END{exit !(v["3/$/os"]=="linux" && v["3/$/arch"]=="arm64" && v["3/$/toolchain"]=="nightly")}' "$w/exclude-before-include.report"
printf '    strategy:\n      matrix:\n        include: [{arch: arm64}, {arch: arm64}]\n' > "$w/strategy"
run 0 include-only-preserves-jobs 2
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        node: [{version: 18, experimental: false}]
YAML
run 0 object-axis 1
awk -F '\t' '$1=="scalar" && $2==0 && $3=="$/node/version" && $4=="number" && $5==18 {a=1} $1=="scalar" && $3=="$/node/experimental" && $4=="boolean" && $5=="false" {b=1} END{exit !(a && b)}' "$w/object-axis.report"
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        arch: [x86_64, arm64]
        exclude: [{ARCH: arm64}]
YAML
run 2 ambiguous-axis-key-case
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        node: [{version: 18}, {version: 20}]
        exclude: [{node: {VERSION: 18}}]
YAML
run 2 ambiguous-object-key-case
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        node: [{version: 18, experimental: false}, {version: 20, experimental: false}]
        exclude: [{node: {version: 18}}]
YAML
run 2 unsupported-nested-partial-match
printf '    strategy:
      matrix: {arch: [arm64]}
' > "$w/strategy"
printf '{"github":false}
' > "$w/context"
run 2 malformed-context-namespace
printf '{}
' > "$w/context"
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix: ${{ fromJSON(needs.plan.outputs.matrix) }}
YAML
run 2 missing-producer-facts
cat > "$w/context" <<'JSON'
{"needs":{"plan":{"outputs":{"matrix":"{\"arch\":[\"x86_64\",\"arm64\"]}"}}}}
JSON
run 0 typed-producer-facts 2
printf '{}\n' > "$w/context"
printf '    strategy:\n      matrix: {arch: []}\n' > "$w/strategy"
run 2 empty-axis
for n in 256 257;do
 awk -v n="$n" 'BEGIN{printf "    strategy:\n      matrix:\n        index: [";for(i=0;i<n;i++)printf "%s%d",i?",":"",i;print "]"}' > "$w/strategy"
 if [ "$n" = 256 ];then run 0 limit-256 256;else run 2 over-limit;fi
done
printf '    strategy:\n      matrix: {arch: "${{ unknownProducer() }}"}\n' > "$w/strategy"
run 2 unsupported-producer
MATRIX_TEST_MARKER=$w/executed;export MATRIX_TEST_MARKER
cat > "$w/strategy" <<'YAML'
    strategy:
      matrix:
        text: ['$(touch "$MATRIX_TEST_MARKER")']
YAML
run 0 source-is-data 1
[ ! -e "$w/executed" ]
printf 'PASS: policy-workflow-matrix\n'
