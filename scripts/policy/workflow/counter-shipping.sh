#!/bin/sh
# platform: host-agnostic
# spec: tests/lifecycle-preflight-test.sh -- measure the verified Shipyard counter workflow's shipping decision with observed local Git tags.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P);SCRIPTS=$SELF/..
[ $# = 3 ] && [ -d "$1" ] && [ -f "$2" ] || exit 2
root=$1;snapshot=$2;revision=$3;workflow=.github/workflows/release.yml
w=$(mktemp -d "${TMPDIR:-/tmp}/counter-shipping.XXXXXX")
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
origin=$(source_git github-repository) || exit 2
[ "$(printf '%s' "$origin" | tr '[:upper:]' '[:lower:]')" = mavergreen/shipyard ] || exit 2
sh "$SELF/workflow/linux-gates.sh" --contract version-linux-gate --root "$root" --snapshot "$snapshot" --out "$w/gate" || exit 2
awk -F '\t' -v subject="$workflow:publish" '
 $1=="identity" && $2=="version-publish-policy" && $3=="shipping" {policy++}
 $1=="identity" && $2=="version-publish-product" && $3=="shipyard" {product++}
 $1=="result" && $2=="version-linux-gate" && $3=="pass" && $4==subject {publisher++}
 END{exit !(policy==1 && product==1 && publisher==1)}
' "$w/gate" || exit 2
sh "$SELF/freeze-input.sh" "$root" "$snapshot" "$workflow" "$w/release.yml" || exit 2
sh "$SELF/workflow/model.sh" read "$w/release.yml" --out "$w/model" || exit 2
awk -F '\t' '$1=="scalar" && $2=="$/jobs/publish/with/product" && $3=="string" && $4=="shipyard" {n++} END{exit n!=1}' "$w/model" || exit 2
sh "$SELF/workflow/model.sh" applicable --model "$w/model" --event push --ref refs/heads/main --default-ref refs/heads/main > "$w/applicable" || exit 2
applies=$(awk -F '\t' '$1=="applicable" && $2~/^(yes|no)$/ {answer=$2;n++} END{if(n!=1)exit 2;print answer}' "$w/applicable") || exit 2
if [ "$applies" = no ];then printf 'inapplicable\n';exit 0;fi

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
case "$decision" in yes|no)printf '%s\n' "$decision";;*)exit 2;;esac
