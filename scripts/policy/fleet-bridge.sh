#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-fleet-bridge-test.sh -- only host Fleet collects credentials; this source-bound bridge audits and never applies or refreshes.
set -eu
case "$0" in */*)self_dir=${0%/*};;*)self_dir=.;;esac
SELF=$(CDPATH='' cd "$self_dir" && pwd -P)
scripts=$(CDPATH='' cd "$SELF/.." && pwd -P)
root=;repo=;out=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--repo)repo=$2;;--out)out=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -n "$out" ] && [ ! -e "$out" ] && [ ! -L "$out" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/fleet-bridge.XXXXXX");pending=
w=$(CDPATH='' cd "$w" && pwd -P)
trap 'rc=$?;rm -rf "$w";[ -z "$pending" ] || rm -f "$pending";exit "$rc"' EXIT
blocked() {
 printf 'fleet-bridge: %s\n' "$1" >&2
 printf 'schema\tshipyard-policy/v1\nidentity\tscope\tfleet-configuration-audit\nidentity\texecution-authority\tnone\nresult\tfleet-configuration\tblocked\t.\tremote audit incomplete\tinspect Fleet configuration diagnostics\nend\t3\n' > "$w/report"
 publish 2
}
publish() {
 status=$1
 sh "$SELF/format.sh" validate "$w/report" || exit 2
 pending=$(mktemp "$out.pending.XXXXXX");cp "$w/report" "$pending"
 ln "$pending" "$out" || exit 2;rm "$pending";pending=
 exit "$status"
}
case "$w/" in "$root/"*)blocked 'temporary workspace is candidate-owned; select a host TMPDIR';;esac
mkdir "$w/tmp"
derived_repo=no
if [ -z "$repo" ];then
 repo=$(sh "$SELF/git-read.sh" "$root" github-repository) || blocked 'use --repo OWNER/REPO when no unique literal GitHub origin is available'
 derived_repo=yes
fi

printf '%s\n' "$repo" | awk '/^[A-Za-z0-9_-][A-Za-z0-9_.-]*\/[A-Za-z0-9_-][A-Za-z0-9_.-]*$/ {ok=1} END{exit !ok}' || blocked 'invalid GitHub repository'
fleet=$(command -v mavergreen-fleet) || blocked 'install host mavergreen-fleet for read-only repository state checks'
case "$fleet" in /*);;*)blocked 'Fleet must be an external absolute host executable';;esac
cursor=$fleet;links=0
while [ -L "$cursor" ];do
 links=$((links+1));[ "$links" -le 40 ] || blocked 'Fleet symlink loop'
 target=$(readlink "$cursor") || blocked 'cannot resolve Fleet'
 case "$target" in /*)cursor=$target;;*)cursor=$(dirname "$cursor")/$target;;esac
done
parent=$(CDPATH='' cd "$(dirname "$cursor")" && pwd -P) || blocked 'cannot resolve Fleet parent'
fleet=$parent/$(basename "$cursor")
case "$fleet" in "$root"/*)blocked 'candidate-owned Fleet cannot receive credentials';;esac
[ -f "$fleet" ] && [ -x "$fleet" ] || blocked 'Fleet executable is unavailable'
trusted_scripts=$scripts
case "$scripts/" in "$root/"*)
 selected_helpers=$(sh "$SELF/helper-digest.sh") || blocked 'selected policy is not a complete regular implementation'
 mkdir "$w/selected-policy"
 cp -pR "$scripts" "$w/selected-policy/scripts" || blocked 'cannot freeze selected policy'
 trusted_scripts=$w/selected-policy/scripts
 [ "$selected_helpers" = "$(sh "$trusted_scripts/policy/helper-digest.sh")" ] &&
 [ "$selected_helpers" = "$(sh "$SELF/helper-digest.sh")" ] || blocked 'selected policy changed while freezing'
 ;;esac
revision=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) || blocked 'source revision is unavailable'
sh "$trusted_scripts/policy/remote.sh" export --root "$root" --repo "$repo" --revision "$revision" > "$w/desired" || blocked 'source configuration requirements are unavailable'
started=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
provider_status=0
(cd "$w" && TMPDIR="$w/tmp/" SHIPYARD_SCRIPTS="$trusted_scripts" "$fleet" --json configure --repo "$repo" --root "$root" --revision "$revision") > "$w/provider.json" 2> "$w/provider-error" || provider_status=$?
ended=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
case "$provider_status" in 0|1);;*)blocked 'Fleet did not complete its audit';;esac
sh "$SELF/structured/read.sh" read-json "$w/provider.json" --out "$w/model" || blocked 'Fleet returned invalid or incomplete JSON'
deferred_contracts=$(awk -F '\t' '$8=="planned" {n++} END{print n+0}' "$SELF/registry.tsv")
awk -v deferred_contracts="$deferred_contracts" -v provider_status="$provider_status" -v started="$started" -v ended="$ended" -f "$SELF/fleet-bridge-read.awk" "$w/desired" "$w/model" > "$w/records" || blocked 'Fleet report did not cover this source and its complete requirements'
sh "$SELF/remote.sh" export --root "$root" --repo "$repo" --revision "$revision" > "$w/after" || blocked 'source configuration changed during audit'
cmp -s "$w/desired" "$w/after" || blocked 'source or selected policy changed during audit'
if [ "$derived_repo" = yes ];then
 current_repo=$(sh "$SELF/git-read.sh" "$root" github-repository) || blocked 'origin identity changed during audit'
 [ "$repo" = "$current_repo" ] || blocked 'origin identity changed during audit'
fi
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
cat "$w/records" >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
status=$(awk -F '\t' '$1=="identity" && $2=="bridge-status" {print $3}' "$w/report")
case "$status" in 0|1|2)publish "$status";;*)blocked 'invalid bridge status';;esac
