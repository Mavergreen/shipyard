#!/bin/sh
# platform: host-agnostic -- use pinned Mach-O readers on a real archive created in scratch.
# spec: scripts/policy/recaulk-sdk-archive.awk -- only named hidden SDK shadows can be accepted; a package disclosure cannot approve visible overrides.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/recaulk-sdk-archive-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
clang=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
cd "$w"
cat > overlap.c <<'SRC'
__attribute__((visibility("hidden"))) int hidden_export(void) { return 2; }
int visible_export(void) { return 1; }
int new_api(void) { return 0; }
SRC
"$clang/bin/clang" --no-default-config --target=x86_64-apple-macos10.9 -c overlap.c -o overlap.o
"$clang/bin/llvm-ar" rcs librecaulk.a overlap.o
"$clang/bin/llvm-nm" -gU -m -A librecaulk.a > symbols
printf '_hidden_export\n_visible_export\n' > sdk
printf 'overlap.o _hidden_export reviewed image-local exception\n' > shadows
printf 'overlap.o _hidden_export\n' > packaged
run() {
  status=0
  LC_ALL=C awk -f "$scripts/policy/recaulk-sdk-archive.awk" sdk shadows packaged symbols > observations || status=$?
  if [ "$status" != "$1" ];then cat observations >&2;printf 'FAIL: got exit %s, expected %s\n' "$status" "$1" >&2;exit 1;fi
}
printf '_hidden_export\n' > sdk
run 0
awk -F '\t' '$1=="result" && $3=="exempt-with-record" && $4=="overlap.o:_hidden_export"{n++}END{exit n!=1}' observations
: > shadows
run 1
awk -F '\t' '$1=="result" && $3=="fail" && $4=="overlap.o:_hidden_export" && $5~/no accepted source exception/{n++}END{exit n!=1}' observations
printf 'overlap.o _hidden_export reviewed image-local exception\n' > shadows

printf '_hidden_export\n_visible_export\n' > sdk
printf 'overlap.o _visible_export\n' >> packaged
run 1
awk -F '\t' '$1=="result" && $3=="fail" && $4=="overlap.o:_visible_export" && $5~/visible.*packaged.*source/ {n++} END{exit n!=1}' observations
printf 'overlap.o _visible_export this wording cannot make a visible definition hidden\n' >> shadows
run 1
awk -F '\t' '$1=="result" && $3=="fail" && $4=="overlap.o:_visible_export"{n++}END{exit n!=1}' observations

printf 'overlap.o _hidden_export missing definition control\n' > shadows
printf '_visible_export\n' > sdk
run 1
awk -F '\t' '$1=="result" && $3=="fail" && $4=="overlap.o:_hidden_export" && $5~/no current/ {n++} END{exit n!=1}' observations
printf 'unreadable nm output\n' >> symbols
run 2
[ ! -s observations ]
printf 'PASS: policy-recaulk-sdk-archive\n'
