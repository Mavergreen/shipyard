#!/bin/sh
# platform: host-agnostic
# usage: release-artifact-plan.sh --root ROOT --context FILE --target SHA --product SHORT
#          --repository OWNER/REPO --version TAG --mode auto|local --out NEW_PLAN
# spec: tests/release-inventory-test.sh -- preserve the canonical plan after binding the checked release tuple and exact committed source for artifact measurement.
set -eu
LC_ALL=C;export LC_ALL
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
P=$SELF/policy
fail() { printf 'release-artifact-plan: %s\n' "$1" >&2;exit 2; }
root=;context=;target=;product=;repository=;version=;mode=;out=
[ "$#" -eq 16 ] || fail 'supply the checkout, context, checked target and tuple, and output path'
while [ "$#" -gt 0 ];do
 case "$1" in
  --root)root=$2;;--context)context=$2;;--target)target=$2;;--product)product=$2;;
  --repository)repository=$2;;--version)version=$2;;--mode)mode=$2;;--out)out=$2;;
  *)fail 'unsupported argument';;
 esac
 shift 2
done
case "$mode" in auto|local);;*)fail 'the checked release mode must be auto or local';;esac
case "$target" in ''|*[!a-f0-9]*)fail 'the exact release target commit is required';;esac
[ "${#target}" -eq 40 ] || fail 'the exact release target commit is required'
[ -n "$product" ] && [ -n "$repository" ] && [ -n "$version" ] && [ -n "$out" ] || fail 'the checked release tuple and output path are required'
[ -f "$context" ] && [ ! -L "$context" ] || fail 'typed release context is unavailable'
[ -d "$root" ] || fail 'the caller checkout is unavailable'
root=$(CDPATH='' cd "$root" && pwd -P) || fail 'the caller checkout is unavailable'
evidence_root=$root
. "$P/test-evidence-library.sh"
evidence_prepare_path || fail 'trusted host tools are unavailable'
sh "$P/repository-root.sh" "$root" >/dev/null || fail 'the complete caller checkout is required'
case "$out" in /*);;*)out=$PWD/$out;;esac
out_parent=$(CDPATH='' cd "$(dirname "$out")" && pwd -P) || fail 'output directory is unavailable'
out=$out_parent/$(basename "$out")
case "$out/" in "$root/"*)fail 'the output must be outside the caller checkout';;esac
[ ! -e "$out" ] && [ ! -L "$out" ] || fail 'the output already exists'
check_checkout() {
 checkout_head=$(sh "$P/git-read.sh" "$root" rev-parse --verify 'HEAD^{commit}') || fail 'cannot resolve the caller checkout'
 [ "$checkout_head" = "$target" ] || fail 'the caller checkout is not the exact release target'
 checkout_status=$(sh "$P/git-read.sh" "$root" status --porcelain --untracked-files=normal) || fail 'cannot inspect the caller checkout'
 [ -z "$checkout_status" ] || fail 'the release target checkout must be clean'
 checkout_repository=$(sh "$P/git-read.sh" "$root" github-repository) || fail 'cannot bind the caller repository'
 SHIPYARD_CHECKED_REPOSITORY=$repository awk -v actual="$checkout_repository" '
  BEGIN{exit !(tolower(actual)==tolower(ENVIRON["SHIPYARD_CHECKED_REPOSITORY"]))}' ||
  fail 'the caller checkout does not belong to the checked repository'
}
check_checkout
w=$(mktemp -d "${TMPDIR:-/tmp}/release-artifact-plan.XXXXXX");pending=
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
sh "$P/snapshot.sh" --root "$root" --out "$w/source" || fail 'cannot capture the release target source'
sh "$P/committed-source.sh" --root "$root" --snapshot "$w/source" --revision "$target" ||
 fail 'the caller source bytes do not match the exact release target'
shasum -a 256 < "$w/source" > "$w/hash";read -r source_digest rest < "$w/hash"
sh "$SELF/release-plan.sh" --root "$root" --context "$context" --require-repository-origin --out "$w/plan" ||
 fail 'source-bound release planning failed'
# spec: scripts/release-plan.sh -- the planner exports observation intent with no execution authority.
SHIPYARD_CHECKED_PRODUCT=$product SHIPYARD_CHECKED_REPOSITORY=$repository SHIPYARD_CHECKED_VERSION=$version \
 SHIPYARD_CHECKED_MODE=$mode awk -F '\t' -v digest="$source_digest" '
 $1=="identity" {identity[$2]=$3}
 END{exit !(identity["product"]==ENVIRON["SHIPYARD_CHECKED_PRODUCT"] &&
   tolower(identity["repository"])==tolower(ENVIRON["SHIPYARD_CHECKED_REPOSITORY"]) &&
   ("x" identity["version"])==("x" ENVIRON["SHIPYARD_CHECKED_VERSION"]) && identity["mode"]==ENVIRON["SHIPYARD_CHECKED_MODE"] &&
   identity["source-snapshot-sha256"]==digest && identity["execution-authority"]=="none")}
' "$w/plan" || fail 'the release plan differs from the checked source, product, repository, tag or mode'
sh "$P/release-phase-inventory.sh" --root "$root" --plan "$w/plan" --phase before-sign --out "$w/phase" ||
 fail 'the declared before-sign inventory is unavailable'
sh "$P/snapshot.sh" --root "$root" --out "$w/after" && cmp -s "$w/source" "$w/after" ||
 fail 'the caller source changed during artifact planning'
check_checkout
pending=$(mktemp "$out.pending.XXXXXX");cp "$w/plan" "$pending"
[ ! -e "$out" ] && [ ! -L "$out" ] || fail 'the output appeared during artifact planning'
# spec: tests/release-inventory-test.sh -- refuse to replace an existing output, including a directory or link.
perl -e 'link $ARGV[0], $ARGV[1] or exit 2' "$pending" "$out" || fail 'cannot publish the verified plan'
