#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/line-bootstrap-cap.md -- root Go line controls both the upstream and workflow compiler caps.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-line-bootstrap.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/go
policy_fixture "$r"
mkdir -p "$r/.github/workflows"
config=$r/.github/renovate.json
release=$r/.github/workflows/release.yml
cat > "$w/config" <<'JSON'
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>Mavergreen/shipyard"],
  "customManagers": [{
    "customType": "regex",
    "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
    "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
    "depNameTemplate": "go-127",
    "packageNameTemplate": "go",
    "datasourceTemplate": "golang-version"
  }],
  "packageRules": [
    {"matchDepNames":["go-127"],"allowedVersions":"<1.28"},
    {"matchDepNames":["go"],"allowedVersions":"<1.28"},
    {"matchDepNames":["ripgrep"],"allowedVersions":"<99"}
  ]
}
JSON
cat > "$w/release" <<'YAML'
on:
  pull_request:
    branches: [main]
  workflow_dispatch:
concurrency:
  group: release-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}
jobs:
  conventions:
    uses: Mavergreen/shipyard/.github/workflows/family-conventions.yml@v1
  bootstrap:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/setup-go@v7
        with: {go-version: '1.27.x'}
      - run: echo 'actions/setup-go with go-version 1.999.x'
YAML
run() {
 expected=$1;reason=$2;name=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/line-bootstrap-cap.sh" line-bootstrap-cap --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
 rm "$w/snapshot"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v verdict="$expected" -v reason="$reason" '
  $1=="result" && $2=="line-bootstrap-cap" && $3==verdict && index($5,reason){found++}
  END{exit found!=1}
 ' "$w/report" || { echo "FAIL: $name expected $expected and $reason"; cat "$w/report";exit 1; }
}
run not-applicable 'Go bootstrap' no-bootstrap
printf '1.27.3\n' > "$r/UPSTREAM_VERSION"
cp "$w/config" "$config"
cp "$w/release" "$release"
run pass 'same next-line bound' canonical
sed 's/"go"],"allowedVersions":"<1.28"/"go"],"allowedVersions":"<1.29"/' "$w/config" > "$config"
run fail 'bootstrap dependency go' cap-crosses-line
sed 's/"go"],"allowedVersions"/"go"],"matchManagers":["npm"],"allowedVersions"/' "$w/config" > "$config"
run blocked 'bootstrap dependency go' selector-cannot-bind
cp "$w/config" "$config"
sed 's/1\.27\.x/1.28.0/' "$w/release" > "$release"
run fail 'setup-go' compiler-crosses-line
sed 's/1\.27\.x/1.26.99/' "$w/release" > "$release"
run pass 'same next-line bound' compatible-older-compiler
sed 's/1\.27\.x/stable/' "$w/release" > "$release"
run blocked 'setup-go' unbounded-floating-compiler
cp "$w/release" "$release"
git -C "$r" remote add origin https://github.com/Mavergreen/golang-127.git
printf '[]\n' > "$config"
run blocked 'could not be verified' known-go-nonobject
cp "$w/config" "$config"
git -C "$r" add -A
status=0
sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/check" 2>"$w/error" || status=$?
[ "$status" = 0 ] || { cat "$w/error";awk -F '\t' '$1=="result" && ($2=="line-bootstrap-cap" || $3~/^(fail|blocked)$/)' "$w/check";exit 1; }
awk -F '\t' '$1=="result" && $2=="line-bootstrap-cap" && $3=="pass"{found++} END{exit found!=1}' "$w/check"

ordinary_go_line() (
  here=$here/tests
  . "$here/lib/conventions_fixture.sh"
  product=$work/go-line
  mkrepo "$product"
  printf '1.27.4\n' > "$product/UPSTREAM_VERSION"
  git -C "$product" config remote.origin.url https://github.com/Mavergreen/golang-127.git
  cp "$w/config" "$product/.github/renovate.json"
  cat >> "$product/.github/workflows/release.yml" <<'YAML'
  bootstrap:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/setup-go@v7
        with: {go-version: '1.27.x'}
YAML
  git -C "$product" add -A
  printf 'watch\n' > "$product/NEXT-LINE-WATCH"
  (cd "$product" && sh "$S") > "$work/ordinary" 2>&1 || { cat "$work/ordinary";exit 1; }
  sed 's/"go"],"allowedVersions":"<1.28"/"go"],"allowedVersions":"<1.29"/' "$w/config" > "$product/.github/renovate.json"
  git -C "$product" add -- .github/renovate.json
  if (cd "$product" && sh "$S") > "$work/ordinary" 2>&1;then
    echo 'FAIL: the ordinary Go line gate accepted an incorrect bootstrap cap';exit 1
  fi
  grep -F 'the bootstrap dependency go must have one applicable bound <1.28' "$work/ordinary"
  cp "$w/config" "$product/.github/renovate.json"
  git -C "$product" add -A
  if (cd "$product" && sh "$S") > "$work/ordinary" 2>&1;then
    echo 'FAIL: the ordinary Go line gate accepted a tracked next-line watcher';exit 1
  fi
  grep -F 'the retired tracked next-line watch file' "$work/ordinary"
  git -C "$product" config remote.origin.url https://github.com/Mavergreen/other-product.git
  (cd "$product" && sh "$S") > "$work/ordinary" 2>&1 || { cat "$work/ordinary";exit 1; }
)
ordinary_go_line
printf 'PASS: policy-line-bootstrap-cap\n'
