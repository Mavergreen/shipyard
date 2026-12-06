#!/bin/sh
# platform: host-agnostic
#   usage: vendored-trees-test.sh
#          A tree declared "- vendored:<path>: <component>: <reason>" is skipped by every gate that
#          scans tracked files; the same files undeclared fail each gate, and a declaration whose
#          path is missing or whose component has no TREE_SHA256 fails the conventions gate.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
SC="$here/../scripts"
passed=
. "$here/lib/conventions_fixture.sh"
trap 'rc=$?; rm -rf "$work"; [ "$rc" -ne 0 ] || [ -n "$passed" ] || rc=1; exit $rc' EXIT

DECL='- vendored:vendor/up: up: an unmodified upstream tree, refreshed only by script'

vendor() {  # $1 = dir: an upstream tree that breaks every gate it reaches
  mkdir -p "$1/vendor/up"
  printf '#!/bin/sh\n# an upstream comment that cites nothing\nwork="$(mktemp -d)"\nsw_vers\ncurl -sL https://api.github.com/repos/u/up/releases/lates\164\nshipyard-cmake -S . -B build/vendor-witness\n' > "$1/vendor/up/tool.sh"  # portability-ok: upstream text the gate must flag
  printf 'upstream things to do\n' > "$1/vendor/up/TODO"
}
vendor "$work/pinned-fixture"
tree=$(sh "$SC/policy/tree-digest.sh" "$work/pinned-fixture/vendor/up")
PIN=$(printf 'REF=v1.0\nDIGEST=0123456789abcdef0123456789abcdef01234567\nTREE_SHA256=%s\nTREE_FORMAT=shipyard-tree/v1\n' "$tree")
pin() {  # $1 = dir, $2 = the pin's text
  mkdir -p "$1/components/up"; printf '%s\n' "$2" > "$1/components/up/version"
}

# spec: scripts/lib/vendored.sh -- a small repo for the standalone gates: comment checking on, one
#       script declaring its host, and the vendored tree.
small() {  # $1 = dir, $2 = declare|bare
  mkdir -p "$1/scripts"
  printf 'platform\nspec\n' > "$1/comment-reasons"
  printf '#!/bin/sh\n# platform: host-agnostic\necho ok\n' > "$1/scripts/base.sh"
  printf '# x\n\n## Conformance deviations\n\n' > "$1/INGREDIENTS.md"
  [ "$2" = bare ] || printf '%s\n' "$DECL" >> "$1/INGREDIENTS.md"
  vendor "$1"; pin "$1" "$PIN"
  (cd "$1" && git init -q && git add -A) >/dev/null 2>&1
}
small "$work/s-decl" declare
small "$work/s-bare" bare

for g in check-comments.sh check-host-tools.sh check-shell-portability.sh; do
  out="$(cd "$work/s-decl" && sh "$SC/$g" 2>&1)" || { echo "FAIL: $g must skip a declared vendored tree: $out"; exit 1; }
  if out="$(cd "$work/s-bare" && sh "$SC/$g" 2>&1)"; then echo "FAIL: $g must fail the same tree undeclared: $out"; exit 1; fi
  printf '%s\n' "$out" | grep -q 'vendor/up/tool.sh' || { echo "FAIL: $g should name the vendored file when undeclared: $out"; exit 1; }
done

out="$(sh "$SC/lib/vendored.sh" --list "$work/s-decl")"
[ "$out" = "vendor/up up" ] || { echo "FAIL: --list should print 'vendor/up up': $out"; exit 1; }
out="$(printf 'vendor/up/a.c\nvendor/upper/b.c\n100644 x 0\tvendor/up/c.sh\nscripts/base.sh\n' | sh "$SC/lib/vendored.sh" "$work/s-decl")"
[ "$out" = "$(printf 'vendor/upper/b.c\nscripts/base.sh')" ] || { echo "FAIL: the filter keeps only what lies outside vendor/up: $out"; exit 1; }

check_refused_exclusion() {
 input=$(printf 'vendor/up/tool.sh\nscripts/base.sh')
 rc=0
 out=$(printf '%s\n' "$input" | sh "$SC/lib/vendored.sh" "$work/s-decl" 2> "$work/refusal") || rc=$?
 [ "$rc" = 2 ] && [ "$out" = "$input" ] || { printf 'FAIL: unverified source was excluded (%s)\n' "$rc"; exit 1; }
}
printf '\n# edited locally\n' >> "$work/s-decl/vendor/up/tool.sh"
check_refused_exclusion
cp "$work/pinned-fixture/vendor/up/tool.sh" "$work/s-decl/vendor/up/tool.sh"
git -C "$work/s-decl" rm -q --cached INGREDIENTS.md
check_refused_exclusion
git -C "$work/s-decl" add INGREDIENTS.md
for g in check-comments.sh check-host-tools.sh check-shell-portability.sh; do
 printf '\n# edited locally\n' >> "$work/s-decl/vendor/up/tool.sh"
 rc=0
 out=$(cd "$work/s-decl" && sh "$SC/$g" 2>&1) || rc=$?
 expected=2
 [ "$g" != check-shell-portability.sh ] || expected=1
 if [ "$rc" != "$expected" ] || ! printf '%s\n' "$out" | grep -q 'refusing to skip any';then
  printf 'FAIL: %s accepted a changed vendored tree (%s): %s\n' "$g" "$rc" "$out"
  exit 1
 fi
 cp "$work/pinned-fixture/vendor/up/tool.sh" "$work/s-decl/vendor/up/tool.sh"
done


# spec: scripts/deviations.sh -- vendored: names one path, never a glob, and its component.
for bad in '- vendored:vendor/*: up: a glob' '- vendored: up: unscoped' '- vendored:vendor/up: no component given' '- vendored:/vendor/up: up: absolute'; do
  printf '## Conformance deviations\n%s\n' "$bad" > "$work/s-bare/INGREDIENTS.md"
  if out="$(sh "$SC/deviations.sh" "$work/s-bare" 2>&1)"; then echo "FAIL: deviations.sh must refuse [$bad]: $out"; exit 1; fi
done

# spec: scripts/check-family-conventions.sh -- the conventions gate on its compliant baseline.
gate() { (cd "$1" && sh "$S" 2>&1); }
full() {  # $1 = dir, $2 = declaration line or "", $3 = pin text or "", $4 = keep|drop the tree
  mkrepo "$1"
  [ -z "$2" ] || printf '%s\n' "$2" >> "$1/INGREDIENTS.md"
  vendor "$1"; [ "$4" = keep ] || rm -rf "$1/vendor"
  [ -z "$3" ] || pin "$1" "$3"
  (cd "$1" && git add -A) >/dev/null 2>&1
}
full "$work/f-decl" "$DECL" "$PIN" keep
out="$(gate "$work/f-decl")" || { echo "FAIL: the conventions gate must pass a declared, pinned vendored tree: $out"; exit 1; }

full "$work/f-spaces" '- vendored:vendor/up stream: up: an unmodified upstream tree' "$PIN" keep
git -C "$work/f-spaces" mv vendor/up 'vendor/up stream'
out="$(gate "$work/f-spaces")" || { echo "FAIL: the conventions gate split a pinned path containing spaces: $out"; exit 1; }

full "$work/f-bare" "" "$PIN" keep
if out="$(gate "$work/f-bare")"; then echo "FAIL: the conventions gate must fail the tree undeclared"; exit 1; fi
for want in 'vendor/up/TODO' 'unpinned:vendor/up/tool.sh' 'build/vendor-witness is a build output directory'; do
  printf '%s\n' "$out" | grep -qF "$want" || { echo "FAIL: undeclared, the gate should name $want: $out"; exit 1; }
done

full "$work/f-gone" "$DECL" "$PIN" drop
if out="$(gate "$work/f-gone")"; then echo "FAIL: a declaration whose path is missing must fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'vendored:vendor/up.*not a tracked directory' || { echo "FAIL: should say the path is not a tracked directory: $out"; exit 1; }

full "$work/f-unpinned" "$DECL" 'REF=v1.0' keep
if out="$(gate "$work/f-unpinned")"; then echo "FAIL: an unpinned declaration must fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'vendored:vendor/up.*TREE_SHA256' || { echo "FAIL: should say the tree has no TREE_SHA256: $out"; exit 1; }

full "$work/f-nocomp" "$DECL" "" keep
if out="$(gate "$work/f-nocomp")"; then echo "FAIL: a declaration naming no tracked component must fail"; exit 1; fi
printf '%s\n' "$out" | grep -q 'components/up/version' || { echo "FAIL: should name the missing components/up/version: $out"; exit 1; }

passed=1; echo "PASS: vendored-trees"
