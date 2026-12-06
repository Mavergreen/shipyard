#!/bin/sh
# platform: host-agnostic
#   usage: packaged-release-preflight.sh --root ROOT --product SHORT --sha SHA --event EVENT --ref REF
#          [--local-release true|false] [--reconcile true|false]
#          [--github-repository OWNER/REPO | --release-inventory RAW_TSV]
# spec: tests/packaged-release-preflight-test.sh -- use the established package release decision with supplied release inventory.
set -eu
LC_ALL=C;export LC_ALL
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
fail() { printf 'packaged-release-preflight: %s\n' "$1" >&2;exit 2; }
root=;product=;sha=;event=;ref=;local_release=false;reconcile=false;inventory=;github_repository=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] && [ -n "$2" ] || fail 'every option requires a value'
 case "$1" in
  --root)root=$2;;
  --product)product=$2;;
  --sha)sha=$2;;
  --event)event=$2;;
  --ref)ref=$2;;
  --local-release)local_release=$2;;
  --reconcile)reconcile=$2;;
  --release-inventory)inventory=$2;;
  --github-repository)github_repository=$2;;
  *)fail 'unknown option';;
 esac
 shift 2
done
[ -d "$root" ] || fail 'the complete checkout root is required'
root=$(CDPATH='' cd "$root" && pwd -P) || fail 'the complete checkout root is required'
evidence_root=$root
. "$SELF/policy/test-evidence-library.sh"
evidence_prepare_path || fail 'trusted host tools are unavailable'
printf '%s\n' "$product" | awk 'NR==1 && /^[a-z0-9][a-z0-9-]*$/ {ok=1} END{exit !(ok && NR==1)}' || fail 'invalid product'
case "$sha" in ''|*[!0-9a-f]*)fail 'an exact checkout object ID is required';;esac
case "${#sha}" in 40|64);;*)fail 'an exact checkout object ID is required';;esac
case "$event" in push|pull_request|workflow_dispatch);;*)fail 'unsupported release event';;esac
case "$ref" in refs/heads/*|refs/pull/*|refs/tags/*);;*)fail 'a full release ref is required';;esac
case "$local_release:$reconcile" in true:true|true:false|false:true|false:false);;*)fail 'dispatch inputs must be boolean';;esac
[ -z "$inventory" ] || [ -z "$github_repository" ] || fail 'select one release inventory source'

clean() {
 env -i PATH="$PATH" LC_ALL=C TZ=UTC TMPDIR="${TMPDIR:-/tmp}" \
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_NO_REPLACE_OBJECTS=1 \
  GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL= GIT_TERMINAL_PROMPT=0 GIT_OPTIONAL_LOCKS=0 "$@"
}
root=$(clean sh "$SELF/policy/repository-root.sh" "$root") || fail 'the complete checkout root is required'
clean git check-ref-format "$ref" || fail 'invalid release ref'
work=$(mktemp -d "${TMPDIR:-/tmp}/packaged-release-preflight.XXXXXX")
trap 'rm -rf "$work"' EXIT
# spec: tests/packaged-release-preflight-test.sh -- bind the exact source inputs and release refs on each side of the decision.
source_frame() {
 grafts=$(clean sh "$SELF/policy/git-read.sh" "$root" rev-parse --git-path info/grafts) || fail 'checkout history configuration could not be read'
 case "$grafts" in /*);;*)grafts=$root/$grafts;;esac
 [ ! -e "$grafts" ] && [ ! -L "$grafts" ] || fail 'the checkout has alternate history grafts'
 head=$(clean sh "$SELF/policy/git-read.sh" "$root" rev-parse --verify HEAD) || fail 'checkout HEAD could not be read'
 [ "$head" = "$sha" ] || fail 'checkout HEAD differs from the supplied SHA'
 clean sh "$SELF/policy/git-read.sh" "$root" status --porcelain=v1 --untracked-files=no --ignore-submodules=none > "$work/status" ||
  fail 'tracked checkout status could not be read'
 [ ! -s "$work/status" ] || fail 'tracked checkout differs from the committed source'
 clean sh "$SELF/policy/snapshot.sh" --root "$root" --tracked-only --out "$1.snapshot" &&
  clean sh "$SELF/policy/committed-source.sh" --root "$root" --tracked-only --snapshot "$1.snapshot" --revision "$sha" ||
  fail 'tracked checkout differs from the committed source'
 for subject in INGREDIENTS.md UPSTREAM_VERSION;do
  awk -F '\t' -v subject="$subject" '$1=="subject" && $2==subject && $3=="file" && $7=="tracked" {n++} END{exit n!=1}' "$1.snapshot" ||
   fail "$subject must be a regular tracked file"
 done
 clean sh "$SELF/policy/git-read.sh" "$root" version-refs > "$1" || fail 'release refs could not be read'
}
source_frame "$work/before-refs"
# spec: tests/packaged-release-preflight-test.sh -- the reviewed ports use a committed upstream pin; derived inputs require a separate path.
declaration=$(clean sh "$SELF/versioning.sh" --root "$root" --product "$product") || fail 'the product version declaration could not be read'
case "$declaration" in
 "$(printf 'port\t')"|"$(printf 'port\tUPSTREAM_VERSION')");;
 *)fail 'this release decision requires a port with a tracked root UPSTREAM_VERSION pin';;
esac

effective_local=$local_release
[ "$reconcile" = false ] || effective_local=true
mode=$(clean env GITHUB_EVENT_NAME="$event" LOCAL_RELEASE="$effective_local" sh "$SELF/release-mode.sh") || fail 'release mode could not be derived'
version=$(clean sh "$SELF/release-version.sh" --root "$root" --product "$product" --mode "$mode" --no-derive) || fail 'release version could not be derived'
publish=no
case "$event:$ref" in
 push:refs/heads/main|workflow_dispatch:*)
  publish=$(clean sh "$SELF/check-release-version.sh" --root "$root" --shipping --product "$product" --sha "$sha" --mode "$mode") ||
   fail 'shipping changes could not be verified';;
esac
if [ "$event" = workflow_dispatch ] && [ "$local_release" = true ];then publish=yes;fi
if [ "$publish" = yes ] && [ "$reconcile" = true ];then
 digest=$(clean sh "$SELF/release-state.sh" --root "$root" --ref "$sha") || fail 'declared state could not be computed'
 if [ -n "$github_repository" ];then
  # spec: tests/packaged-release-preflight-test.sh -- only the bound GitHub repository and the scoped read token reach the existing provider reader.
  origin=$(clean sh "$SELF/policy/git-read.sh" "$root" github-repository) || fail 'reconcile requires a literal GitHub origin'
  printf '%s\n%s\n' "$github_repository" "$origin" |
   awk 'NR==1 {requested=tolower($0)} NR==2 && requested==tolower($0) {same=1} END{exit !(same && NR==2)}' ||
   fail 'the GitHub repository differs from the checkout origin'
  [ -n "${GH_TOKEN:-}" ] || fail 'GitHub reconciliation requires a scoped read token'
  mkdir "$work/gh-config"
  answer=$(printf '%s\n' "$GH_TOKEN" | clean sh -c '
   set -eu
   IFS= read -r GH_TOKEN
   if IFS= read -r extra_line;then exit 2;fi
   [ -n "$GH_TOKEN" ]
   GH_CONFIG_DIR=$1;GH_HOST=github.com;GH_PROMPT_DISABLED=1;GH_NO_UPDATE_NOTIFIER=1
   export GH_TOKEN GH_CONFIG_DIR GH_HOST GH_PROMPT_DISABLED GH_NO_UPDATE_NOTIFIER
   shift
   exec sh "$@"
  ' packaged-reconcile "$work/gh-config" "$SELF/release-needed.sh" --repo "$origin" --digest "$digest" --version "$version" 2>/dev/null) ||
   fail 'GitHub release inventory could not support reconciliation'
  current_origin=$(clean sh "$SELF/policy/git-read.sh" "$root" github-repository) ||
   fail 'the GitHub origin could not be rechecked'
  [ "$origin" = "$current_origin" ] || fail 'the GitHub origin changed during release observation'
 else
  [ -n "$inventory" ] && [ -f "$inventory" ] && [ ! -L "$inventory" ] || fail 'reconcile requires a supplied release inventory or a bound GitHub repository'
  cp "$inventory" "$work/inventory" || fail 'release inventory could not be read'
  tr -d '\000' < "$work/inventory" > "$work/inventory-no-nul"
  cmp -s "$work/inventory" "$work/inventory-no-nul" || fail 'release inventory contains a NUL byte'
  raw_inventory=$(cat "$work/inventory") || fail 'release inventory could not be read'
  answer=$(clean env MAVERICKS_RELEASES_RAW="$raw_inventory" sh "$SELF/release-needed.sh" --digest "$digest" --version "$version") ||
   fail 'supplied release inventory could not support reconciliation'
 fi
 case "$answer" in
  PUBLISH);;
  SKIP=already-released/*|SKIP=unreadable-marker/*)publish=no;;
  *)fail 'unsupported release-state decision';;
 esac
fi
clean sh "$SELF/check-release-version.sh" --root "$root" --product "$product" --version "$version" \
 --sha "$sha" --publishing "$publish" --mode "$mode" >&2
source_frame "$work/after-refs"
cmp -s "$work/before-refs" "$work/after-refs" || fail 'release refs changed during the decision'
printf 'version=%s\npublish=%s\nmode=%s\n' "$version" "$publish" "$mode"
