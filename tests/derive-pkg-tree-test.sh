#!/bin/sh
# platform: host-agnostic
#   usage: derive-pkg-tree-test.sh
#          scripts/derive_pkg_tree.sh: the pkg tree is the standalone tree less each bundled
#          requirement and any directory that leaves empty, plus each pkg-only path, with modes and
#          links kept and the standalone tree untouched; adding the bundles back gives the standalone
#          tree again. It refuses a bundled requirement that is not a declared requires, a bundled path
#          the tree lacks and a pkg-only destination the tree has (exit 1), and a usage error, a bad
#          --requires, a bad list line, a missing pkg-only source and an existing output (exit 2); a
#          refused run leaves no output.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
D="$here/../scripts/derive_pkg_tree.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/derive-pkg-tree.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: derive-pkg-tree: $*"; exit 1; }
run() { rc=0; sh "$D" "$@" > "$w/out" 2> "$w/err" || rc=$?; }
want() {  # $1 = exit status, $2 = label, then the arguments
  _want="$1" _label="$2"; shift 2
  run "$@"
  [ "$rc" -eq "$_want" ] || fail "$_label: exit $rc, want $_want: $(cat "$w/err")"
}

SA="$w/stand alone/w-1.0"
mkdir -p "$SA/bin" "$SA/libexec/w/bundled/rg/bin" "$SA/libexec/w/bundled/ed25519/share/doc" "$SA/share/w" "$SA/share/empty"
printf '#!/bin/sh\nexec "$(dirname "$0")/../libexec/w/bundled/rg/bin/rg" "$@"\n' > "$SA/bin/w"
chmod 755 "$SA/bin/w"
printf 'rg\n' > "$SA/libexec/w/bundled/rg/bin/rg"; chmod 755 "$SA/libexec/w/bundled/rg/bin/rg"
printf 'license\n' > "$SA/libexec/w/bundled/ed25519/share/doc/LICENSE"
printf 'keep\n' > "$SA/libexec/w/keep"
printf '1.0\n' > "$SA/share/w/version"; chmod 600 "$SA/share/w/version"
ln -s ../share/w/version "$SA/bin/version"
L="$w/bundled list"
printf 'rg libexec/w/bundled/rg\n\ned25519 libexec/w/bundled/ed25519\n' > "$L"
mkdir -p "$w/hooks/mavergreen"; printf '#!/bin/sh\n' > "$w/hooks/mavergreen/uninstall"; chmod 755 "$w/hooks/mavergreen/uninstall"
(cd "$SA" && find . | LC_ALL=C sort) > "$w/before" || exit 1

want 0 "a derivation" --requires rg --requires 'ed25519>=1.2' --pkg-only "$w/hooks/mavergreen=libexec/mavergreen" "$SA" "$L" "$w/pkg tree"
grep -q 'dropped 2 bundled requirement(s), added 1 pkg-only path(s)' "$w/err" || fail "it says what it did: $(cat "$w/err")"
P="$w/pkg tree"
(cd "$P" && find . | LC_ALL=C sort) > "$w/list" || exit 1
expect='.
./bin
./bin/version
./bin/w
./libexec
./libexec/mavergreen
./libexec/mavergreen/uninstall
./libexec/w
./libexec/w/keep
./share
./share/empty
./share/w
./share/w/version'
[ "$(cat "$w/list")" = "$expect" ] || fail "the pkg tree drops the bundles and the directory they leave empty, keeps an empty directory of its own, and adds the pkg-only path: $(cat "$w/list")"
[ -x "$P/bin/w" ] && [ -x "$P/libexec/mavergreen/uninstall" ] || fail "executables keep their mode"
[ "$(ls -l "$P/share/w/version" | cut -c1-10)" = "-rw-------" ] || fail "a file keeps its mode: $(ls -l "$P/share/w/version")"
[ -L "$P/bin/version" ] && [ "$(readlink "$P/bin/version")" = ../share/w/version ] || fail "a link stays the same link"
(cd "$SA" && find . | LC_ALL=C sort) > "$w/after" || exit 1
cmp -s "$w/before" "$w/after" || fail "the standalone tree is left as it was"

mkdir "$w/round"; cp -pRP "$P/." "$w/round/"; rm -rf "$w/round/libexec/mavergreen"
while read -r s p; do
  [ -n "$s" ] || continue
  mkdir -p "$w/round/$(dirname "$p")"; cp -pRP "$SA/$p" "$w/round/$p"
done < "$L"
diff -r "$SA" "$w/round" > "$w/diff" 2>&1 || fail "the pkg tree, its pkg-only path gone and its bundles back, is the standalone tree: $(cat "$w/diff")"

: > "$w/empty list"
want 0 "an empty list" "$SA" "$w/empty list" "$w/copy"
diff -r "$SA" "$w/copy" > "$w/diff" 2>&1 || fail "an empty list and no pkg-only path copy the tree unchanged: $(cat "$w/diff")"

# spec: scripts/derive_pkg_tree.sh -- an archive member may itself be a link, but its parents must be real directories.
printf 'rg bin/version\n' > "$w/link list"
want 0 "a bundled symlink" --requires rg "$SA" "$w/link list" "$w/without-link"
[ ! -L "$w/without-link/bin/version" ] && [ -f "$w/without-link/share/w/version" ] && [ -L "$SA/bin/version" ] ||
 fail "deriving drops the named link and preserves the source and its referent"
ln -s ../share/w "$SA/libexec/alias"
printf 'rg libexec/alias/version\n' > "$w/alias list"
want 1 "a bundled descendant of an archive alias" --requires rg "$SA" "$w/alias list" "$w/no"
grep -q 'parent.*symlink' "$w/err" || fail "the aliased bundled path is named: $(cat "$w/err")"
want 1 "a pkg-only descendant of an archive alias" --pkg-only "$w/hooks/mavergreen=libexec/alias/pkg-only" "$SA" "$w/empty list" "$w/no"
grep -q 'parent' "$w/err" || fail "the aliased package-only path is named: $(cat "$w/err")"
[ ! -e "$w/no" ] && [ ! -e "$SA/share/w/pkg-only" ] && [ -f "$SA/share/w/version" ] ||
 fail "a refused alias leaves the source intact and no generated tree"
rm "$SA/libexec/alias"

# spec: scripts/derive_pkg_tree.sh -- two requests for one path publish one complete tree.
sh "$D" "$SA" "$w/empty list" "$w/concurrent" > "$w/one.log" 2>&1 &
one=$!
sh "$D" "$SA" "$w/empty list" "$w/concurrent" > "$w/two.log" 2>&1 &
two=$!
one_status=0; wait "$one" || one_status=$?
two_status=0; wait "$two" || two_status=$?
case "$one_status:$two_status" in 0:1|0:2|1:0|2:0) ;; *) fail "concurrent derivations returned $one_status and $two_status";; esac
diff -r "$SA" "$w/concurrent" > "$w/diff" 2>&1 || fail "the concurrent result is incomplete: $(cat "$w/diff")"
[ -z "$(find "$w" -name 'concurrent.derive.*' | head -1)" ] || fail "concurrent derivation left a work directory"

want 1 "a bundle that is not a declared requires" --requires rg "$SA" "$L" "$w/no"
grep -q 'ed25519: bundled by .*, but not among the product.s requires (rg )' "$w/err" || fail "the undeclared bundle is named: $(cat "$w/err")"
[ ! -e "$w/no" ] || fail "a refused derivation leaves no output"
want 1 "bundles with no requires at all" "$SA" "$L" "$w/no"
grep -q '^derive_pkg_tree: rg: bundled by' "$w/err" || fail "the first undeclared bundle is named: $(cat "$w/err")"
printf 'rgx libexec/w/bundled/rg\n' > "$w/prefix list"
want 1 "a bundle whose name a requires only begins with" --requires rg "$SA" "$w/prefix list" "$w/no"

printf 'rg libexec/w/bundled/rg\ned25519 libexec/w/bundled/gone\n' > "$w/missing list"
want 1 "a bundled path the tree lacks" --requires rg --requires ed25519 "$SA" "$w/missing list" "$w/no"
grep -q 'ed25519: libexec/w/bundled/gone is not in' "$w/err" || fail "the missing bundle is named: $(cat "$w/err")"
[ ! -e "$w/no" ] || fail "a missing bundle leaves no output"
[ -z "$(find "$w" -name 'no.derive.*' | head -1)" ] || fail "a refused derivation leaves no work directory"

printf 'k\n' > "$w/k"
want 1 "a pkg-only destination the tree has" --requires rg --requires ed25519 --pkg-only "$w/k=libexec/w/keep" "$SA" "$L" "$w/no"
grep -q 'libexec/w/keep is already in' "$w/err" || fail "the clashing destination is named: $(cat "$w/err")"
[ ! -e "$w/no" ] || fail "a clashing pkg-only path leaves no output"
[ -z "$(find "$w" -name 'no.derive.*' | head -1)" ] || fail "a clashing pkg-only path leaves no work directory"

# spec: scripts/derive_pkg_tree.sh -- a dropped bundle can become the exact relative link to the declared installed requirement.
want 1 "a pkg-only replacement for a bundle" --requires rg --requires ed25519 \
 --pkg-only "$w/k=libexec/w/bundled/rg" "$SA" "$L" "$w/no"
grep -Fq 'libexec/w/bundled/rg is already in' "$w/err" || fail "the original archive destination is named"
want 1 "a pkg-only child of a removed bundle" --requires rg --requires ed25519 \
 --pkg-only "$w/k=libexec/w/bundled/rg/new" "$SA" "$L" "$w/no"
grep -Fq 'libexec/w/bundled/rg/new is inside bundled path libexec/w/bundled/rg' "$w/err" ||
 fail "the rejected descendant and its bundle are named"
[ ! -e "$w/no" ] && [ -f "$SA/libexec/w/bundled/rg/bin/rg" ] || fail "a rejected addition must leave the archive and output untouched"

ln -s ../../../../rg "$w/required-rg"
want 0 'the canonical required sibling alias' --requires rg --requires ed25519 \
 --pkg-only "$w/required-rg=libexec/w/bundled/rg" "$SA" "$L" "$w/required-alias"
[ "$(readlink "$w/required-alias/libexec/w/bundled/rg")" = ../../../../rg ] || fail 'the installed sibling alias must survive'
want 1 'an ordinary directory replacing the dropped bundle' --requires rg --requires ed25519 \
 --pkg-only "$w/hooks/mavergreen=libexec/w/bundled/rg" "$SA" "$L" "$w/no"
ln -s ../../../../ed25519 "$w/wrong-product"
want 1 'an alias to a different declared requirement' --requires rg --requires ed25519 \
 --pkg-only "$w/wrong-product=libexec/w/bundled/rg" "$SA" "$L" "$w/no"
ln -s ../../../rg "$w/wrong-parent"
want 1 'an alias that resolves inside the current product' --requires rg --requires ed25519 \
 --pkg-only "$w/wrong-parent=libexec/w/bundled/rg" "$SA" "$L" "$w/no"
ln -s /usr/local/mavergreen/rg "$w/absolute-alias"
want 1 'an absolute alias at the bundled path' --requires rg --requires ed25519 \
 --pkg-only "$w/absolute-alias=libexec/w/bundled/rg" "$SA" "$L" "$w/no"
want 1 'a required product alias beneath the removed bundle' --requires rg --requires ed25519 \
 --pkg-only "$w/required-rg=libexec/w/bundled/rg/new" "$SA" "$L" "$w/no"
[ ! -e "$w/no" ] || fail 'refused aliases must leave no generated tree'
want 0 "a pkg-only sibling of removed bundles" --requires rg --requires ed25519 \
 --pkg-only "$w/k=libexec/w/bundled/pkg-only" "$SA" "$L" "$w/sibling"
[ -f "$w/sibling/libexec/w/bundled/pkg-only" ] && [ ! -e "$w/sibling/libexec/w/bundled/rg" ] ||
 fail "a new sibling does not recreate a removed bundle"

for bad in "rg /abs/path" "rg ../up" "rg a/../../up" "rg a/./b" "rg ./a" "rg a/.." "rg a//b" "rg a/" "rg" "rg ." "rg a b" "RG a" "-rg a"; do
  printf '%s\n' "$bad" > "$w/bad list"
  want 2 "a bad list line, '$bad'" --requires rg "$SA" "$w/bad list" "$w/no"
  [ ! -e "$w/no" ] || fail "a bad list line, '$bad', leaves no output"
done
want 2 "a --requires naming no product" --requires 'R>=1' "$SA" "$L" "$w/no"
want 2 "a missing pkg-only source" --pkg-only "$w/nowhere=libexec/x" "$SA" "$L" "$w/no"
want 2 "a pkg-only argument with no =" --pkg-only "$w/k" "$SA" "$L" "$w/no"
for dest in /abs ../up a/../b a//b a/ . ''; do
  want 2 "a pkg-only destination outside the tree, '$dest'" --pkg-only "$w/k=$dest" "$SA" "$L" "$w/no"
done
want 2 "an existing output" --requires rg --requires ed25519 "$SA" "$L" "$w/pkg tree"
want 2 "no arguments"
want 2 "two arguments" "$SA" "$L"
want 2 "an unknown option" --bundled "$L" "$SA" "$L" "$w/no"
want 2 "a --requires with no value" --requires
want 2 "no standalone tree" "$w/nowhere" "$L" "$w/no"
want 2 "no bundled list" "$SA" "$w/nowhere" "$w/no"
[ ! -e "$w/no" ] || fail "a usage error leaves no output"

echo "PASS: derive-pkg-tree"
