#!/bin/sh
# platform: host-agnostic
# spec: tests/lifecycle-preflight-test.sh -- measure recognized main-push release workflows with observed local Git tags.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P);SCRIPTS=$SELF/..
[ $# = 4 ] && [ -d "$1" ] && [ -f "$2" ] || exit 2
root=$1;snapshot=$2;revision=$3;repository=$4;workflow=.github/workflows/release.yml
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
previous=$(offline sh "$SCRIPTS/release-version.sh" --root "$root" --product shipyard --no-derive --previous) || exit 2
[ -n "$previous" ] || exit 2
decision=$(offline sh "$SCRIPTS/check-release-version.sh" --root "$root" --product shipyard --sha "$revision" --shipping) || exit 2
source_git version-refs > "$w/after" || exit 2
cmp -s "$w/before" "$w/after" || exit 2
case "$decision" in yes|no)printf 'counter %s\n' "$decision";;*)exit 2;;esac
