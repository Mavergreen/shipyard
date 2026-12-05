#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/workflow.sh -- actual release wrapper commands need committed checkout source.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-version-wrapper.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows" "$r/build"
cat > "$w/workflow" <<'YAML'
on: workflow_dispatch
jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - uses: actions/checkout@v7
        with: {path: subproject, fetch-depth: 0, persist-credentials: false}
      - name: Demonstrates sh build/version.sh
        run: |
          # sh build/version.sh auto
          echo 'sh build/version.sh auto'
          otool -L sample.dylib
YAML
release=$r/.github/workflows/version.yml
cp "$w/workflow" "$release"
diagnostic() {
 awk -F '\t' '$1=="result" && ($2=="version-wrapper-tracked" || $3~/^(fail|blocked)$/)' "$w/report"
 cat "$w/error"
}
run() {
 want=$1;expected=$2;name=$3
 git -C "$r" add .github .gitignore
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: $name returned $rc expected $want";diagnostic;exit 1; }
 awk -F '\t' -v verdict="$expected" '$1=="result" && $2=="version-wrapper-tracked" && $3==verdict {n++}
 END{exit n!=1}' "$w/report" || { echo "FAIL: $name did not report $expected";diagnostic;exit 1; }
}
run 0 not-applicable prose-alone
cat >> "$release" <<'YAML'
          tag="$(sh -e ./build/version.sh auto)"
          printf '%s\n' "$tag"
YAML
printf '\n/build/\n' >> "$r/.gitignore"
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
cat > "$r/build/version.sh" <<'SH'
#!/bin/sh
# platform: host-agnostic
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$SELF/.." && pwd)"; export MAVERICKS_ROOT
. "$SELF/msc.sh"
exec sh "$SHIPYARD/version.sh" "$@"
SH
run 1 fail ignored-local-wrapper
git -C "$r" add -f build/version.sh build/msc.sh
run 0 pass committed-wrapper
git -C "$r" rm -fq build/version.sh
cp "$w/workflow" "$release"
cat >> "$release" <<'YAML'
      - run: sh build/version.sh auto
        working-directory: subproject
YAML
run 0 not-applicable unrelated-working-directory
sed 's/working-directory: subproject/working-directory: ${{ matrix.source }}/' "$release" > "$w/dynamic"
cp "$w/dynamic" "$release"
run 2 blocked unresolved-working-directory
cp "$w/workflow" "$release"
cat >> "$release" <<'YAML'
      - run: |
          cd subproject || exit 1
          sh build/version.sh auto
YAML
run 2 blocked shell-relative-working-directory
grep -q 'cannot establish the shell or working directory' "$w/report"
printf 'PASS: policy-version-wrapper-tracked\n'
