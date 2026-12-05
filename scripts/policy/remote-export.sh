#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-remote-test.sh -- export only complete source-bound declarations through trusted native readers.
set -eu
[ $# = 7 ] && [ "$2" = --root ] && [ "$4" = --repo ] && [ "$6" = --revision ] || exit 2
version=$1;root=$3;repo=$5;revision=$7
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd)
# spec: tests/policy-remote-test.sh -- every consumer exports the whole repository context; a subtree cannot omit workflow capabilities.
root=$(sh "$SELF/repository-root.sh" "$root") || exit 2
printf '%s\n' "$repo" | awk -v github_repository_query=name -f "$SELF/github-repository.awk" > /dev/null || exit 2
actual=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) || exit 2
[ "$revision" != HEAD ] || revision=$actual
printf '%s\n' "$revision" | awk 'length($0)==40 && /^[0-9a-f]+$/ {ok=1} END{exit !ok}' || exit 2
[ "$actual" = "$revision" ] || { echo 'policy-remote: source revision mismatch' >&2;exit 2; }
w=$(mktemp -d "${TMPDIR:-/tmp}/remote-export.XXXXXX");trap 'rm -rf "$w"' EXIT
sh "$SELF/snapshot.sh" --root "$root" --out "$w/source" || exit 2
sh "$SELF/../required-checks.sh" --snapshot "$w/source" "$root" > "$w/checks" || exit 2
sh "$SELF/workflow/model.sh" capabilities --root "$root" --snapshot "$w/source" --out "$w/capabilities" || exit 2
# spec: scripts/policy/remote.sh -- Check names remain declarations; evaluator blocks until producer trust is established.
printf 'declared-contexts\n' > "$w/check-declaration"
cat "$w/checks" >> "$w/check-declaration"
shasum -a 256 < "$w/check-declaration" > "$w/hash";read -r checks rest < "$w/hash"
# spec: tests/policy-remote-contract-test.sh -- an empty context list alone does not prove absence of workflow source.
if [ ! -s "$w/checks" ];then
 GIT_NO_REPLACE_OBJECTS=1 sh "$SELF/git-read.sh" "$root" ls-tree -rz "$revision" -- .github/workflows > "$w/workflow-tree" || exit 2
 if [ ! -s "$w/workflow-tree" ] &&
    awk -F '\t' '$1=="subject" && $2~/^[.]github(\/workflows(\/|$)|$)/ {found=1} END{exit found}' "$w/source";then
  checks=no-workflows-at-selected-revision
 fi
fi
sh "$SELF/snapshot.sh" --root "$root" --out "$w/after" || exit 2
cmp -s "$w/source" "$w/after" || { echo 'policy-remote: source changed during export' >&2;exit 2; }
shasum -a 256 < "$w/source" > "$w/hash";read -r source rest < "$w/hash"
printf 'schema\tshipyard-remote/v1\nidentity\tkind\tdesired\nidentity\tpolicy-version\t%s\nidentity\trepository\t%s\nidentity\tsource-revision\t%s\nidentity\tsource-sha256\t%s\n' "$version" "$repo" "$revision" "$source"
printf 'desired\tautomerge-enabled\t%s\tgithub-automerge\ttrue\trepository\t%s\n' "$repo" "$revision"
printf 'desired\trepo-public\t%s\tgithub-repository-visibility\tpublic\trepository\t%s\n' "$repo" "$revision"
printf 'desired\tgithub-required-checks\t%s\tgithub-required-checks\t%s\trepository\t%s\n' "$repo" "$checks" "$revision"
# spec: tests/policy-remote-contract-test.sh -- the read-only settings audit keeps exact declared labels alongside the producer digest.
declared_contexts=$(sh "$SELF/format.sh" encode < "$w/checks") || exit 2
printf 'desired\tremote-audit\t%s\tgithub-required-checks\tdeclared-contexts:%s\trepository\t%s\n' "$repo" "$declared_contexts" "$revision"
printf 'desired\torg-secret-only\t%s\tgithub-organization-secret-shadowing\tMAVERICKS_VM_KEY,PINS_BOT_PRIVATE_KEY,SPARKLE_PRIVATE_KEY\trepository\t%s\n' "$repo" "$revision"
printf 'desired\tgithub-actions-policy\t%s\tgithub-actions-policy\tread-no-approve\trepository\t%s\n' "$repo" "$revision"
topic_rules=0
for rule in github-topics repository-family-topics repository-kind-topic repository-topic-validity repository-topics-exemption repository-subject-topics;do
 printf 'desired\t%s\t%s\tgithub-topics\tvalid\trepository\t%s\n' "$rule" "$repo" "$revision"
 topic_rules=$((topic_rules+1))
done
awk -F '\t' -v repo="$repo" -v revision="$revision" '$1=="requirement" {print "desired\t" $2 "\t" repo "\t" $2 "\t" $3 "\trepository\t" revision}' "$w/capabilities"
settled=0
if grep -qx ingredients-settled "$w/checks";then
 printf 'desired\tsettled-required\t%s\tgithub-required-checks\tingredients-settled\trepository\t%s\n' "$repo" "$revision"
 settled=1
fi
extra=$(awk -F '\t' '$1=="requirement" {n++} END{print n+0}' "$w/capabilities")
printf 'end\t%s\n' "$((11+topic_rules+extra+settled))"
