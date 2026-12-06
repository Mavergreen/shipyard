#!/bin/sh
# platform: host-agnostic
# spec: tests/lifecycle-preflight-test.sh -- measure recognized main-push release workflows with observed local Git tags.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P);SCRIPTS=$SELF/..
case "$#" in 4|6|7);;*)exit 2;;esac
[ -d "$1" ] && [ -f "$2" ] || exit 2
root=$1;snapshot=$2;revision=$3;repository=$4;workflow=.github/workflows/release.yml
base=${5-};upstream_checkout=${6-};expected_counter_refs=${7-}
w=$(mktemp -d "${TMPDIR:-/tmp}/main-publish-prediction.XXXXXX")
trap 'rm -rf "$w"' EXIT
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
offline() {
 env -i PATH="$PATH" LC_ALL=C TZ=UTC TMPDIR="$w" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
  GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null GIT_ALLOW_PROTOCOL= GIT_NO_LAZY_FETCH=1 \
  GIT_PROTOCOL_FROM_USER=0 GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0 "$@"
}
source_git() { offline sh "$SELF/git-read.sh" "$root" "$@"; }
repository=$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')
# spec: tests/policy-upstream-dispatch-test.sh -- a verified bump route reads the actual proposed paths and blocks a missing immutable upstream checkout.
caller=.github/workflows/release-on-bump.yml
if [ "$repository" = mavergreen/tailscale ] && [ -n "$base" ] &&
   awk -F '\t' -v caller="$caller" '$1=="subject" && $2==caller {found=1} END{exit !found}' "$snapshot";then
 origin=$(source_git github-repository) || exit 2
 [ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" = "$repository" ] || exit 2
 source_git diff --no-color --name-only --no-renames "$base" "$revision" -- > "$w/paths" || exit 2
 awk '/^"/ {bad=1} END{exit bad?2:0}' "$w/paths" || exit 2
 set -- upstream-dispatch --root "$root" --paths "$w/paths" --out "$w/dispatch"
 [ -z "$upstream_checkout" ] || set -- "$@" --upstream-checkout "$upstream_checkout"
 sh "$SELF/workflow/model.sh" "$@" || exit 2
 shasum -a 256 < "$snapshot" > "$w/hash" && read -r snapshot_digest rest < "$w/hash" || exit 2
 awk -F '\t' -v caller="$caller" -v target="$workflow" -v expected="$snapshot_digest" -v upstream="${upstream_checkout:+yes}" '
  $1=="identity" {if (seen[$2]++) bad=1;value[$2]=$3}
  $1=="result" && $2=="publish-predicted" && $4==caller {route=$3;n++}
  $1=="result" && $2=="publish-predicted" && $4==target && $3=="not-applicable" {direct_excluded++}
  END{
   if(bad || n!=1 || direct_excluded!=1 || value["source-snapshot-sha256"]!=expected || value["execution-authority"]!="none")exit 2
   if(route=="not-applicable"){print "upstream-excluded";exit}
   if(route!="pass")exit 2
   if(upstream==""){print "upstream-pending";exit}
   if(value["forward-publication"]!~/^(yes|no)$/ || value["forward-tag-scope"]!="observed-local-refs" ||
      value["forward-pinned-upstream"]!~/^[0-9]+[.][0-9]+[.][0-9]+$/ ||
      value["forward-newest-local-upstream"]!~/^[0-9]+[.][0-9]+[.][0-9]+$/)exit 2
   print "upstream",value["forward-publication"],value["forward-pinned-upstream"],value["forward-newest-local-upstream"]
  }
 ' "$w/dispatch"
 exit 0
fi
unrecognized=3;[ "$repository" != mavergreen/shipyard ] || unrecognized=2
sh "$SELF/workflow/linux-gates.sh" --contract version-linux-gate --root "$root" --snapshot "$snapshot" --out "$w/gate" || exit "$unrecognized"
awk -F '\t' -v subject="$workflow:publish" '
 $1=="identity" && $2=="version-publish-policy" && $3~/^(shipping|untagged-port)$/ {policy=$3;policies++}
 $1=="identity" && $2=="version-publish-product" && $3~/^[a-z0-9][a-z0-9-]*$/ {product=$3;products++}
 $1=="result" && $2=="version-linux-gate" && $3=="pass" && $4==subject {publisher++}
 END{if(policies!=1 || products!=1 || publisher!=1)exit 2;print policy, product}
' "$w/gate" > "$w/route" || exit "$unrecognized"
read -r policy product < "$w/route" || exit 2
case "$policy:$repository:$product" in
 shipping:mavergreen/shipyard:shipyard|untagged-port:*) ;;
 *)exit "$unrecognized";;
esac
origin=$(source_git github-repository) || exit 2
[ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" = "$repository" ] || exit 2
sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$workflow" "$w/release.yml" || exit 2
sh "$SELF/workflow/model.sh" read "$w/release.yml" --out "$w/model" || exit 2
awk -F '\t' -v product="$product" '$1=="scalar" && $2=="$/jobs/publish/with/product" && $3=="string" && $4==product {n++} END{exit n!=1}' "$w/model" || exit 2
sh "$SELF/workflow/model.sh" applicable --model "$w/model" --event push --ref refs/heads/main --default-ref refs/heads/main > "$w/applicable" || exit 2
applies=$(awk -F '\t' '$1=="applicable" && $2~/^(yes|no)$/ {answer=$2;n++} END{if(n!=1)exit 2;print answer}' "$w/applicable") || exit 2
if [ "$applies" = no ];then printf 'inapplicable\n';exit 0;fi

[ -z "$expected_counter_refs" ] || [ "$policy" = shipping ] || exit 2
if [ "$policy" = untagged-port ];then
 sh "$SELF/release-inputs.sh" --root "$root" --snapshot "$snapshot" --product "$product" \
  --event push --local-release false --out "$w/version-facts" || exit 2
 fact() { awk -F '\t' -v key="$1" '$1=="identity" && $2==key {print $3}' "$w/version-facts"; }
 [ "$(fact scheme):$(fact version-mode)" = port:auto ] || exit 2
 tag=$(fact release-version)
 refs=$(fact git-refs-sha256)
 source_git version-refs > "$w/before" || exit 2
 shasum -a 256 < "$w/before" > "$w/hash";read -r seen rest < "$w/hash"
 [ "$seen" = "$refs" ] || exit 2
 tag_status=0;source_git rev-parse --verify -q "refs/tags/$tag" > "$w/tag" || tag_status=$?
 source_git version-refs > "$w/after" || exit 2
 cmp -s "$w/before" "$w/after" || exit 2
 case "$tag_status:$(fact release)" in
  0:no)printf 'port no %s\n' "$tag" ;;
  1:yes)printf 'port yes %s\n' "$tag" ;;
  *)exit 2 ;;
 esac
 exit 0
fi

sh "$SCRIPTS/versioning.sh" --root "$root" --product shipyard > "$w/scheme" || exit 2
[ "$(cut -f1 "$w/scheme")" = counter ] || exit 2
# spec: tests/lifecycle-preflight-test.sh -- the source gate must use the reviewed underlying shipping and counter readers.
for helper in policy/rules/check-release-version.sh versioning.sh policy/rules/versioning.sh lib.sh lib/vercmp.sh deviations.sh;do
 sh "$SELF/freeze-input.sh" "$root" "$snapshot" "scripts/$helper" "$w/helper" &&
  cmp -s "$SCRIPTS/$helper" "$w/helper" || exit 2
 rm "$w/helper"
done
source_git version-refs > "$w/before" || exit 2
if [ -n "$expected_counter_refs" ];then
 shasum -a 256 < "$w/before" > "$w/hash";read -r observed_refs rest < "$w/hash"
 [ "$observed_refs" = "$expected_counter_refs" ] || exit 2
fi
previous=$(offline sh "$SCRIPTS/release-version.sh" --root "$root" --product shipyard --no-derive --previous) || exit 2
[ -n "$previous" ] || exit 2
decision=$(offline sh "$SCRIPTS/check-release-version.sh" --root "$root" --product shipyard --sha "$revision" --shipping) || exit 2
source_git version-refs > "$w/after" || exit 2
cmp -s "$w/before" "$w/after" || exit 2
case "$decision" in yes|no)printf 'counter %s\n' "$decision";;*)exit 2;;esac
