#!/bin/sh
# platform: host-agnostic
# usage: model.sh upstream-dispatch --root ROOT --paths CHANGED_PATHS --out REPORT [--upstream-checkout DIR]
# spec: tests/policy-upstream-dispatch-test.sh -- measure the authored main-push upstream dispatch route without invoking it.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P);P=$SELF/..
LC_ALL=C;export LC_ALL
root=;paths=;out=;upstream_checkout=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in
  --root)root=$2;;--paths)paths=$2;;--out)out=$2;;--upstream-checkout)upstream_checkout=$2;;*)exit 2;;
 esac
 shift 2
done
[ -d "$root" ] && [ -f "$paths" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
case "$out" in /*);;*)out=$PWD/$out;;esac
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P);out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/upstream-dispatch.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
caller=.github/workflows/release-on-bump.yml
target=.github/workflows/release.yml
cp "$paths" "$w/paths"
sh "$P/snapshot.sh" --root "$root" --out "$w/source" || exit 2
hash() {
 shasum -a 256 < "$1" > "$w/hash" || return 2
 read -r digest rest < "$w/hash" || return 2
 [ "${#digest}" = 64 ] || return 2
 printf '%s\n' "$digest"
}
field() { printf '%s' "$1" | sh "$P/format.sh" encode; }
identity() { printf 'identity\t%s\t%s\n' "$1" "$2" >> "$w/identity"; }
result() {
 printf 'result\tpublish-predicted\t%s\t%s\t%s\t%s\n' "$1" "$2" "$(field "$3")" "$(field "$4")" >> "$w/results"
}
load() {
 sh "$P/freeze-input.sh" "$root" "$w/source" "$1" "$w/$2.yml" &&
 sh "$SELF/model.sh" read "$w/$2.yml" --out "$w/$2" &&
 sh "$P/structured/bind-source.sh" "$w/$2" "$w/$2.yml" yaml
}
applicability() {
 model=$1;event=$2;shift 2
 sh "$SELF/model.sh" applicable --model "$w/$model" --event "$event" --ref refs/heads/main \
  --default-ref refs/heads/main "$@" > "$w/applicable" || return 2
 awk -F '\t' '$1=="applicable" && $2~/^(yes|no)$/ {answer=$2;n++} END{if(n!=1)exit 2;print answer}' "$w/applicable"
}
verify() {
 load "$caller" caller && load "$target" target || { echo 'tracked dispatch and target workflow sources are unavailable';return 2; }
 caller_digest=$(hash "$w/caller.yml") && target_digest=$(hash "$w/target.yml") || return 2
 identity caller-source-sha256 "$caller_digest" &&
 identity target-source-sha256 "$target_digest" || return 2
 source_status=0
 awk -f "$P/structured/json-library.awk" -f "$SELF/expressions.awk" -f "$SELF/upstream-dispatch.awk" "$w/caller" "$w/target" || source_status=$?
 case "$source_status" in 0);;1)return 1;;*)echo 'the dispatch source check could not complete';return 2;;esac
 eligible=$(applicability caller push --paths "$w/paths") || { echo 'caller main-push trigger applicability is unresolved';return 2; }
 dispatch=$(applicability target workflow_dispatch) || { echo 'target dispatch trigger applicability is unresolved';return 2; }
 [ "$dispatch" = yes ] || { echo 'the target does not accept a main workflow dispatch';return 1; }
 direct=$(applicability target push --paths "$w/paths") || { echo 'target main-push trigger applicability is unresolved';return 2; }
 if [ "$eligible" = yes ];then
  result pass "$caller" 'the supplied main push can request release.yml in the same repository on main with upstream_release=true' '-' || return 2
 else
  result not-applicable "$caller" 'the supplied main push paths do not select the upstream dispatch' '-' || return 2
 fi
 if [ "$direct" = yes ];then
  result pass "$target" 'the target also matches the supplied direct main-push trigger' '-'
 else
  result not-applicable "$target" 'the target has no applicable direct main-push trigger for the supplied paths' '-' || return 2
 fi
 if [ "$eligible" = yes ] && [ -n "$upstream_checkout" ];then
  sh "$SELF/upstream-forward.sh" "$root" "$w/source" "$upstream_checkout" "$target_digest" \
   > "$w/forward" 2> "$w/forward-error" || { cat "$w/forward-error";return 2; }
  result pass "$target:forward-only" 'the reviewed forward-only decision is bound to immutable upstream bytes and observed local tag refs' '-'
 fi
}
: > "$w/identity";: > "$w/results"
identity scope source-dispatch-eligibility
identity execution-authority none
source_digest=$(hash "$w/source") && paths_digest=$(hash "$w/paths") || exit 2
identity source-snapshot-sha256 "$source_digest"
identity proposed-paths-sha256 "$paths_digest"
status=0;verify > "$w/detail" || status=$?
if ! cmp -s "$paths" "$w/paths" ||
   ! sh "$P/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/source" "$w/after";then
 status=2
 echo 'tracked source or supplied paths changed during dispatch inspection' > "$w/detail"
 : > "$w/results"
fi
case "$status" in
 0)if [ -s "$w/forward" ];then cat "$w/forward" >> "$w/identity";fi;;
 1)result fail "$caller" "$(cat "$w/detail")" 'bind the dispatch to the same repository, main ref, and declared boolean input';;
 *)status=2;result blocked "$caller" "$(cat "$w/detail")" 'supply complete supported workflow and changed-path evidence';;
esac
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
cat "$w/identity" "$w/results" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$P/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
ln "$pending" "$out" || exit 2
rm "$pending";pending=
exit "$status"
