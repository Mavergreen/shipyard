#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/renovate-shared-preset.md -- canonical config metadata is parsed by the shared native JSON reader, never inferred from source tokens or nested values.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/renovate-preset.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product";r=$w/product
mkdir -p "$r/.github"
run() {
 want=$1;shift;rc=0
 sh "$here/scripts/policy-check.sh" --root "$r" --format records "$@" > "$w/report" 2> "$w/error" || rc=$?
 [ "$rc" = "$want" ] || { echo "FAIL: renovate-preset exit $rc, want $want";cat "$w/report" "$w/error";exit 1; }
}
verdict() {
 awk -F '\t' -v want="$1" -v path="${2:-.github/renovate.json}" '$1=="result" && $2=="renovate-shared-preset" && $4==path {n++;actual=$3} END{exit n!=1 || actual!=want}' "$w/report" || { echo "FAIL: renovate-preset expected $1";cat "$w/report";exit 1; }
}
printf '{}\n' > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
run 1;verdict fail
valid='{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}'
for content in "$valid" '{"ext\u0065nds":["github>Mavergreen/\u0073hipyard","config:recommended"],"$schema":"https://docs.renovatebot.com/renovate-schema.json","customManagers":[],"packageRules":[{"matchDepNames":["acme/widget"],"automerge":false,"description":"separate scoped rule obligation"}]}';do
 printf '%s\n' "$content" > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
 run 0;verdict pass
done
for content in '{"$schema":"wrong","extends":["github>Mavergreen/shipyard"]}' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":"github>Mavergreen/shipyard"}' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":[{"name":"github>Mavergreen/shipyard"}]}' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","nested":{"extends":["github>Mavergreen/shipyard"]}}' '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard-similar"]}' '[]';do
 printf '%s\n' "$content" > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
 run 1;verdict fail
done
for content in '{"extends":[],"extends":["github>Mavergreen/shipyard"]}' '{';do
 printf '%s\n' "$content" > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
 run 2;verdict blocked
done
printf '%s\n' "$valid" > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
sh "$here/scripts/policy/snapshot.sh" --root "$r" --write-export "$w/export"
run 0 --export-manifest "$w/export";verdict pass
git -C "$r" rm -q --cached .github/renovate.json
printf '{}\n' > "$r/.github/renovate.json"
run 0;verdict not-applicable .
printf '%s\n' "$valid" > "$r/.github/renovate.json";git -C "$r" add .github/renovate.json
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/bound-snapshot"
cp -R "$here/scripts" "$w/fault-scripts"
mv "$w/fault-scripts/policy/structured/read.sh" "$w/fault-scripts/policy/structured/read-native.sh"
cat > "$w/fault-scripts/policy/structured/read.sh" <<'READER'
#!/bin/sh
set -eu
self=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
sh "$self/read-native.sh" "$@"
sed '$d' "$4" > "$4.cut"
mv "$4.cut" "$4"
READER
sh "$w/fault-scripts/policy/rules/renovate.sh" renovate-shared-preset --root "$r" --snapshot "$w/bound-snapshot" --kind product > "$w/report" 2> "$w/fault-error"
verdict blocked
printf '%s\n' "$valid" > "$w/fault-scripts/policy/structured/substitute.json"
cat > "$w/fault-scripts/policy/structured/read.sh" <<'READER'
#!/bin/sh
set -eu
self=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
sh "$self/read-native.sh" read-json "$self/substitute.json" --out "$4"
READER
printf '{}\n' > "$r/.github/renovate.json"
rm "$w/bound-snapshot"
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/bound-snapshot"
sh "$w/fault-scripts/policy/rules/renovate.sh" renovate-shared-preset --root "$r" --snapshot "$w/bound-snapshot" --kind product > "$w/report" 2> "$w/fault-error"
verdict blocked
rm "$w/fault-scripts/policy/structured/read.sh"
sh "$w/fault-scripts/policy/rules/renovate.sh" renovate-shared-preset --root "$r" --snapshot "$w/bound-snapshot" --kind product > "$w/report" 2> "$w/fault-error"
verdict blocked
printf '%s\n' "$valid" > "$r/.github/renovate.json"
sh "$here/scripts/policy/rules/renovate.sh" renovate-shared-preset --root "$r" --snapshot "$w/bound-snapshot" --kind product > "$w/report" 2> "$w/stale-error"
verdict blocked
mv "$r/.github/renovate.json" "$w/outside-config";ln -s "$w/outside-config" "$r/.github/renovate.json"
run 2;verdict blocked
# spec: scripts/policy/rules/renovate.sh -- local false repeats the shared preset while an explicit true changes it.
rm "$r/.github/renovate.json"
for case_name in duplicate escaped duplicate-package-rule shared-automerge shared-alerts automerge-override alert-override override omitted string-literal invalid;do
 want=0;expected=pass
 case "$case_name" in
  duplicate) extra=',"ignoreTests":false';want=1;expected=fail;;
  escaped) extra=',"ignoreT\u0065sts":false';want=1;expected=fail;;
  duplicate-package-rule) extra=',"packageRules":[{"ignoreTests":false}]';want=1;expected=fail;;
  shared-automerge) extra=',"automerge":true';want=1;expected=fail;;
  shared-alerts) extra=',"vulnerabilityAlerts":{"labels":["security"]}';want=1;expected=fail;;
  automerge-override) extra=',"automerge":false';want=1;;
  alert-override) extra=',"vulnerabilityAlerts":{"labels":["security","triage"]}';;
  override) extra=',"ignoreTests":true';;
  omitted) extra=;;
  string-literal) extra=',"description":"text containing \"ignoreTests\":false"';;
  invalid) extra=',"ignoreTests":';want=2;expected=blocked;;
 esac
 printf '%s%s}\n' "${valid%?}" "$extra" > "$r/.github/renovate.json"
 git -C "$r" add .github/renovate.json
 run "$want"
 awk -F '\t' -v want="$expected" '$1=="result" && $2=="automerge-preset-no-repeat" && $3==want && $4==".github/renovate.json" {n++} END{exit n!=1}' "$w/report" || {
  echo "FAIL: no canonical automerge preset verdict for $case_name"
  exit 1
 }
 # spec: scripts/policy/rules/renovate.sh -- the separate exception rule refuses an unscoped automerge override.
 if [ "$case_name" = automerge-override ];then
  awk -F '\t' '$1=="result" && $2=="automerge-exception" && $3=="fail" {n++} END{exit n!=1}' "$w/report"
 fi
done
printf 'PASS: policy-renovate-preset\n'
