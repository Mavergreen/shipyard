#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/transitions.sh -- reviewed temporary decisions have exit plans bound to current source.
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
ordinary() {
  expected=$1
  reason=${2-}
  rc=0
  (cd "$root" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || rc=$?
  if [ "$rc" != "$expected" ] || { [ -n "$reason" ] && ! grep -Fq "$reason" "$w/ordinary"; }; then
    printf 'FAIL: ordinary transition check returned %s, expected %s (%s)\n' "$rc" "$expected" "$reason"
    cat "$w/ordinary"
    exit 1
  fi
}
snapshot
verdict transition-exit-task not-applicable
ordinary 0
printf '%s\t%s\ttemporary-local\tLocal fallback\treview.txt\tWait for shared support\tRecaulk\tretire-local-shim\n' \
  "$subject" "$digest" > "$root/compatibility-decisions.tsv"
snapshot
verdict transition-exit-task fail
ordinary 1 'temporary decision retire-local-shim has no exit task'
printf 'retire-local-shim\t%s\t%s\tpublished-release\tMavergreen/recaulk@v1.2.3\tremove-local-patch\n' \
  "$subject" "$digest" > "$root/transition-exits.tsv"
snapshot
verdict transition-exit-task pass
verdict transition-plan-current pass
ordinary 0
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
# spec: scripts/policy/rules/transitions.sh -- an accepted implementation transition needs its own exit in the reviewed plan.
rm "$root/compatibility-decisions.tsv" "$root/transition-exits.tsv"
mkdir "$root/src"
printf 'delegates to the current implementation\n' > "$root/src/delegate.sh"
digest=$(shasum -a 256 < "$root/src/delegate.sh" | awk '{print $1}')
printf 'adopt-direct\tsrc/delegate.sh\t%s\n' "$digest" > "$root/transition-decisions.tsv"
snapshot
verdict transition-exit-task fail
printf 'adopt-direct\tsrc/delegate.sh\t%s\ttracked-path\tsrc/shared.sh\tadopt-shared-implementation\n' \
  "$digest" > "$root/transition-exits.tsv"
snapshot
verdict transition-exit-task pass
verdict transition-plan-current pass
printf 'shared implementation exists locally but is still untracked\n' > "$root/src/shared.sh"
verdict transition-plan-current pass
snapshot
verdict transition-plan-current fail
grep -F 'transition trigger is present in tracked source' "$w/result"
ordinary 1 'transition trigger is present in tracked source for adopt-direct'
rm "$root/transition-exits.tsv"
ordinary 1 'could not check the temporary source exit plan'
git -C "$root" checkout -- transition-exits.tsv
rc=0
sh "$here/scripts/policy-check.sh" --root "$root" --format records > "$w/checkout" || rc=$?
[ "$rc" -ne 0 ]
sh "$here/scripts/policy/format.sh" validate "$w/checkout"
awk -F '\t' '
  $1=="result" && $2=="transition-plan-current" && $3=="fail" && $5 ~ /transition trigger is present/ {found++}
  END {exit found!=1}
' "$w/checkout"
rm "$root/src/shared.sh"
printf 'delegate changed after review\n' >> "$root/src/delegate.sh"
snapshot
verdict transition-plan-current fail
sed 's|src/shared.sh|../shared.sh|' "$root/transition-exits.tsv" > "$w/bad"
cp "$w/bad" "$root/transition-exits.tsv"
snapshot
verdict transition-exit-task fail
printf 'changed decision after capture\n' >> "$root/transition-decisions.tsv"
verdict transition-plan-current blocked
printf 'PASS: policy-transition-exit\n'
