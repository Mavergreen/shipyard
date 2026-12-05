#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/derived-upstream.md -- a tracked derivation must write the selected root pin before product configure.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-derived-upstream.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows" "$r/build" "$r/components/tool"
printf '3.2.1\n' > "$r/components/tool/version"
printf '## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
hook=$r/build/derive-upstream-version.sh
workflow=$r/.github/workflows/build.yml
cat > "$w/hook" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF/.." && pwd)"
v=$(tr -d ' \t\n' < "$ROOT/components/tool/version")
printf '%s\n' "$v" > "$ROOT/UPSTREAM_VERSION"
SCRIPT
cat > "$w/workflow" <<'YAML'
on: workflow_dispatch
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
        with: {persist-credentials: false}
      - run: sh build/derive-upstream-version.sh
      - run: shipyard-cmake -S . -B "$RUNNER_TEMP/out"
      - run: shipyard-cmake --build "$RUNNER_TEMP/out"
YAML
check() {
 name=$1;want=$2;detail=$3
 git -C "$r" add -A
 if [ "$name" = canonical ];then
  sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/$name.report" ||
   { cat "$w/$name.report";exit 1; }
 else
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
  sh "$here/scripts/policy/rules/derived-upstream.sh" derived-upstream --root "$r" --snapshot "$w/$name.snapshot" > "$w/$name.report"
 fi
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$want" -v detail="$detail" '
  $1=="result" && $2=="derived-upstream" && $3==want && index($5,detail) {seen++}
  END{exit !seen}
 ' "$w/$name.report" || { echo "FAIL: $name needs $want and $detail";cat "$w/$name.report";exit 1; }
}
cp "$w/hook" "$hook"
cp "$w/workflow" "$workflow"
check canonical pass 'derived root pin'
printf 'ingredients\n' > "$r/INGREDIENTS.md"
check legacy-hook pass 'derived root pin'
cat > "$hook" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
set -eu
render() {
  printf '%s\n' "$1" | sed -e 's/^release-//'
}
if [ "${1:-}" = "--print" ]; then
  render "$2"
  exit 0
fi
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
value=$(cat "$ROOT/components/tool/version")
render "$value" > "$ROOT/UPSTREAM_VERSION"
SCRIPT
check local-value-function pass 'derived root pin'
sed 's|sh build/derive-upstream-version.sh|sh build/derive-upstream-version.sh --print 4.5.6|' \
 "$w/workflow" > "$workflow"
check print-only-hook fail 'before'
cp "$w/workflow" "$workflow"
printf '## Versioning\n\n- port\n' > "$r/INGREDIENTS.md"
sed 's|> "$ROOT/UPSTREAM_VERSION"|> "$ROOT/other-version"|' "$w/hook" > "$hook"
check wrong-output fail 'UPSTREAM_VERSION'
sed 's|printf .*|echo "an example writes UPSTREAM_VERSION"|' "$w/hook" > "$hook"
check quoted-output fail 'UPSTREAM_VERSION'
awk '/^ROOT=/ {print ". \"$SELF/msc.sh\""} {print}' "$w/hook" > "$hook"
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
check shared-locator pass 'derived root pin'
printf '\nSELF=/foreign/build\n' >> "$r/build/msc.sh"
check unverified-locator blocked 'sourced locator'
cp "$w/hook" "$hook"
awk '/run: sh .*derive-upstream/ {derive=$0;next} {print} /shipyard-cmake -S/ {print derive}' "$w/workflow" > "$workflow"
check late-derivation fail 'before'
sed 's|run: sh build/derive-upstream-version.sh|run: echo "sh build/derive-upstream-version.sh"|' "$w/workflow" > "$workflow"
check prose-derivation fail 'before'
awk '/run: sh .*derive-upstream/ {print "      - if: false"; print "        run: sh build/derive-upstream-version.sh";next} {print}' "$w/workflow" > "$workflow"
check optional-derivation fail 'before'
sed 's|run: sh build/derive-upstream-version.sh|run: sh build/derive-upstream-version.sh \|\| true|' "$w/workflow" > "$workflow"
check unrequired-success blocked 'required success'
awk '/run: shipyard-cmake -S/ {print "      - uses: actions/checkout@v7"; print "        with: {persist-credentials: false}"} {print}' "$w/workflow" > "$workflow"
check renewed-checkout fail 'before'
printf '#!/bin/sh\n# platform: host-agnostic\nshipyard-cmake -S . -B "$RUNNER_TEMP/out"\n' > "$r/build/configure.sh"
sed 's|shipyard-cmake -S .*|sh build/configure.sh|' "$w/workflow" > "$workflow"
check guarded-wrapper pass 'derived root pin'
awk '/run: sh .*derive-upstream/ {derive=$0;next} {print} /shipyard-cmake -S/ {print derive}' "$w/workflow" |
 sed 's|shipyard-cmake -S .*|sh build/configure.sh|' > "$workflow"
check early-wrapper blocked 'tracked shell'
cp "$w/workflow" "$workflow"
printf '3.2.1\n' > "$r/UPSTREAM_VERSION"
check committed-pin not-applicable 'tracked upstream pin'
printf 'PASS: policy-derived-upstream\n'
