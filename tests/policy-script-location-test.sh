#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/script-location.md -- bind actual workflow helper calls to the installed export or the byte-identical locator.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-script-location.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
policy_fixture "$r"
mkdir -p "$r/.github/workflows" "$r/build"
workflow=$r/.github/workflows/release.yml
cat > "$w/release" <<'YAML'
on: push
jobs:
  release:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: Mavergreen/shipyard/.github/actions/install@v1
      - run: sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget
YAML
cp "$w/release" "$workflow"
git -C "$r" add .github
run() {
 name=$1;want=$2;verdict=$3;status=0
 sh "$here/scripts/policy/workflow/script-location.sh" --root "$r" --out "$w/$name.report" || status=$?
 [ "$status" = "$want" ] || { if [ -f "$w/$name.report" ];then cat "$w/$name.report";fi;echo "FAIL: $name exits $status, expected $want";exit 1; }
 sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
 awk -F '\t' -v want="$verdict" '$1=="result" && $2=="script-location" && $3==want {found=1} END{exit !found}' "$w/$name.report" || { cat "$w/$name.report";exit 1; }
}
run shared-export 0 pass
sed 's|[$]SHIPYARD_SCRIPTS/|${{ env.SHIPYARD_SCRIPTS }}/|' "$w/release" > "$workflow"
run shared-export-expression 0 pass
awk '/      - run:/ {print "      - run: |"; print "          export SHIPYARD_SCRIPTS=private/scripts";sub(/      - run: /,"          ")} {print}' "$w/release" > "$workflow"
run explicit-shell-override 1 fail
awk '/      - run:/ {print "      - run: |"; print "          echo \"SHIPYARD_SCRIPTS is exported by the installer\""; print "          echo \"OTHER=shared\" >> \"$GITHUB_ENV\""} {print}' "$w/release" > "$workflow"
run unrelated-environment-write 0 pass
sed '/actions\/install@/d' "$w/release" > "$workflow"
run absent-installer 1 fail
sed 's/install@v1/install@V1/' "$w/release" > "$workflow"
run unrecognized-release-ref 1 fail
awk '{print} /actions\/install@/ {print "        continue-on-error: true"}' "$w/release" > "$workflow"
run optional-installer 1 fail
awk '/      - run:/ {print "      - if: always()";sub(/- run:/,"  run:")} {print}' "$w/release" > "$workflow"
run bypassed-prerequisite 1 fail
sed 's|[$]SHIPYARD_SCRIPTS|/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts|' "$w/release" > "$workflow"
run absolute-path 1 fail
awk '{print} /      - run:/ {print "        env: {SHIPYARD_SCRIPTS: private/scripts}"}' "$w/release" > "$workflow"
run overridden-export 1 fail
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
cat > "$r/build/release.sh" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
set -eu
. build/msc.sh
sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget
SCRIPT
git -C "$r" add build
sed '/actions\/install@/d;s|sh "$SHIPYARD_SCRIPTS/release-version.sh" --product widget|sh build/release.sh|' "$w/release" > "$workflow"
run canonical-fallback-in-tracked-wrapper 0 pass
awk '$0==". build/msc.sh" {$0=". \"$(dirname \"$0\")/msc.sh\""} {print}' "$r/build/release.sh" > "$w/sibling-wrapper"
cp "$w/sibling-wrapper" "$r/build/release.sh"
run canonical-sibling-wrapper 0 pass
printf '\n' >> "$r/build/msc.sh"
run drifted-fallback 1 fail
sed '/actions\/install@/d;s|run: sh|run: echo|' "$w/release" > "$workflow"
run prose 0 not-applicable
printf 'PASS: policy-script-location\n'
