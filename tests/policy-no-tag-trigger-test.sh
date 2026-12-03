#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/no-tag-trigger.md -- actual push tag filters and unfiltered push triggers fail in every workflow, with no prose or comment substitute.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/no-tag-trigger.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows"
file=$r/.github/workflows/ci.yml
checker=$here/scripts/policy-check.sh
run() {
 want=$1;verdict=$2;rc=0
 sh "$checker" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: tag trigger exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="no-tag-trigger" && $3==want {n++} END{exit !n}' "$w/report" || { echo "FAIL: missing tag trigger $verdict";exit 1; }
}
printf "on: {push: {tags: ['*-mavericks.*']}}\njobs: {}\n" > "$file"
git -C "$r" add .github/workflows/ci.yml
run 1 fail
for trigger in 'push' '[push, workflow_dispatch]' '{push: null}' '{push: {}}' '{push: {paths: [src/**]}}' "{push: {tags-ignore: ['*']}}" "{push: {branches: [main], tags: ['v*']}}";do
 printf 'on: %s\njobs: {}\n' "$trigger" > "$file"
 run 1 fail
done
for trigger in 'workflow_dispatch' '[pull_request, workflow_dispatch]' '{push: {branches: [main]}}' "{push: {branches-ignore: ['private/**']}}";do
 printf 'on: %s\njobs: {}\n' "$trigger" > "$file"
 run 0 pass
done
cat > "$file" <<'WORKFLOW'
# on: {push: {tags: [fake]}}
on:
  push: {branches: [main]}
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - run: 'echo "on: {push: {tags: [example]}}"'
WORKFLOW
run 0 pass
printf 'on:\n  push: {branches: &branches [main]}\n  pull_request: {branches: *branches}\njobs: {}\n' > "$file"
run 2 blocked
for trigger in 'true' '[]' '{push: {branches: []}}' '{push: {branches: [main], branches-ignore: [other]}}' '{push: {frogs: [main]}}';do
 printf 'on: %s\njobs: {}\n' "$trigger" > "$file"
 run 2 blocked
done
printf 'on: {push: {branches: [main]}}\njobs: {}\n' > "$file"
printf 'on: {push: {tags: [v*]}}\njobs: {}\n' > "$r/.github/workflows/second.yaml"
run 1 fail
rm "$r/.github/workflows/second.yaml"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --export-manifest "$w/export" --format records > "$w/export-report" 2> "$w/error" || rc=$?
[ "$rc" = 0 ] || { echo 'FAIL: source export tag query';exit 1; }
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/snapshot"
printf 'on: push\n' > "$file"
sh "$here/scripts/policy/rules/workflow.sh" no-tag-trigger --root "$r" --snapshot "$w/snapshot" --kind product > "$w/report"
awk -F '\t' '$1=="result" && $2=="no-tag-trigger" {n++;if($3!="blocked")bad=1} END{exit bad || !n}' "$w/report" || { echo 'FAIL: changed tag source not blocked';exit 1; }
printf 'on: {push: {branches: [main]}}\njobs: {}\n' > "$file"
cp -R "$here/scripts" "$w/fault-scripts"
printf '# failed producer emits no observation\n' > "$w/fault-scripts/policy/workflow/no-tag-trigger.awk"
checker=$w/fault-scripts/policy-check.sh
run 2 blocked
printf 'BEGIN {print ""}\n' > "$w/fault-scripts/policy/workflow/no-tag-trigger.awk"
run 2 blocked
checker=$here/scripts/policy-check.sh
git -C "$r" add .github/workflows/ci.yml
git -C "$r" rm -q --cached .github/workflows/ci.yml;rm "$file"
run 0 not-applicable
printf 'PASS: policy-no-tag-trigger\n'
