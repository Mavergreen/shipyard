#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/snapshot.sh -- inspecting a product repository never executes configured Git filters or filesystem-monitor hooks.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-git-boundary.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo";r=$w/repo
printf 'first\n' > "$r/input"
printf 'input filter=probe\n' > "$r/.gitattributes"
git -C "$r" add .
cat > "$w/filter" <<'FILTER'
#!/bin/sh
printf 'executed\n' > "$POLICY_FILTER_MARKER"
cat
FILTER
chmod +x "$w/filter"
git -C "$r" config filter.probe.clean "$w/filter"
printf 'other\n' > "$r/input"
touch -t 200101010000 "$r/input"
POLICY_FILTER_MARKER=$w/filter-ran;export POLICY_FILTER_MARKER
sh "$here/scripts/policy/snapshot.sh" --root "$r" --require input --out "$w/filtered.snapshot"
[ ! -e "$w/filter-ran" ] || { echo 'FAIL: policy inspection executed a product clean filter';exit 1; }
cat > "$w/monitor" <<'MONITOR'
#!/bin/sh
printf 'executed\n' > "$POLICY_MONITOR_MARKER"
printf '\000'
MONITOR
chmod +x "$w/monitor"
git -C "$r" config core.fsmonitor "$w/monitor"
POLICY_MONITOR_MARKER=$w/monitor-ran;export POLICY_MONITOR_MARKER
sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/monitored.snapshot"
[ ! -e "$w/monitor-ran" ] || { echo 'FAIL: policy inspection executed a product fsmonitor hook';exit 1; }
grep -q '^index-diff.*input' "$w/monitored.snapshot" || { echo 'FAIL: disabling hooks hid changed source';exit 1; }
sh "$here/scripts/required-checks.sh" "$r" > "$w/checks"
[ ! -e "$w/monitor-ran" ] || { echo 'FAIL: required-check discovery executed a product fsmonitor hook';exit 1; }
printf 'PASS: policy-git-boundary\n'
