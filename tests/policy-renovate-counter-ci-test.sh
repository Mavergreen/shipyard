#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-family-conventions.sh -- the normal gate can require native proof and retains the legacy fallback for local tool outages.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$here/lib/conventions_fixture.sh"
GATE="${SHIPYARD_TEST_SCRIPTS:-$here/../scripts}/check-family-conventions.sh"
policy=$(dirname "$GATE")/policy
repo=$work/ok
path=$PATH
mkdir "$work/no-go"
printf '#!/bin/sh\nexit 127\n' > "$work/no-go/go"
chmod +x "$work/no-go/go"
sh "$policy/workflow/model.sh" read "$here/../.github/workflows/family-conventions.yml" --out "$work/workflow"
awk -F '\t' '
  $1=="scalar" && $2~/\/steps\/[0-9]+\/id$/ && $4=="renovate-counter" {step=$2;sub(/\/id$/,"",step)}
  $1=="scalar" && $2~/\/run$/ {commands[$2]=$4}
  END{if(step=="" || commands[step "/run"]=="")exit 1;print commands[step "/run"]}
' "$work/workflow" > "$work/preflight-encoded"
sh "$policy/format.sh" decode < "$work/preflight-encoded" > "$work/preflight"
mkdir "$work/tool-source"
ln -s "$(dirname "$GATE")" "$work/tool-source/scripts"
ln -s "$work/tool-source" "$repo/.shipyard"
requires_go() {
  (cd "$repo" && GITHUB_OUTPUT="$work/requires-go" sh "$work/preflight") || exit "$?"
  grep -qx "required=$1" "$work/requires-go" || { cat "$work/requires-go" >&2;exit 1; }
  rm "$work/requires-go"
}
gate() {
  label=$1;expected=$2;expected_text=$3;shift 3
  result=0
  (cd "$repo" && sh "$GATE" "$@") > "$work/result" 2>&1 || result=$?
  if [ "$result" != "$expected" ] || ! grep -F "$expected_text" "$work/result" >/dev/null;then
    printf 'FAIL: %s returned %s, expected %s and %s\n' "$label" "$result" "$expected" "$expected_text" >&2
    cat "$work/result" >&2
    exit 1
  fi
}

PATH="$work/no-go:$path"
requires_go false
gate absent-manager 0 'check-family-conventions: ok' --require-native-renovate-counter
printf '%s\n' 'PIN=1.2.3-mavericks.3' > "$repo/tool-version"
config=$repo/.github/renovate.json
cat > "$config" <<'JSON'
{"extends":["github>Mavergreen/shipyard"],"customManagers":[{"customType":"regex","managerFilePatterns":["/^tool-version$/"],"matchStrings":["PIN=(?<currentValue>\\S+)"],"depNameTemplate":"Mavergreen/tool","datasourceTemplate":"github-releases","versioningTemplate":"regex:^(?<major>[0-9]+)\\.(?<minor>[0-9]+)\\.(?<patch>[0-9]+)-mavericks\\.(?<build>[0-9]+)$"}]}
JSON
git -C "$repo" add .github/renovate.json tool-version
requires_go true
gate required-no-compiler 2 'working local Go compiler' --require-native-renovate-counter
gate compatible-no-compiler 0 'using legacy comparison'
PATH=$path
gate exact-counter 0 'compares the captured suffix' --require-native-renovate-counter
sed 's/(?<build>\[0-9\]+)/[0-9]+/' "$config" > "$work/replacement"
cp "$work/replacement" "$config"
git -C "$repo" add .github/renovate.json
gate wrong-counter 1 'Mavergreen/tool' --require-native-renovate-counter
printf 'PASS: policy-renovate-counter-ci\n'
