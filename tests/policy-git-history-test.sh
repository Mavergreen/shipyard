#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/git-read.sh -- version planning may list tags without changing refs or running repository hooks.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-git-history.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/repo
mkdir "$r"
git -C "$r" init -q
printf 'source\n' > "$r/input"
git -C "$r" add input
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -qm fixture
git -C "$r" -c tag.gpgSign=false tag v1.0.0
cat > "$w/monitor" <<'MONITOR'
#!/bin/sh
printf 'executed\n' > "$POLICY_HISTORY_MARKER"
printf '\000'
MONITOR
chmod +x "$w/monitor"
POLICY_HISTORY_MARKER=$w/executed;export POLICY_HISTORY_MARKER
git -C "$r" config core.fsmonitor "$w/monitor"
S=$here/scripts/policy/git-read.sh
sh "$S" "$r" tag --list 'v*' > "$w/list"
[ "$(cat "$w/list")" = v1.0.0 ] || { echo 'FAIL: tag pattern did not observe the actual ref';exit 1; }
sh "$S" "$r" tag --merged HEAD > "$w/merged"
[ "$(cat "$w/merged")" = v1.0.0 ] || { echo 'FAIL: merged tag query lost the actual ref';exit 1; }
for mutation in delete create extra merged-extra merged-option;do
 case "$mutation" in
  delete)set -- --delete v1.0.0;;
  create)set -- v2.0.0;;
  extra)set -- --list --delete v1.0.0;;
  merged-extra)set -- --merged HEAD --delete v1.0.0;;
  merged-option)set -- --merged --delete;;
 esac
 rc=0;sh "$S" "$r" tag "$@" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo "FAIL: $mutation escaped the read-only tag boundary";exit 1; }
done
sh "$S" "$r" tag --list > "$w/after"
cmp "$w/list" "$w/after" || { echo 'FAIL: tag query changed refs';exit 1; }
[ ! -e "$w/executed" ] || { echo 'FAIL: tag inspection executed a product monitor';exit 1; }
printf 'PASS: policy-git-history\n'
