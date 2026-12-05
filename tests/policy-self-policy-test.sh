#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/self-policy-tested.md -- require both Shipyard checkout gates on the tested release source.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-self-policy.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir -p "$r/.github/workflows" "$r/scripts"
git -C "$r" init -q
cp "$here"/.github/workflows/*.yml "$r/.github/workflows/"
cp "$here/scripts/policy-check.sh" "$here/scripts/check-family-conventions.sh" "$r/scripts/"
cp "$here/scripts/run-repo-tests.sh" "$here/scripts/host-of.sh" "$r/scripts/"
mkdir "$r/tests"
cp "$here"/tests/check-family-conventions-*-test.sh "$r/tests/"
linux=$r/.github/workflows/linux-host.yml
cp "$linux" "$w/original"
family=$r/.github/workflows/family-conventions.yml
cp "$family" "$w/family"
contract=self-policy-tested
run() {
 name=$1;verdict=$2;detail=$3
 git -C "$r" add -A
 sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
 sh "$here/scripts/policy/rules/self-policy.sh" "$contract" --root "$r" --snapshot "$w/$name.snapshot" > "$w/$name.report"
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v contract="$contract" -v want="$verdict" -v detail="$detail" '
  $1=="result" && $2==contract && $3==want && index($5,detail) {matched++}
  END{exit matched!=1}
 ' "$w/$name.report" || { echo "FAIL: $name expected $verdict and $detail";cat "$w/$name.report";exit 1; }
}
run ordinary-consumer not-applicable 'Shipyard'
git -C "$r" remote add origin https://github.com/Mavergreen/shipyard
run same-tree-gates pass 'both checkout gates'
sed 's|sh scripts/policy-check.sh --root . --kind product|echo "sh scripts/policy-check.sh --root . --kind product"|' "$w/original" > "$linux"
run quoted-native-gate fail 'checkout policy'
awk '{print} /- name: Our own conventions gate/ {print "        continue-on-error: true"}' "$w/original" > "$linux"
run optional-legacy-gate fail 'required'
sed 's|sh scripts/check-family-conventions.sh|sh .shipyard/scripts/check-family-conventions.sh|' "$w/original" > "$linux"
run foreign-legacy-gate fail 'legacy'
cp "$w/original" "$linux"
rm "$r/.github/workflows/release.yml"
git -C "$r" add -u
run missing-release blocked 'release'
cp "$here/.github/workflows/release.yml" "$r/.github/workflows/"
contract=legacy-gate-coverage
run retained-legacy pass 'nine'
suite=$r/tests/check-family-conventions-1-test.sh
rm "$suite"
run missing-suite fail 'original legacy regression suite'
sed 's/^# platform: host-agnostic/# platform: macOS-only -- fixture/' "$here/tests/check-family-conventions-1-test.sh" > "$suite"
run skipped-suite fail 'host-agnostic'
cp "$here/tests/check-family-conventions-1-test.sh" "$suite"
awk '{print} /- name: Family conventions gate/ {print "        if: false"}' "$w/family" > "$family"
run disabled-reusable fail 'default reusable'
cp "$w/family" "$family"
sed 's|sh scripts/check-family-conventions.sh|echo sh scripts/check-family-conventions.sh|' "$w/original" > "$linux"
run missing-same-source-gate fail 'legacy'
cp "$w/original" "$linux"
printf '\nexit 0\n' >> "$r/scripts/run-repo-tests.sh"
run unknown-suite-runner blocked 'shared strict test runner'
printf 'PASS: policy-self-policy\n'
