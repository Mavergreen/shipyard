#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-archive-source-order-test.sh -- bind a closed archive-first release recipe to the current checkout and selected workflow.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/root-preserving-locator.sh"
[ "$#" -eq 2 ] && [ -d "$1" ] && [ -n "$2" ] && [ ! -e "$2" ] && [ ! -L "$2" ] || exit 2
root=$(sh "$SELF/repository-root.sh" "$1")
out=$2
parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P)
out=$parent/$(basename "$out")
case "$out/" in "$root/"*)exit 2;;esac
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-archive-recipe.XXXXXX")
trap 'rm -rf "$w"; [ -z "${pending-}" ] || rm -f "$pending"' EXIT
LC_ALL=C;export LC_ALL
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
freeze() { sh "$SELF/freeze-input.sh" "$root" "$w/snapshot" "$1" "$2"; }
digest() {
  fhash=$(shasum -a 256 < "$1") || return 2
  printf '%s\n' "${fhash%% *}"
}
observe() {
  freeze "$entry" "$w/workflow" &&
  freeze packaging/build-pkg.sh "$w/recipe" && freeze build/msc.sh "$w/msc" &&
  shipyard_root_preserving_locator "$w/msc" ||
    { echo 'a rooted tracked release workflow, recipe and shared locator are required' >&2;return 2; }
  sh "$SELF/workflow/model.sh" read "$w/workflow" --out "$w/model" &&
  sh "$SELF/structured/bind-source.sh" "$w/model" "$w/workflow" yaml || return 2
  awk -f "$SELF/workflow/archive-recipe-model.awk" "$w/model" > "$w/route" || return "$?"
  tab=$(printf '\t')
  IFS="$tab" read -r product step upload publisher < "$w/route" || return 2
  freeze "packaging/$product.standalone-bundled" "$w/bundles" ||
    { echo 'the selected product must have a tracked bundle declaration' >&2;return 1; }
  sh -n "$w/recipe" && awk -v check=workflow-argv -f "$SELF/../host-tools.awk" "$w/recipe" > "$w/argv" || return 2
  awk -v product="$product" -f "$SELF/workflow/archive-recipe-shell.awk" "$w/recipe" "$w/argv" > "$w/subjects" || return "$?"
  IFS="$tab" read -r archive package < "$w/subjects" || return 2
  printf 'identity\tarchive-pattern\t%s\nidentity\tpackage-pattern\t%s\nidentity\tpackage-step\t%s\nidentity\tselected-upload\t%s\nidentity\tpublisher-job\t%s\n' \
    "$archive" "$package" "$step" "$upload" "$publisher" > "$w/selection"
}
sh "$SELF/snapshot.sh" --root "$root" --out "$w/snapshot"
entry=.github/workflows/release.yml
if [ ! -f "$root/$entry" ];then entry=.github/workflows/release.yaml;fi
status=0
observe > "$w/observed" 2> "$w/detail" || status=$?
if ! sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || ! cmp -s "$w/snapshot" "$w/after";then
  printf '%s\n' 'tracked source changed during the archive recipe check' > "$w/detail"
  status=2
fi
case "$status" in
  0) verdict=pass;reason='the required package job routes its archive and derived package to the selected upload';remedy=-;;
  1) verdict=fail;reason=$(cat "$w/detail");remedy='restore the archive-first route and matching inputs and outputs';;
  *) status=2;verdict=blocked;reason=$(cat "$w/detail");remedy='use a complete supported archive-first release route';;
esac
[ -n "$reason" ] || reason='the archive-first source route could not be read'
source_sha=$(digest "$w/snapshot")
{
  printf 'schema\tshipyard-policy/v1\nidentity\tsource-snapshot-sha256\t%s\n' "$source_sha"
  if [ "$status" -eq 0 ];then cat "$w/selection";fi
  printf 'result\tarchive-primary\t%s\t%s\t%s\t%s\n' "$verdict" "$entry" "$(field "$reason")" "$(field "$remedy")"
} > "$w/report"
records=$(awk 'END {print NR-1}' "$w/report")
printf 'end\t%s\n' "$records" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report"
pending=$(mktemp "$out.pending.XXXXXX")
cp "$w/report" "$pending"
ln "$pending" "$out"
exit "$status"
