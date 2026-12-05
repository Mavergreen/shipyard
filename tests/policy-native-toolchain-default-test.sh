#!/bin/sh
# platform: host-agnostic -- every host checks refusal paths and native Mavericks exercises Mach-O output.
# spec: scripts/policy/native-toolchain-default.sh -- resolve one installed toolchain and verify the default linked target before running it.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/native-toolchain-default-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: native toolchain defaults: %s\n' "$1" >&2; cat "$w/log" >&2; exit 1; }
probe() { sh "$scripts/policy/native-toolchain-default.sh" "$@" > "$w/log" 2>&1; }
mkdir "$w/missing"
rc=0; probe "$w/missing" "$w/undeclared" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/undeclared" ] || fail 'block when the host or product cannot be measured'
case "$(uname -s):$(uname -r):$(uname -m)" in
  Darwin:13.*:x86_64) ;;
  *) grep -Fq 'requires a native Mavericks host' "$w/log" || fail 'wrong host reason'; printf 'PASS: policy-native-toolchain-default (host refusal)\n'; exit 0;;
esac
grep -Fq 'a regular installed product manifest' "$w/log" || fail 'missing manifest reason'
clang=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$scripts/fetch_sdk.sh")
mkdir -p "$w/clang22/bin"
cp "$clang/mavergreen.plist" "$w/clang22/mavergreen.plist"
for tool in llvm-lipo llvm-otool; do cp "$clang/bin/$tool" "$w/clang22/bin/$tool"; done
printf '#include <stdio.h>\nint main(void) { return puts("Shipyard native target") < 0; }\n' > "$w/candidate.c"
for floor in 10.9 10.10; do
  "$clang/bin/clang" --no-default-config -target "x86_64-apple-macos$floor" -isysroot "$sdk" \
    -fuse-ld=lld --ld-path="$clang/bin/ld64.lld" "$w/candidate.c" -o "$w/candidate-$floor"
done
cat > "$w/clang22/bin/clang" <<'SH'
#!/bin/sh
set -eu
while [ "$#" -gt 0 ]; do
  if [ "$1" = -o ]; then cp "$(dirname "$0")/candidate" "$2"; exit 0; fi
  shift
done
exit 1
SH
chmod +x "$w/clang22/bin/clang"
ln -s clang "$w/clang22/bin/clang++"
cp "$w/candidate-10.9" "$w/clang22/bin/candidate"
probe "$w/clang22" "$w/positive" || fail 'accept both complete native outputs'
sh "$scripts/policy/format.sh" validate "$w/positive"
awk -F '\t' '$1=="result" && $2=="target-default" && $3=="pass"{seen[$4]++} END{exit !(seen["clang"]==1 && seen["clang++"]==1)}' \
  "$w/positive" || fail 'measure both compiler entry points'
cp "$w/candidate-10.10" "$w/clang22/bin/candidate"
rc=0; probe "$w/clang22" "$w/negative" || rc=$?
[ "$rc" = 1 ] && awk -F '\t' '$1=="result" && $2=="target-default" && $3=="fail"{n++} END{exit n!=2}' "$w/negative" ||
  fail 'reject both unsuitable output floors'
cp "$w/candidate-10.9" "$w/clang22/bin/candidate"
cp -p "$w/clang22/bin/clang" "$w/outside-clang"
rm "$w/clang22/bin/clang++"
ln -s "$w/outside-clang" "$w/clang22/bin/clang++"
rc=0; probe "$w/clang22" "$w/escape" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/escape" ] && grep -Fq 'cannot identify bin/clang++ inside the selected product' "$w/log" ||
  fail 'refuse a linked foreign compiler'
printf 'PASS: policy-native-toolchain-default\n'
