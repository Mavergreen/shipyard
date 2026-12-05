#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/root-derived.md -- startup proof distinguishes source-rooted paths from current-directory and inherited root values.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-root-derived.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/repo"
r=$w/repo
mkdir -p "$r/build"
wrapper=$r/build/version.sh
entry=$r/build/build.sh
cat > "$w/good-wrapper" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$SELF/.." && pwd)"; export MAVERICKS_ROOT
MAVERICKS_UPSTREAM_FILE="$MAVERICKS_ROOT/UPSTREAM_VERSION"; export MAVERICKS_UPSTREAM_FILE
[ -f "$MAVERICKS_UPSTREAM_FILE" ] || { echo "version.sh: no UPSTREAM_VERSION" >&2; exit 1; }
. "$SELF/msc.sh"
exec sh "$SHIPYARD/version.sh" "$@"
SCRIPT
cat > "$w/good-entry" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
set -eu
REPO_ROOT=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$REPO_ROOT/build/versions.sh"
SCRIPT
cp "$here/scripts/templates/msc.sh" "$r/build/msc.sh"
printf '#!/bin/sh\n# platform: host-agnostic\n:\n' > "$r/build/versions.sh"
check() {
 name=$1;want=$2;target=$3;expected=$4
 git -C "$r" add -A
 status=0
 if [ "$name" = source-rooted-wrapper ];then
  sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/$name.report" 2> "$w/$name.log" || status=$?
 else
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
  sh "$here/scripts/policy/rules/root-derived.sh" root-derived --root "$r" --snapshot "$w/$name.snapshot" > "$w/$name.report" 2> "$w/$name.log"
  sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
  status=$(awk -F '\t' '$1=="result" && $3=="blocked" {blocked=1} $1=="result" && $3=="fail" {failed=1} END{print blocked?2:failed?1:0}' "$w/$name.report")
 fi
 if [ "$status" != "$want" ] ||
    ! awk -F '\t' -v subject="$target" -v verdict="$expected" '$1=="result" && $2=="root-derived" && $3==verdict && $4==subject {found=1} END{exit !found}' "$w/$name.report";then
  echo "FAIL: $name returned $status, expected $want and $expected"
  awk -F '\t' '$2=="root-derived" || $3~/^(fail|blocked)$/' "$w/$name.report"
  cat "$w/$name.log"
  exit 1
 fi
}
cp "$w/good-wrapper" "$wrapper"
cp "$w/good-entry" "$entry"
check source-rooted-wrapper 0 build/version.sh pass
check source-rooted-build 0 build/build.sh pass

sed 's|MAVERICKS_ROOT="$(cd "$SELF/.." \&\& pwd)"|MAVERICKS_ROOT="$PWD"|' "$w/good-wrapper" > "$wrapper"
check ambient-wrapper 1 build/version.sh fail
sed 's|; export MAVERICKS_ROOT$||' "$w/good-wrapper" > "$wrapper"
check unexported-wrapper 1 build/version.sh fail
awk '{if($0==". \"$SELF/msc.sh\"")print "MAVERICKS_ROOT=/foreign";print}' "$w/good-wrapper" > "$wrapper"
check overridden-wrapper 1 build/version.sh fail
cp "$w/good-wrapper" "$wrapper"
sed 's|REPO_ROOT=.*|REPO_ROOT="$(pwd)"|' "$w/good-entry" > "$entry"
check cwd-build 1 build/build.sh fail
sed 's|REPO_ROOT=.*|echo "the assignment in this example is only prose"|' "$w/good-entry" > "$entry"
check unproven-build 2 build/build.sh blocked
cp "$w/good-entry" "$entry"
awk '{print; if($0==". \"$SELF/msc.sh\"")print "MAVERICKS_ROOT=/foreign"}' "$w/good-wrapper" > "$wrapper"
check post-locator-override 1 build/version.sh fail
awk '{if($0==". \"$SELF/msc.sh\"")print "SELF=$(unresolved_root)";print}' "$w/good-wrapper" > "$wrapper"
check inferred-command-binding 2 build/version.sh blocked
cp "$w/good-wrapper" "$wrapper"
printf 'MAVERICKS_ROOT=/foreign\n' >> "$r/build/msc.sh"
check locators-can-change-root 2 build/version.sh blocked
printf 'PASS: policy-root-derived\n'
