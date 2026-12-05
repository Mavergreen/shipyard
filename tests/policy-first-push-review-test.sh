#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/first-push-review.sh -- bind a read-only history review to a clean commit and destination.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-first-push-review.XXXXXX");trap 'rm -rf "$w"' EXIT
repo=$w/repo
policy_fixture "$repo"
git -C "$repo" remote add origin https://github.com/Mavergreen/first-push-fixture.git
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit -qm 'Initialize fixture'
first=$(git -C "$repo" rev-parse HEAD)
printf '%s\n' 'source' > "$repo/source.txt"
git -C "$repo" add source.txt
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit -qm 'Add 100% fixture source'
second=$(git -C "$repo" rev-parse HEAD)
run() {
 sh "$here/scripts/policy/first-push-review.sh" --root "$1" --revision "$2" --ref "$3" --out "$4"
}
run "$repo" "$second" refs/heads/bootstrap "$w/review"
sh "$here/scripts/policy/format.sh" validate "$w/review"
awk -F '\t' -v first="$first" -v second="$second" '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="identity" && $2=="repository" && $3=="Mavergreen/first-push-fixture" {repository++}
 $1=="result" && $2=="first-push-history-commit" {if($3!="pass")bad=1;ids[++count]=$4}
 $1=="result" && $2=="history-first-push-approved" && $3=="blocked" {blocked++}
 END{exit !(count==2 && ids[1]==first && ids[2]==second && authority==1 && repository==1 && blocked==1 && !bad)}
' "$w/review"
grep -qF '100%25 fixture source' "$w/review"
git -C "$repo" replace --graft "$second"
run "$repo" "$second" refs/heads/bootstrap "$w/original"
cmp -s "$w/review" "$w/original"
git -C "$repo" replace -d "$second" > /dev/null
reject() {
 if run "$1" "$2" "$3" "$4" > "$w/error" 2>&1 || [ -e "$4" ];then
  printf 'FAIL: unexpected review for %s\n' "$4";exit 1
 fi
}
reject "$repo" "$first" refs/heads/bootstrap "$w/stale"
reject "$repo" "$second" refs/heads/a..b "$w/bad-ref"
printf '%s\n' 'uncommitted' >> "$repo/source.txt"
reject "$repo" "$second" refs/heads/bootstrap "$w/dirty"
git -C "$repo" checkout -q -- source.txt
git clone -q --depth 1 "file://$repo" "$w/shallow"
git -C "$w/shallow" remote set-url origin https://github.com/Mavergreen/first-push-fixture.git
reject "$w/shallow" "$second" refs/heads/bootstrap "$w/incomplete"
git -C "$repo" checkout -qb fixup "$second"
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit -q --allow-empty -m 'fixup! Add 100% fixture source'
fixup=$(git -C "$repo" rev-parse HEAD)
reject "$repo" "$fixup" refs/heads/bootstrap "$w/unfolded"
git -C "$repo" checkout -qb side "$first"
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit -q --allow-empty -m 'Side commit'
git -C "$repo" -c user.email=fixture@example.invalid -c user.name=Fixture merge -q --no-ff -m 'Merge on side' "$second"
merge=$(git -C "$repo" rev-parse HEAD)
reject "$repo" "$merge" refs/heads/bootstrap "$w/merge"
[ "$(git -C "$repo" rev-parse HEAD)" = "$merge" ]
printf 'PASS: policy-first-push-review\n'
