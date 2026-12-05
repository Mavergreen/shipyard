#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-scaffold-drift-test.sh -- tracked scaffold manifests select the shared native owned-file check.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = scaffold-drift ] || exit 2
shift
root=;snapshot=
while [ $# -gt 0 ];do
 [ $# -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
manifest=.shipyard-scaffold.tsv
result() {
  message=$(printf '%s' "$2" | sh "$SELF/format.sh" encode) || exit 2
  printf 'schema\tshipyard-policy/v1\nresult\tscaffold-drift\t%s\t%s\t%s\t%s\nend\t1\n' "$1" "$manifest" "$message" "$3"
}
declarations=$(awk -F '\t' -v manifest="$manifest" '$1=="subject" && $2==manifest {n++} END{print n+0}' "$snapshot") || exit 2
if [ "$declarations" = 0 ] && [ ! -e "$root/$manifest" ] && [ ! -L "$root/$manifest" ];then
 result not-applicable 'no scaffold manifest is declared in this source' '-'
 exit 0
fi
evidence_root=$root
. "$SELF/test-evidence-library.sh"
evidence_prepare_path || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-scaffold.XXXXXX");trap 'rm -rf "$w"' EXIT
status=0
env -i PATH="$trusted_path" LC_ALL=C TMPDIR="$w" sh "$SELF/../shipyard-scaffold.sh" --check "$root" --snapshot "$snapshot" > "$w/check" 2> "$w/error" || status=$?
mode=$(awk -F '\t' '$1=="identity" && $2=="mode" {print $3}' "$snapshot")
set -- --root "$root" --out "$w/current"
case "$mode" in git);;export)set -- "$@" --export-manifest "$snapshot";;*)exit 2;;esac
if ! sh "$SELF/snapshot.sh" "$@" || ! cmp -s "$snapshot" "$w/current";then
 result blocked 'source changed or could not be captured during the scaffold check' 'check a fresh complete source snapshot'
elif [ "$status" = 0 ] && awk -F '\t' '
 NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-scaffold-result/v1")bad=1;next}
 NR==8 {if(NF!=2 || $1!="end" || $2!="6")bad=1;next}
 {if(NF!=3 || $1!="identity" || seen[$2]++)bad=1;identity[$2]=$3}
 END {
  exit bad || NR!=8 || identity["operation"]!="check" ||
   identity["kind"]!~/^(outside-upstream|own-upstream|no-pkg|shared-port)$/ ||
   identity["short"]!~/^[a-z0-9][a-z0-9-]*$/ || identity["scope"]!="initialization" ||
   identity["execution-authority"]!="none" || identity["adoption-readiness"]!="incomplete"
 }
' "$w/check";then
 result pass 'owned scaffold files match the shared generator' '-'
elif [ "$status" = 1 ] && [ ! -s "$w/check" ] && [ -s "$w/error" ];then
 result fail "$(cat "$w/error")" 'restore the shared scaffold representation for the declared product'
else
 result blocked 'shared scaffold check could not validate source-bound owned files' 'restore a valid tracked scaffold manifest and complete regular source'
fi
