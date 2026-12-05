#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/workflow/model.sh -- current triggers decide main applicability; missing path or PR context cannot prove green.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/workflow-applies.XXXXXX");trap 'rm -rf "$w"' EXIT
S=$here/scripts/policy/workflow/model.sh
sh "$S" read "$here/tests/fixtures/policy/workflows/shipyard--ci.workflow" --revision frozen-ci --out "$w/ci"
check() {
 expected=$1;shift;rc=0
 sh "$S" applicable --model "$w/current" "$@" > "$w/result" || rc=$?
 case "$expected" in cannot-verify) [ "$rc" = 2 ];; *) [ "$rc" = 0 ];; esac || { echo "FAIL: applicability exit $rc";cat "$w/result";exit 1; }
 awk -F '\t' -v want="$expected" '$1=="applicable" && $2==want {ok=1} $1=="end" {end=1} END {exit !(ok && end)}' "$w/result" || { cat "$w/result";exit 1; }
}
cp "$w/ci" "$w/current"
check no --event push --ref refs/heads/main
check yes --event push --ref refs/heads/feature
check yes --event pull_request --ref refs/pull/12/merge --base-ref refs/heads/main
check cannot-verify --event pull_request --ref refs/pull/12/merge
check no --event schedule --ref refs/heads/main
cat > "$w/input" <<'YAML'
on:
  push:
    branches: [main, 'releases/**', '!releases/**-alpha']
    paths: ['src/**', '!src/docs/**', '**/README.md']
  workflow_dispatch:
  schedule:
    - cron: '0 0 * * *'
jobs: {}
YAML
sh "$S" read "$w/input" --revision reviewed --out "$w/filters"
cp "$w/filters" "$w/current"
check cannot-verify --event push --ref refs/heads/main
printf 'src/main.c\n' > "$w/paths"
check yes --event push --ref refs/heads/main --paths "$w/paths"
printf 'src/docs/readme.txt\n' > "$w/paths"
check no --event push --ref refs/heads/main --paths "$w/paths"
printf 'README.md\n' > "$w/paths"
check yes --event push --ref refs/heads/main --paths "$w/paths"
check no --event push --ref refs/heads/releases/1-alpha
check no --event push --ref refs/tags/v1
check cannot-verify --event schedule --ref refs/heads/main
check yes --event schedule --ref refs/heads/main --default-ref refs/heads/main
check no --event schedule --ref refs/heads/other --default-ref refs/heads/main
check yes --event workflow_dispatch --ref refs/heads/other
awk -F '\t' '$1=="identity" && $2=="source-revision" && $3=="reviewed" {ok=1} END {exit !ok}' "$w/result"
cat > "$w/input" <<'YAML'
on:
  push:
    tags: ['v[12].[0-9]+.[0-9]+']
    paths: ['never/**']
jobs: {}
YAML
sh "$S" read "$w/input" --out "$w/tag-model"
cp "$w/tag-model" "$w/current"
check yes --event push --ref refs/tags/v1.12.3
check no --event push --ref refs/heads/main
sed '$d' "$w/tag-model" > "$w/current"
check cannot-verify --event push --ref refs/tags/v1.12.3
printf 'on:\n  workflow_dispatch: invalid\njobs: {}\n' > "$w/input"
sh "$S" read "$w/input" --out "$w/invalid-event"
cp "$w/invalid-event" "$w/current"
check cannot-verify --event workflow_dispatch --ref refs/heads/main
for branch in main old; do
  sh "$here/scripts/policy/remote.sh" workflow-applicable --event pull_request \
    --ref refs/pull/12/merge --default-ref refs/heads/main --base-ref "refs/heads/$branch" \
    < "$here/tests/fixtures/policy/workflows/shipyard--ci.workflow" > "$w/remote"
  expected=no
  [ "$branch" != main ] || expected=yes
  awk -F '\t' -v ref="refs/heads/$branch" -v want="$expected" '
    $1=="identity" && $2=="base-ref" && $3==ref {base=1}
    $1=="applicable" && $2==want {verdict=1}
    END{exit !(base && verdict)}
  ' "$w/remote" || { cat "$w/remote"; exit 1; }
done
printf 'PASS: policy-workflow-applicable\n'
