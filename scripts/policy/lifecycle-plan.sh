#!/bin/sh
# platform: host-agnostic
# spec: tests/lifecycle-preflight-test.sh -- prepare source-bound proposals from fresh metadata without hooks or execution authority.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ $# = 10 ] && [ "$1" = --root ] && [ "$3" = --operation ] && [ "$5" = --repo ] && [ "$7" = --repository-id ] && [ "$9" = --ref ] || exit 2
root=$2;operation=$4;repository=$6;repository_id=$8;ref=${10}
case "$operation" in setup)scope=github-setup;;push)scope=git-push;;release)scope=release-publish;;review)scope=review-record;;*)exit 2;;esac
# spec: tests/lifecycle-preflight-test.sh -- Arguments are protocol fields, never shell or product code.
for value in "$repository" "$repository_id" "$ref";do
 encoded=$(printf '%s' "$value" | sh "$SELF/format.sh" encode) || exit 2
 [ "$encoded" = "$value" ] || exit 2
done
w=$(mktemp -d "${TMPDIR:-/tmp}/lifecycle-plan.XXXXXX");trap 'rm -rf "$w"' EXIT
code=$(sh "$SELF/helper-digest.sh") || exit 2
cat > "$w/observed"
tr -d '\000' < "$w/observed" > "$w/nonul";cmp -s "$w/observed" "$w/nonul" || exit 2
base=$(awk -F '\t' '$1=="identity" && $2=="revision" {v=$3;n++} END{if(n!=1)exit 2;print v}' "$w/observed") || exit 2
revision=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) || exit 2
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
shasum -a 256 < "$w/source" > "$w/hash";read -r snapshot rest < "$w/hash"
{
 printf 'schema\tshipyard-lifecycle-proposal/v1\n'
 printf 'identity\toperation\t%s\nidentity\trepository\t%s\nidentity\trepository-id\t%s\nidentity\tref\t%s\n' "$operation" "$repository" "$repository_id" "$ref"
 printf 'identity\tbase-revision\t%s\nidentity\trevision\t%s\nidentity\tsnapshot-sha256\t%s\nidentity\tmutation-scope\t%s\nend\t8\n' "$base" "$revision" "$snapshot" "$scope"
} > "$w/proposal"
rc=0
sh "$SELF/../lifecycle-preflight.sh" --operation "$operation" --root "$root" --observed "$w/observed" --proposal "$w/proposal" --out "$w/report" || rc=$?
case "$rc" in 0|1|2);;*)exit 2;;esac
[ -f "$w/report" ] || exit 2
sh "$SELF/format.sh" validate "$w/report" || exit 2
[ "$code" = "$(sh "$SELF/helper-digest.sh")" ] || exit 2
cat "$w/report"
exit "$rc"
