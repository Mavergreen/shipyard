#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/no-clt-native.md -- observe system tool dependencies only in actual Mavericks guest inputs.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/native-guest-clt.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
repo=$w/product
mkdir -p "$repo/.github/workflows" "$repo/build"
cat > "$repo/.github/workflows/check.yml" <<'YAML'
on: pull_request
jobs:
  smoke:
    runs-on: ubuntu-latest
    steps:
      - run: /usr/bin/git --version
      - uses: Mavergreen/mavericks-vm@v1
        with:
          run: sh build/guest.sh
YAML
run() {
 want=$1
 git -C "$repo" add -A
 rm -f "$w/snapshot"
 sh "$here/scripts/policy/snapshot.sh" --root "$repo" --out "$w/snapshot"
 sh "$here/scripts/policy/rules/shell.sh" no-clt-native --root "$repo" --snapshot "$w/snapshot" > "$w/report"
 sh "$here/scripts/policy/format.sh" validate "$w/report"
 awk -F '\t' -v want="$want" '$1=="result" && $2=="no-clt-native" && $3==want {found++} END{exit found!=1}' "$w/report" ||
   { cat "$w/report"; exit 1; }
}
hook=$repo/build/guest.sh
printf '%s\n' '#!/bin/sh' 'command -v git || :' '/usr/local/mavergreen/clang22/bin/llvm-otool -l binary' > "$hook"
run pass
printf '%s\n' '#!/bin/sh' 'exec /usr/bin/otool -l binary' > "$hook"
run fail
grep -qF 'guest shell uses /usr/bin/otool' "$w/report"
printf '%s\n' '#!/bin/sh' 'git --version' > "$hook"
run blocked
grep -qF 'cannot bind git to a non-CLT tool' "$w/report"
printf '%s\n' '#!/bin/sh' 'xcrun --find clang' > "$hook"
run fail
printf '%s\n' '#!/bin/sh' 'sh -s < "$tool_script"' > "$hook"
run blocked
grep -qF 'dynamic shell execution near line 2' "$w/report"
printf '%s\n' '#!/bin/sh' './build/native-probe' > "$hook"
printf '%s\n' '#!/bin/sh' '/usr/bin/otool -l binary' > "$repo/build/native-probe"
chmod 755 "$repo/build/native-probe"
run fail
grep -qF 'build/native-probe' "$w/report"
printf '%s\n' '#!/bin/sh' 'exec /Library/Developer/CommandLineTools/usr/bin/clang -v' > "$hook"
run fail
grep -qF 'guest shell uses /Library/Developer/CommandLineTools/usr/bin/clang' "$w/report"
printf '%s\n' '#!/bin/sh' 'exec "/Applications/Xcode 6.2.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/clang" -v' > "$hook"
run fail
grep -qF 'Xcode 6.2.app' "$w/report"
printf '%s\n' '#!/bin/sh' 'xcodebuild -version' > "$hook"
run fail
grep -qF 'guest shell uses xcodebuild' "$w/report"
printf '%s\n' '#!/bin/sh' '/usr/local/mavergreen/clang22/bin/clang -v' > "$hook"
run pass
check="$here/scripts/policy/native-guest-tools.sh"
mkdir "$repo/untracked-worktree"
git -C "$repo/untracked-worktree" init -q
printf 'personal scratch tree\n' > "$repo/untracked-worktree/README"

sh "$check" "$repo" > "$w/combined"
sh "$here/scripts/policy/format.sh" validate "$w/combined"
awk -F '\t' '$1=="result" && $2~/^no-(clt|python)-native$/ && $3=="pass" {n++} END{exit n!=2}' "$w/combined"
printf '%s\n' '/usr/bin/git --version' 'exec python3 -V' >> "$hook"
git -C "$repo" add "$hook"
rc=0
sh "$check" "$repo" > "$w/combined" || rc=$?
[ "$rc" = 1 ] && awk -F '\t' '$1=="result" && $3=="fail" {n++} END{exit n!=2}' "$w/combined"
printf '%s\n' 'sh "$TOOL"' > "$hook"
git -C "$repo" add "$hook"
rc=0
sh "$check" "$repo" > "$w/combined" || rc=$?
[ "$rc" = 2 ] && awk -F '\t' '$1=="result" && $3=="blocked" {n++} END{exit n!=2}' "$w/combined"
printf 'PASS: policy-native-guest-clt\n'
