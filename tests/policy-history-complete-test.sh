#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/workflow.sh -- history-reading version calls are tied to the earlier checkout they read.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-history-complete.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github/workflows" "$r/build"
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
printf '1.2.3\n' > "$r/UPSTREAM_VERSION"
cat > "$r/build/version.sh" <<'SH'
#!/bin/sh
# platform: host-agnostic
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$SELF/.." && pwd)"; export MAVERICKS_ROOT
MAVERICKS_UPSTREAM_FILE="$MAVERICKS_ROOT/UPSTREAM_VERSION"; export MAVERICKS_UPSTREAM_FILE
. "$SELF/msc.sh"
exec sh "$SHIPYARD/version.sh" "$@"
SH
cat > "$w/complete" <<'YAML'
on: workflow_dispatch
jobs:
  version:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with:
          path: .caller
          fetch-depth: 0
          persist-credentials: false
      - uses: actions/checkout@v7
        with:
          path: .shipyard
          fetch-depth: 1
          persist-credentials: false
      - name: The helper and the source are separate checkouts
        run: |
          echo 'sh .shipyard/scripts/release-version.sh --root unknown'
          case named in
            scripts/release-version.sh) printf '%s\n' 'example pattern' ;;
          esac
          version="$(sh .shipyard/scripts/release-version.sh --root .caller --product unit)"
  local-version:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {fetch-depth: 0, persist-credentials: false}
      - run: sh build/version.sh auto
YAML
# spec: scripts/policy/workflow/history-checkouts.awk -- a checked-out helper
#       in an independent path cannot repair an earlier shallow caller.
cat > "$w/ordinary-history" <<'YAML'
on: workflow_dispatch
jobs:
  version:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {path: .caller, fetch-depth: 1, persist-credentials: false}
      - uses: actions/checkout@v7
        with: {path: .shipyard, fetch-depth: 0, persist-credentials: false}
      - run: sh .shipyard/scripts/release-version.sh --root .caller --product unit
YAML
ordinary_history() {
  sh "$here/scripts/policy/workflow/legacy-presence.sh" --shallow-history-evidence "$1" > "$w/ordinary-report"
}
ordinary_history "$w/ordinary-history"
grep -q "$(printf 'fact\tversion-history-shallow\t')" "$w/ordinary-report" || {
  echo 'FAIL: ordinary history accepted a shallow caller with a separate helper checkout';exit 1
}
sed 's/path: .caller, fetch-depth: 1/path: .caller, fetch-depth: 0/' "$w/ordinary-history" > "$w/ordinary-complete"
ordinary_history "$w/ordinary-complete"
if grep -q 'version-history-shallow' "$w/ordinary-report";then
  echo 'FAIL: ordinary history rejected a complete caller with a separate helper checkout';exit 1
fi
sed 's|path: .shipyard, fetch-depth: 0|path: .caller/nested, fetch-depth: 0|' "$w/ordinary-history" > "$w/ordinary-overlap"
ordinary_history "$w/ordinary-overlap"
if grep -q 'version-history-shallow' "$w/ordinary-report";then
  echo 'FAIL: ordinary history treated overlapping checkouts as independent';exit 1
fi
awk '/- run: sh/ {print "      - run: git -C .caller fetch --unshallow"} {print}' \
  "$w/ordinary-history" > "$w/ordinary-repair"
ordinary_history "$w/ordinary-repair"
if grep -q 'version-history-shallow' "$w/ordinary-report";then
  echo 'FAIL: ordinary history ignored a possible explicit history repair';exit 1
fi

run() {
 want=$1;expected=$2;name=$3
 git -C "$r" add -A
 rc=0;sh "$here/scripts/policy-check.sh" --root "$r" --format records > "$w/report" 2> "$w/error" || rc=$?
 if [ "$rc" != "$want" ] || ! awk -F '\t' -v expected="$expected" '
  $1=="result" && $2=="history-complete" && $3==expected && $4~/^[.]github\/workflows\/ci[.]yml(:[0-9]+)?$/ {n++}
  END{exit n<1}
 ' "$w/report";then
  awk -F '\t' '$1=="result" && ($2=="history-complete" || $3~/^(fail|blocked)$/)' "$w/report"
  cat "$w/error";printf 'FAIL: %s expected %s (%s), got %s\n' "$name" "$expected" "$want" "$rc";exit 1
 fi
}
cp "$w/complete" "$r/.github/workflows/ci.yml"
run 0 pass separate-helper-checkout
awk '!changed && /fetch-depth: 0/ {sub(/fetch-depth: 0/,"fetch-depth: 1");changed=1} {print}' "$w/complete" > "$w/shallow"
cp "$w/shallow" "$r/.github/workflows/ci.yml"
run 1 fail caller-shallow
awk '/      - name: The helper/ {
 print "      - uses: actions/checkout@v7"
 print "        with: {path: .caller, fetch-depth: 1, persist-credentials: false}"
}
{print}' "$w/complete" > "$r/.github/workflows/ci.yml"
run 1 fail later-shallow-checkout
sed 's/--root .caller/--root "$PRODUCT_ROOT"/' "$w/complete" > "$r/.github/workflows/ci.yml"
run 2 blocked unknown-caller-root
awk '{print} /^          path: [.]caller$/ {print "          ref: main"}' "$w/complete" > "$r/.github/workflows/ci.yml"
run 0 pass explicit-caller-ref
printf 'PASS: policy-history-complete\n'
