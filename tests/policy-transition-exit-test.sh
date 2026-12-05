#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/transitions.sh -- temporary compatibility decisions have queueable exits bound to current source.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-transition-exit.XXXXXX")
trap 'rm -rf "$w"' EXIT
root="$w/product"
policy_fixture "$root"
mkdir "$root/patches"
subject=patches/local.patch
printf 'fixture patch\n' > "$root/$subject"
printf 'Scoped review\n' > "$root/review.txt"
digest=$(shasum -a 256 < "$root/$subject" | awk '{print $1}')
snapshot() {
  git -C "$root" add -A
  rm -f "$w/snapshot"
  sh "$here/scripts/policy/snapshot.sh" --root "$root" --out "$w/snapshot"
}
verdict() {
  id=$1
  wanted=$2
  sh "$here/scripts/policy/rules/transitions.sh" "$id" --root "$root" --snapshot "$w/snapshot" > "$w/result"
  sh "$here/scripts/policy/format.sh" validate "$w/result"
  awk -F '\t' -v id="$id" -v wanted="$wanted" '
    $1 == "result" && $2 == id { n++; if ($3 != wanted) wrong = 1 }
    END { exit !n || wrong }
  ' "$w/result" || { cat "$w/result"; exit 1; }
}
snapshot
verdict transition-exit-task not-applicable
printf '%s\t%s\ttemporary-local\tLocal fallback\treview.txt\tWait for shared support\tRecaulk\tretire-local-shim\n' \
  "$subject" "$digest" > "$root/compatibility-decisions.tsv"
snapshot
verdict transition-exit-task fail
printf 'retire-local-shim\t%s\t%s\tpublished-release\tMavergreen/recaulk@v1.2.3\tremove-local-patch\n' \
  "$subject" "$digest" > "$root/transition-exits.tsv"
snapshot
verdict transition-exit-task pass
verdict transition-plan-current pass
cp "$root/compatibility-decisions.tsv" "$w/original-decisions"
cp "$root/$subject" "$root/patches/other.patch"
printf 'patches/other.patch\t%s\ttemporary-local\tAnother fallback\treview.txt\tWait for shared support\tRecaulk\tretire-other-shim\n' \
  "$digest" >> "$root/compatibility-decisions.tsv"
snapshot
sh "$here/scripts/policy/rules/transitions.sh" transition-exit-task --root "$root" --snapshot "$w/snapshot" > "$w/result"
awk -F '\t' '$1 == "result" && $3 == "pass" {pass++} $1 == "result" && $3 == "fail" {fail++} END {exit pass != 1 || fail != 1}' "$w/result"
cp "$w/original-decisions" "$root/compatibility-decisions.tsv"
rm "$root/patches/other.patch"
printf 'changed after planning\n' >> "$root/$subject"
snapshot
verdict transition-exit-task pass
verdict transition-plan-current fail
sed 's/remove-local-patch/despite-the-plan/' "$root/transition-exits.tsv" > "$w/bad"
cp "$w/bad" "$root/transition-exits.tsv"
snapshot
verdict transition-exit-task fail
printf 'changed plan after capture\n' >> "$root/transition-exits.tsv"
verdict transition-exit-task blocked
printf 'PASS: policy-transition-exit\n'
