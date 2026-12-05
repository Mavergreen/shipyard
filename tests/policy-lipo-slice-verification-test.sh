#!/bin/sh
# platform: host-agnostic
# spec: scripts/lipo-merge-tree.sh -- recognize an output with correct architectures and the wrong bytes, including replacements of archive slices.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/lipo-slice-readback.XXXXXX")
trap 'rm -rf "$w"' EXIT
prefix=${SHIPYARD_CLANG_TEST_PREFIX:-$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")}
LIPO=$prefix/bin/llvm-lipo
cc=$prefix/bin/clang
archive=$prefix/bin/llvm-ar
export LIPO
mkdir "$w/a" "$w/b"
printf '%s\n' 'int tool(void) { return 1; }' > "$w/one.c"
printf '%s\n' 'int tool(void) { return 2; }' > "$w/two.c"
"$cc" --no-default-config --target=x86_64-apple-macos10.9 -O0 -c "$w/one.c" -o "$w/a/tool"
"$cc" --no-default-config --target=i386-apple-macos10.9 -O0 -c "$w/one.c" -o "$w/b/tool"
"$cc" --no-default-config --target=x86_64-apple-macos10.9 -O0 -c "$w/two.c" -o "$w/alternate"
"$archive" rcs "$w/a/libtool.a" "$w/a/tool"
"$archive" rcs "$w/b/libtool.a" "$w/b/tool"
printf 'common data\n' > "$w/a/notice"
cp "$w/a/notice" "$w/b/notice"
ln -s tool "$w/a/tool-link"
ln -s tool "$w/b/tool-link"
checker=$here/scripts/lipo-merge-tree.sh
sh "$checker" --a "$w/a" --b "$w/b" --out "$w/good" --require-archs 'x86_64 i386'
for path in tool libtool.a;do
  "$LIPO" -thin x86_64 "$w/good/$path" -output "$w/left"
  "$LIPO" -thin i386 "$w/good/$path" -output "$w/right"
  cmp "$w/left" "$w/a/$path"
  cmp "$w/right" "$w/b/$path"
done

# spec: scripts/lipo-merge-tree.sh -- remeasure an existing candidate without changing it or accepting copied path substitutions.
sh "$checker" --a "$w/a" --b "$w/b" --verify "$w/good" --require-archs 'x86_64 i386'
overlap_rc=0
TMPDIR="$w/good" sh "$checker" --a "$w/a" --b "$w/b" --verify "$w/good" > "$w/out" 2> "$w/error" || overlap_rc=$?
[ "$overlap_rc" = 2 ] && grep -Fq 'temp directory overlaps a verified tree' "$w/error"
scope_rc=0
sh "$here/scripts/policy/toolchain-bin-merge.sh" "$prefix" "$w/a" "$w/b" "$w/good" > "$w/out" 2> "$w/error" || scope_rc=$?
[ "$scope_rc" = 2 ] && grep -Fq 'x86 bin does not match the published .37 native package' "$w/error"
mkdir "$w/a/extra-directory"
scope_rc=0
sh "$here/scripts/policy/toolchain-bin-merge.sh" "$prefix" "$w/a" "$w/b" "$w/good" > "$w/out" 2> "$w/error" || scope_rc=$?
[ "$scope_rc" = 2 ] && grep -Fq 'x86 bin does not have the published flat directory layout' "$w/error"
rmdir "$w/a/extra-directory"
cp -R "$w/good" "$w/candidate"
"$LIPO" -create "$w/alternate" "$w/b/tool" -output "$w/replacement"
mv "$w/replacement" "$w/candidate/tool"
verify_fail() {
  wanted=$1;pattern=$2;rc=0
  sh "$checker" --a "$w/a" --b "$w/b" --verify "$w/candidate" --require-archs 'x86_64 i386' > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" = "$wanted" ] && [ -d "$w/candidate" ] && grep -Fq "$pattern" "$w/error" || { cat "$w/error" >&2;exit 1; }
}
verify_fail 1 'tool x86_64 slice differs from its input'
"$LIPO" -thin x86_64 "$w/candidate/tool" -output "$w/retained"
cmp "$w/retained" "$w/alternate"
cp "$w/good/tool" "$w/candidate/tool"
printf 'different data\n' > "$w/candidate/notice"
verify_fail 1 'candidate notice differs from its inputs'
cp "$w/good/notice" "$w/candidate/notice"
rm "$w/candidate/tool-link";ln -s notice "$w/candidate/tool-link"
verify_fail 1 'candidate symlink tool-link differs from its inputs'
rm "$w/candidate/tool-link";ln -s tool "$w/candidate/tool-link"
mkdir "$w/candidate/extra-directory"
verify_fail 1 'candidate has different directory paths'

cat > "$w/lipo-stub" <<'SH'
#!/bin/sh
# platform: host-agnostic
# spec: policy-lipo-slice-verification-test.sh -- substitute a same-architecture object during creation.
if [ "$1" = -create ] && [ "${2##*/}" = tool ];then
  if [ -n "${LIPO_EXTRA:-}" ];then
    set -- "$1" "$2" "$3" "$LIPO_EXTRA" "$4" "$5"
  else
    set -- "$1" "$LIPO_REPLACEMENT" "$3" "$4" "$5"
  fi
fi
exec "$LIPO_REAL" "$@"
SH
chmod 755 "$w/lipo-stub"
rc=0
LIPO_REAL="$LIPO" LIPO_REPLACEMENT="$w/alternate" LIPO="$w/lipo-stub" \
  sh "$checker" --a "$w/a" --b "$w/b" --out "$w/wrong" --require-archs 'x86_64 i386' > "$w/out" 2> "$w/error" || rc=$?
if [ "$rc" -ne 1 ] || [ -e "$w/wrong" ] || ! grep -Fq 'tool x86_64 slice differs from its input' "$w/error";then
  cat "$w/out" "$w/error" >&2
  printf 'FAIL: wrong same-architecture output returned %s\n' "$rc" >&2
  exit 1
fi
if "$cc" --no-default-config --target=x86_64h-apple-macos10.9 -O0 -c "$w/one.c" -o "$w/extra" > "$w/extra.log" 2>&1;then
  rc=0
  LIPO_REAL="$LIPO" LIPO_EXTRA="$w/extra" LIPO="$w/lipo-stub" \
    sh "$checker" --a "$w/a" --b "$w/b" --out "$w/added" --require-archs 'x86_64 i386' > "$w/out" 2> "$w/error" || rc=$?
  [ "$rc" -eq 1 ] && [ ! -e "$w/added" ] && grep -Fq 'tool output architectures differ from its inputs' "$w/error"

  mkdir "$w/fat-a" "$w/fat-b"
  "$LIPO" -create "$w/a/tool" "$w/b/tool" -output "$w/fat-a/tool"
  cp "$w/extra" "$w/fat-b/tool"
  sh "$checker" --a "$w/fat-a" --b "$w/fat-b" --out "$w/fat-out" --require-archs 'x86_64 i386 x86_64h'
  "$LIPO" -thin x86_64 "$w/fat-out/tool" -output "$w/readback"
  cmp "$w/readback" "$w/a/tool"
fi
printf 'PASS: policy-lipo-slice-verification\n'
