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
printf 'keep\n' > "$r/keep"
git -C "$r" add input keep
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
# spec: scripts/policy/git-read.sh -- ref identity includes annotated tag objects and their peeled targets, and history is available only as a fixed read.
head=$(git -C "$r" -c core.fsmonitor= rev-parse HEAD)
git -C "$r" -c core.fsmonitor= -c core.hooksPath=/dev/null -c user.name=fixture -c user.email=fixture@example.invalid -c tag.gpgSign=false tag -a v1.0.1 -m annotated
annotated=$(git -C "$r" -c core.fsmonitor= rev-parse refs/tags/v1.0.1)
sh "$S" "$r" version-refs > "$w/objects"
awk -F '\t' -v head="$head" -v annotated="$annotated" '$1=="refs/tags/v1.0.0" && $2==head && $3=="" {light=1} $1=="refs/tags/v1.0.1" && $2==annotated && $3==head {tag=1} END{exit !(light && tag && NR==2)}' "$w/objects" || { echo 'FAIL: release ref identity lost tag objects or peeled commits';exit 1; }
sh "$S" "$r" version-history > "$w/history"
grep -F "$head" "$w/history" >/dev/null || { echo 'FAIL: fixed history read lost the actual commit';exit 1; }
for query in version-refs version-history;do
 rc=0;sh "$S" "$r" "$query" --format=unexpected > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo 'FAIL: fixed query accepted caller-controlled formatting';exit 1; }
done
[ ! -e "$w/executed" ] || { echo 'FAIL: history inspection executed a product monitor';exit 1; }
# spec: scripts/policy/git-read.sh -- version history queries preserve native pathspec exclusions but accept only inert metadata formats.
short=$(git -C "$r" -c core.fsmonitor= rev-parse --short HEAD)
sh "$S" "$r" version-log -1 --first-parent --format=%h HEAD -- ':(exclude,glob)input' > "$w/version-log"
[ "$(cat "$w/version-log")" = "$short" ] || { echo 'FAIL: version query lost native pathspec semantics';exit 1; }
rc=0;sh "$S" "$r" version-log -1 '--format=%G?' HEAD > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -s "$w/out" ] || { echo 'FAIL: version query accepted signature evaluation';exit 1; }
rc=0;sh "$S" "$r" version-log -1 --format=%h HEAD --output="$w/escaped-output" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/escaped-output" ] || { echo 'FAIL: version query accepted output redirection';exit 1; }
# spec: scripts/policy/git-read.sh -- replacement refs also affect history and cannot be omitted from the version context.
tree=$(git -C "$r" -c core.fsmonitor= rev-parse 'HEAD^{tree}')
other=$(printf 'replacement\n' | git -C "$r" -c core.fsmonitor= -c core.hooksPath=/dev/null -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null commit-tree "$tree")
git -C "$r" -c core.fsmonitor= -c core.hooksPath=/dev/null replace "$head" "$other"
sh "$S" "$r" version-refs > "$w/replaced-refs"
awk -F '\t' -v ref="refs/replace/$head" -v target="$other" '$1==ref && $2==target {ok=1} END{exit !ok}' "$w/replaced-refs" || { echo 'FAIL: replacement refs disappeared from version identity';exit 1; }
printf 'PASS: policy-git-history\n'
