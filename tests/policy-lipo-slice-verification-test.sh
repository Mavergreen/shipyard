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
checker=$here/scripts/lipo-merge-tree.sh
sh "$checker" --a "$w/a" --b "$w/b" --out "$w/good" --require-archs 'x86_64 i386'
for path in tool libtool.a;do
  "$LIPO" -thin x86_64 "$w/good/$path" -output "$w/left"
  "$LIPO" -thin i386 "$w/good/$path" -output "$w/right"
  cmp "$w/left" "$w/a/$path"
  cmp "$w/right" "$w/b/$path"
done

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
