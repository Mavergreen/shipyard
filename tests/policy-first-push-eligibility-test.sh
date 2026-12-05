#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/history-first-push-approved.md -- bind a supplied explicit maintainer decision to a fresh genuine history review.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/first-push-eligibility.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=$w/repo
policy_fixture "$repo"
repository=Mavergreen/first-push-fixture
git -C "$repo" remote add origin "https://github.com/$repository.git"
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit -qm 'Start fixture'
root_commit=$(git -C "$repo" rev-parse HEAD)
printf '%s\n' 'source' > "$repo/source"
git -C "$repo" add source
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit -qm 'Add source'
revision=$(git -C "$repo" rev-parse HEAD)
ref=refs/heads/bootstrap%review
sh "$here/scripts/policy/first-push-review.sh" --root "$repo" --revision "$revision" --ref "$ref" --out "$w/review"
sha=$(shasum -a 256 < "$w/review");proposal=${sha%% *}
decision=$w/decision.tsv
{
 printf 'schema\tshipyard-first-push-approval/v1\n'
 printf 'identity\trepository\t%s\nidentity\tref\trefs/heads/bootstrap%%25review\n' "$repository"
 printf 'identity\trevision\t%s\nidentity\tproposal-sha256\t%s\n' "$revision" "$proposal"
 printf 'identity\tmaintainer-login\tFixtureMaintainer\nidentity\tmaintainer-id\t321\n'
 printf 'identity\tdecision\tapprove-first-push\nend\t7\n'
} > "$decision"
run() {
  wanted=$1;shift
  rc=0
  sh "$here/scripts/policy/first-push-eligibility.sh" --root "$repo" --revision "$1" --ref "$2" \
    --maintainer "$3" --maintainer-id "$4" --decision "$5" > "$w/report" 2> "$w/error" || rc=$?
  [ "$rc" = "$wanted" ] || { cat "$w/report" "$w/error";printf 'FAIL: got %s, wanted %s\n' "$rc" "$wanted";exit 1; }
}
approve() { run "$1" "$revision" "$ref" FixtureMaintainer 321 "$2"; }
approve 0 "$decision"
sh "$here/scripts/policy/format.sh" validate "$w/report"
awk -F '\t' -v repo="$repository" -v proposal="$proposal" -v revision="$revision" '
 $1=="identity" && $2=="approval-provenance" && $3=="supplied" {supplied++}
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="proposal-sha256" && $3==proposal {review++}
 $1=="identity" && $2=="revision" && $3==revision {source++}
 $1=="result" && $2=="history-first-push-approved" && $3=="pass" && $4==repo {result++}
 END{exit !(supplied==1 && authority==1 && review==1 && source==1 && result==1)}
' "$w/report"
run 2 "$revision" refs/heads/bootstrap-other FixtureMaintainer 321 "$decision"
run 2 "$revision" "$ref" DifferentMaintainer 321 "$decision"
run 2 "$revision" "$ref" FixtureMaintainer 654 "$decision"
run 2 "$root_commit" "$ref" FixtureMaintainer 321 "$decision"
sed 's/approve-first-push/review-first-push/' "$decision" > "$w/undecided"
approve 2 "$w/undecided"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="maintainer-id" {$3="0321"} {print}' "$decision" > "$w/wrong-id"
approve 2 "$w/wrong-id"
sed '$d' "$decision" > "$w/duplicate"
printf 'identity\tdecision\tapprove-first-push\nend\t8\n' >> "$w/duplicate"
approve 2 "$w/duplicate"
cp "$decision" "$repo/.git/decision.tsv"
approve 2 "$repo/.git/decision.tsv"
ln -s "$decision" "$w/linked-decision"
approve 2 "$w/linked-decision"
git -C "$repo" remote set-url origin https://github.com/Mavergreen/changed-first-push.git
approve 2 "$decision"
[ "$(git -C "$repo" rev-parse HEAD)" = "$revision" ]
[ -z "$(git -C "$repo" status --porcelain)" ]
printf 'PASS: policy-first-push-eligibility\n'
