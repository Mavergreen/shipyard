#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-remote-test.sh -- export only complete source-bound declarations through trusted native readers.
set -eu
[ $# = 7 ] && [ "$2" = --root ] && [ "$4" = --repo ] && [ "$6" = --revision ] || exit 2
version=$1;root=$3;repo=$5;revision=$7
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
# spec: tests/policy-remote-test.sh -- every consumer exports the whole repository context; a subtree cannot omit workflow capabilities.
root=$(CDPATH='' cd "$root" && pwd -P) || exit 2
repository_root=$(sh "$SELF/git-read.sh" "$root" rev-parse --show-toplevel) || exit 2
repository_root=$(CDPATH='' cd "$repository_root" && pwd -P) || exit 2
[ "$root" = "$repository_root" ] || { echo 'policy-remote: configuration requires the complete Git repository root' >&2;exit 2; }
printf '%s\n' "$repo" | awk '/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/ {ok=1} END{exit !ok}' || exit 2
actual=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) || exit 2
[ "$revision" != HEAD ] || revision=$actual
printf '%s\n' "$revision" | awk 'length($0)==40 && /^[0-9a-f]+$/ {ok=1} END{exit !ok}' || exit 2
[ "$actual" = "$revision" ] || { echo 'policy-remote: source revision mismatch' >&2;exit 2; }
w=$(mktemp -d "${TMPDIR:-/tmp}/remote-export.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
sh "$SELF/../required-checks.sh" "$root" > "$w/checks" || exit 2
sh "$SELF/workflow/model.sh" capabilities --root "$root" --snapshot "$w/source" --out "$w/capabilities" || exit 2
# spec: scripts/policy/remote.sh -- Check names remain declarations; evaluator blocks until producer trust is established.
printf 'declared-contexts\n' > "$w/check-declaration"
cat "$w/checks" >> "$w/check-declaration"
shasum -a 256 < "$w/check-declaration" > "$w/hash";read -r checks rest < "$w/hash"
sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/source" "$w/after" || { echo 'policy-remote: source changed during export' >&2;exit 2; }
shasum -a 256 < "$w/source" > "$w/hash";read -r source rest < "$w/hash"
printf 'schema\tshipyard-remote/v1\nidentity\tkind\tdesired\nidentity\tpolicy-version\t%s\nidentity\trepository\t%s\nidentity\tsource-revision\t%s\nidentity\tsource-sha256\t%s\n' "$version" "$repo" "$revision" "$source"
printf 'desired\tgithub-automerge\t%s\tgithub-automerge\ttrue\trepository\t%s\n' "$repo" "$revision"
printf 'desired\tgithub-required-checks\t%s\tgithub-required-checks\t%s\trepository\t%s\n' "$repo" "$checks" "$revision"
printf 'desired\tgithub-actions-policy\t%s\tgithub-actions-policy\tread-no-approve\trepository\t%s\n' "$repo" "$revision"
printf 'desired\tgithub-topics\t%s\tgithub-topics\tvalid\trepository\t%s\n' "$repo" "$revision"
awk -F '\t' -v repo="$repo" -v revision="$revision" '$1=="requirement" {print "desired\t" $2 "\t" repo "\t" $2 "\t" $3 "\trepository\t" revision}' "$w/capabilities"
extra=$(awk -F '\t' '$1=="requirement" {n++} END{print n+0}' "$w/capabilities")
printf 'end\t%s\n' "$((9+extra))"
