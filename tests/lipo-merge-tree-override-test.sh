#!/bin/sh
# platform: host-agnostic
#   usage: lipo-merge-tree-override-test.sh
#          Every lipo call lipo-merge-tree.sh makes must go through LIPO, so a cross toolchain can
#          supply the Mach-O reader. A stub LIPO answers -info and -create from plain fixture files,
#          so this needs no clang and no real Mach-O, and runs on Linux.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/lipo-merge-tree.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/lipo-merge-override.XXXXXX")"; trap 'rm -rf "$w"' EXIT
export LMT_LOG="$w/lipo.log"
mkdir -p "$w/lipo dir"
cat > "$w/lipo dir/lipo-stub" <<'STUB'
#!/bin/sh
echo "$*" >> "$LMT_LOG"
archs_of() { head -1 "$1" | sed 's/^MACHO://'; }
case "$1" in
  -info)
    if head -1 "$2" 2>/dev/null | grep -q '^MACHO:'; then
      echo "Architectures in the fat file: $2 are: $(archs_of "$2")"
      exit 0
    fi
    echo "$2 is not a fat file" >&2; exit 1 ;;
  -create)
    printf 'MACHO:%s %s\n' "$(archs_of "$2")" "$(archs_of "$3")" > "$5"
    exit 0 ;;
  *) echo "lipo-stub: unexpected $*" >&2; exit 2 ;;
esac
STUB
chmod +x "$w/lipo dir/lipo-stub"

mk() {  # $1 = tree  $2 = the archs of the fixture Mach-O at bin/tool
  mkdir -p "$1/bin" "$1/share/x" "$1/App.app/Contents"
  printf 'MACHO:%s\n' "$2" > "$1/bin/tool"
  echo same > "$1/share/x/data.txt"
  ln -s tool "$1/bin/tool-link"
}
mk "$w/a" x86_64; mk "$w/b" arm64
echo a > "$w/a/App.app/Contents/Info.plist"; echo b > "$w/b/App.app/Contents/Info.plist"

if LIPO="$w/lipo dir/lipo-stub" sh "$S" --a "$w/a" --b "$w/b" --out "$w/o1" >/dev/null 2>&1; then
  echo "FAIL: an undeclared difference in a non-Mach-O file must be refused"; exit 1
fi

LIPO="$w/lipo dir/lipo-stub" sh "$S" --a "$w/a" --b "$w/b" --out "$w/o2" \
  --allow-differ App.app/Contents/Info.plist --require-archs "arm64 x86_64" >/dev/null \
  || { echo "FAIL: merge through the LIPO override must succeed"; exit 1; }
[ "$(cat "$w/o2/bin/tool")" = "MACHO:x86_64 arm64" ] \
  || { echo "FAIL: bin/tool was not merged through the stub: $(cat "$w/o2/bin/tool")"; exit 1; }
grep -q -- '^-info ' "$LMT_LOG" || { echo "FAIL: -info did not go through LIPO"; exit 1; }
grep -q -- '^-create ' "$LMT_LOG" || { echo "FAIL: -create did not go through LIPO"; exit 1; }

if LIPO="$w/lipo dir/lipo-stub" sh "$S" --a "$w/a" --b "$w/b" --out "$w/o3" \
  --allow-differ App.app/Contents/Info.plist --require-archs "ppc x86_64" >/dev/null 2>&1; then
  echo "FAIL: --require-archs must refuse a missing arch read through LIPO"; exit 1
fi
[ ! -d "$w/o3" ] || { echo "FAIL: failed arch validation must not leave OUT dir"; exit 1; }

echo "PASS: lipo-merge-tree LIPO override"

cp -R "$here/../scripts" "$w/scripts"
cat > "$w/scripts/fetch_clang22.sh" <<'STUB'
#!/bin/sh
[ -n "${STUB_CL:-}" ] || { echo "fetch_clang22-stub: nothing to fetch" >&2; exit 1; }
echo "$1" > "$STUB_CL/asked"; printf '%s\n' "$STUB_CL"
STUB
mkdir -p "$w/cl/bin" "$w/bare"; cp "$w/lipo dir/lipo-stub" "$w/cl/bin/llvm-lipo"
for t in awk cat chmod cmp cp cut dd diff dirname find grep head mkdir mktemp mv od readlink rm sed sh sort tr uname wc; do
  ln -s "$(command -v "$t")" "$w/bare/$t"
done
bare() {  # a Linux with no LIPO, no installed clang22 and no llvm-lipo on PATH
  env -u LIPO -u OTOOL -u NM -u AR PATH="$w/bare" SHIPYARD_MACH_HOST=Linux SHIPYARD_MG_PREFIX="$w/none" "$@"
}
bare STUB_CL="$w/cl" sh "$w/scripts/lipo-merge-tree.sh" --a "$w/a" --b "$w/b" --out "$w/o3" \
  --allow-differ App.app/Contents/Info.plist --require-archs "arm64 x86_64" >/dev/null \
  || { echo "FAIL: off macOS with no LIPO and no installed clang22, the merge must use the pinned clang22 it fetches"; exit 1; }
grep -q '/components/clang22$' "$w/cl/asked" || { echo "FAIL: the clang22 fetched must be the one shipyard pins"; exit 1; }
if bare sh "$w/scripts/lipo-merge-tree.sh" --a "$w/a" --b "$w/b" --out "$w/o4" \
  --allow-differ App.app/Contents/Info.plist >/dev/null 2>"$w/err"; then
  echo "FAIL: with no lipo to be had, the merge must fail"; exit 1
fi
grep -q 'no lipo' "$w/err" || { echo "FAIL: a missing lipo must be named, not read as 'not Mach-O': $(cat "$w/err")"; exit 1; }
mkdir "$w/c"; echo same > "$w/c/x"; cp -R "$w/c" "$w/d"
bare sh "$w/scripts/lipo-merge-tree.sh" --a "$w/c" --b "$w/d" --out "$w/o5" >/dev/null 2>"$w/err" \
  || { echo "FAIL: identical trees need no lipo: $(cat "$w/err")"; exit 1; }
