#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-bootstrap-before-main-test.sh -- match a fresh supplied Fleet before-main observation to a complete committed workflow inventory.
set -eu
LC_ALL=C;GIT_NO_REPLACE_OBJECTS=1;export LC_ALL GIT_NO_REPLACE_OBJECTS
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
[ "$#" = 11 ] && [ "$2:$4:$6:$8:${10}" = --root:--repo:--ref:--revision:--readback-sha256 ] || exit 2
policy_sha=$1;root=$3;ref=$7;revision=$9;expected_sha=${11}
repository=$(printf '%s\n' "$5" | awk -v github_repository_query=name -f "$SELF/github-repository.awk") || exit 2
case "$revision:$expected_sha" in *[!0-9a-f:]*)exit 2;;esac
[ "${#revision}" = 40 ] && [ "${#expected_sha}" = 64 ] || exit 2
case "$ref" in refs/heads/main)exit 2;;refs/heads/?*);;*)exit 2;;esac
sh "$SELF/git-read.sh" "$root" proposed-branch-ref "$ref" || exit 2
encoded_ref=$(printf '%s' "$ref" | sh "$SELF/format.sh" encode) || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/bootstrap-report.XXXXXX")
trap 'rm -rf "$w"' EXIT
digest() { sum=$(shasum -a 256 < "$1") || return 2;printf '%s\n' "${sum%% *}"; }
cat > "$w/input"
input_sha=$(digest "$w/input")
inventory_sha=-;repository_id=-;collected=-
report() {
 {
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tsupplied-pre-main-bootstrap-report\n'
  printf 'identity\texecution-authority\tnone\nidentity\tobservation-provenance\tsupplied-fleet-report\n'
  printf 'identity\trepository\t%s\nidentity\tref\t%s\nidentity\trevision\t%s\n' "$repository" "$encoded_ref" "$revision"
  printf 'identity\trepository-id\t%s\nidentity\tcollection-finished-epoch\t%s\n' "$repository_id" "$collected"
  printf 'identity\treadback-sha256\t%s\nidentity\tworkflow-inventory-sha256\t%s\nidentity\tpolicy-sha256\t%s\n' "$input_sha" "$inventory_sha" "$policy_sha"
  printf 'result\trepo-bootstrap-branch\t%s\t%s\t%s\t%s\nend\t12\n' "$1" "$repository" "$2" "$3"
 } > "$w/report"
 sh "$SELF/format.sh" validate "$w/report" || exit 2
 cat "$w/report" || exit 2
 [ "$1" = pass ] || exit 2
}
blocked() { report blocked "$1" 'collect a current matching before-main push observation'; }
current_source() {
 actual=$(sh "$SELF/git-read.sh" "$root" github-repository) || return 2
 actual_revision=$(sh "$SELF/git-read.sh" "$root" rev-parse --verify HEAD) || return 2
 changes=$(sh "$SELF/git-read.sh" "$root" status --porcelain --untracked-files=no) || return 2
 [ "$(printf '%s' "$actual" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$repository" | tr '[:upper:]' '[:lower:]')" ] &&
 [ "$revision" = "$actual_revision" ] && [ -z "$changes" ]
}
[ "$input_sha" = "$expected_sha" ] || blocked 'the supplied Fleet bootstrap report digest differs'
if ! sh "$SELF/structured/read.sh" read-json "$w/input" --out "$w/model" ||
   ! awk -f "$SELF/structured/validate.awk" "$w/model" ||
   ! sh "$SELF/structured/bind-source.sh" "$w/model" "$w/input" json;then
 blocked 'the supplied Fleet bootstrap report is unavailable or malformed'
fi
validate() {
 now=$(date -u +%s) || return 2
 BOOTSTRAP_REPO=$repository BOOTSTRAP_REF=$encoded_ref \
 awk -v phase="$1" -v revision="$revision" -v now="$now" \
  -f "$SELF/bootstrap-report.awk" "$w/inventory" "$w/model"
}
: > "$w/inventory"
if ! validate header > "$w/header";then blocked "$(cat "$w/header")";fi
tab=$(printf '\t')
IFS="$tab" read -r default_encoded repository_id collected < "$w/header" || exit 2
default_ref=$(printf '%s' "$default_encoded" | sh "$SELF/format.sh" decode) || exit 2
case "$default_ref" in
 refs/heads/?*)sh "$SELF/git-read.sh" "$root" proposed-branch-ref "$default_ref" ||
  blocked 'the before-main branch samples name an invalid default branch';;
 *)blocked 'the before-main branch samples do not name a default branch';;
esac
current_source || blocked 'local checkout does not match the clean repository and bootstrap revision'
# spec: tests/policy-bootstrap-before-main-test.sh -- enumerate the raw committed tree so unusual filenames and symlinks cannot hide workflows.
sh "$SELF/git-read.sh" "$root" ls-tree -rz "$revision" -- .github/workflows/ > "$w/tree" ||
 blocked 'the committed workflow inventory is unavailable'
if ! perl -0ne '
 chomp; my ($mode,$type,$digest,$path) = /\A([0-7]+) (\w+) ([0-9a-f]+)\t(.*)\z/s;
 die "invalid tree record\n" unless defined $path;
 next unless $path =~ m{\A[.]github/workflows/[^/]*[.]ya?ml\z}s;
 die "unsupported committed workflow\n" unless $type eq "blob" &&
   ($mode eq "100644" || $mode eq "100755") && $path =~ m{\A[.]github/workflows/[A-Za-z0-9_.-]+[.]ya?ml\z};
 print "$path\n";
 ' "$w/tree" > "$w/paths";then
 blocked 'the committed workflow inventory contains an unsupported source'
fi
while IFS= read -r workflow;do
 rm -f "$w/workflow-model"
 if ! sh "$SELF/git-read.sh" "$root" show "$revision:$workflow" > "$w/workflow" ||
    ! sh "$SELF/workflow/model.sh" read "$w/workflow" --out "$w/workflow-model" ||
    ! sh "$SELF/workflow/model.sh" applicable --model "$w/workflow-model" \
     --event push --ref "$ref" --default-ref "$default_ref" > "$w/decision";then
  blocked 'a committed workflow has unavailable push applicability'
 fi
 decision=$(awk -F '\t' '$1=="applicable" && $2~/^(yes|no)$/ {print $2;n++} END{exit n!=1}' "$w/decision") ||
  blocked 'a committed workflow has unresolved push applicability'
 workflow_sha=$(digest "$w/workflow")
 printf '%s\t%s\t%s\n' "$workflow" "$workflow_sha" "$decision" >> "$w/inventory"
done < "$w/paths"
inventory_sha=$(digest "$w/inventory")
current_source || blocked 'the source checkout changed during verification'
if ! validate header > "$w/final-header";then blocked "$(cat "$w/final-header")";fi
cmp -s "$w/header" "$w/final-header" || blocked 'the supplied branch observation changed during verification'
if ! validate workflows > "$w/verdict";then blocked "$(cat "$w/verdict")";fi
report pass 'supplied current branch snapshots and applicable pre-main push workflows succeeded' '-'
