#!/bin/sh
# platform: host-agnostic
# spec: scripts/release-plan.sh -- the optional owned scaffold facts constrain planning contexts without granting execution authority.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/release-plan-scaffold.XXXXXX");trap 'rm -rf "$w"' EXIT
printf 'schema\tshipyard-scaffold-facts/v1\nidentity\tproduct\tWidget\nidentity\tversioning\tport\nidentity\tupstream-version\t1.2\nidentity\trelease-model\tdeliberate\nend\t4\n' > "$w/facts"
context() {
 printf 'schema\tshipyard-release-context/v1\nidentity\tproduct\t%s\nidentity\trepository\tMavergreen/widget\nidentity\tmodel\t%s\nidentity\tevent\tpull_request\nidentity\tref\trefs/pull/1/merge\nidentity\tlocal-release\tfalse\nidentity\treconcile\tfalse\nidentity\tpackage\t%s\nidentity\tmodern-smoke\ttrue\nidentity\treleases-complete\tfalse\nend\t10\n' "$1" "$2" "$3" > "$w/context"
}
run() {
 name=$1;expected=$2;rm -f "$w/plan"
 rc=0
 SHIPYARD_SCRIPTS="$here/scripts" sh "$r/build/release-plan.sh" --context "$w/context" --out "$w/plan" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name exit $rc, expected $expected";cat "$w/error";exit 1; }
 [ ! -s "$w/out" ] || { echo 'FAIL: planner changed stdout';exit 1; }
 if [ "$expected" = 0 ];then
  sh "$here/scripts/policy/release-plan-format.sh" "$w/plan"
 else
  [ ! -e "$w/plan" ] || { echo "FAIL: $name exposed rejected plan";exit 1; }
  grep -q 'scaffold' "$w/error" || { echo "FAIL: $name failed for an unrelated reason";cat "$w/error";exit 1; }
 fi
}
for kind in outside-upstream own-upstream no-pkg;do
 r=$w/$kind
 sh "$here/scripts/shipyard-scaffold.sh" "$kind" widget --out "$r" --facts "$w/facts" > "$w/generated"
 git -C "$r" init -q;git -C "$r" add .
 git -C "$r" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
 context widget auto-cut false
 run "$kind-model-mismatch" 2
 context other deliberate false
 run "$kind-product-mismatch" 2
 context widget deliberate false
 run "$kind-matching" 0
 context widget deliberate true
 if [ "$kind" = no-pkg ];then run no-pkg-creation 2;else run "$kind-package" 0;fi
 context widget deliberate false
 cp "$r/.shipyard-scaffold.tsv" "$w/manifest"
 for mutation in truncated unknown nul linked ignored;do
  cp "$w/manifest" "$r/.shipyard-scaffold.tsv"
  case "$mutation" in
   truncated)sed '$d' "$w/manifest" > "$r/.shipyard-scaffold.tsv";;
   unknown)sed 's/release-model/unrecognized/' "$w/manifest" > "$r/.shipyard-scaffold.tsv";;
   nul)printf '\000' >> "$r/.shipyard-scaffold.tsv";;
   linked)rm "$r/.shipyard-scaffold.tsv";ln -s "$w/manifest" "$r/.shipyard-scaffold.tsv";;
   ignored)git -C "$r" rm --cached -q .shipyard-scaffold.tsv;printf '\n.shipyard-scaffold.tsv\n' >> "$r/.gitignore";;
  esac
  run "$kind-$mutation" 2
  rm "$r/.shipyard-scaffold.tsv"
 done
 cp "$w/manifest" "$r/.shipyard-scaffold.tsv"
 git -C "$r" add -f .shipyard-scaffold.tsv
 context widget deliberate false
 run "$kind-restored" 0
 # spec: scripts/shipyard-scaffold.sh -- editable version seeds remain governed by the native versioning authority.
 sed 's/1.2/1.3/' "$r/UPSTREAM_VERSION" > "$w/upstream";cp "$w/upstream" "$r/UPSTREAM_VERSION"
 run "$kind-updated-version-seed" 0
 grep -q 'identity.*version.*1.3-mavericks.1' "$w/plan" || exit 1
done
printf 'PASS: release-plan-scaffold\n'
