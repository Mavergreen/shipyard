#!/bin/sh
# platform: host-agnostic -- the pinned compiler builds Darwin artifacts and the pinned analyzer reads their bytes.
# spec: scripts/objc-compat.sh and scripts/objc-resolve.sh -- an artifact's matching dSYM resolves an inline frame and binds the strict result.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/objc-dsym.XXXXXX")
trap 'rm -rf "$w"' EXIT
cl=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$scripts/fetch_sdk.sh" --arch x86_64)
refs=$(sh "$scripts/objc-reference-dir.sh")
NM=$cl/bin/llvm-nm; LIPO=$cl/bin/llvm-lipo; OTOOL=$cl/bin/llvm-otool; STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL STRINGS
cat > "$w/fixture.c" <<'C'
#include <objc/message.h>
#include <objc/runtime.h>
typedef void *Object;
typedef Object (*Message)(Object, SEL);
Object probe_leaf(void) __asm__("__RNvCs5Probe_4demo4leaf");
Object probe_caller(void) __asm__("__RNvCs5Probe_4demo6caller");
__attribute__((always_inline)) inline Object probe_leaf(void) {
    return ((Message)objc_msgSend)((Object)objc_getClass("NSString"), sel_registerName(FIXTURE_SELECTOR));
}
__attribute__((noinline, used)) Object probe_caller(void) { return probe_leaf(); }
int main(int argc, char **argv) {
    (void)argv;
    return argc > 3 && probe_caller() != 0;
}
C
compile() {
 name=$1; selector=$2
 mkdir -p "$w/$name/bin"
 "$cl/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -isysroot "$sdk" -O2 -g \
  "-DFIXTURE_SELECTOR=\"$selector\"" -c "$w/fixture.c" -o "$w/$name/fixture.o" || exit 1
 "$cl/bin/clang" --no-default-config -target x86_64-apple-macos10.9 -isysroot "$sdk" -fuse-ld=lld \
  -Wl,-platform_version,macos,10.9,10.9 -Wl,-dead_strip "$w/$name/fixture.o" -framework Foundation -lobjc \
  -o "$w/$name/bin/probe" || exit 1
 "$cl/bin/dsymutil" -j 1 "$w/$name/bin/probe" -o "$w/$name/example dSYM.dSYM" || exit 1
}
compile unsupported notPresentOnMavericks
compile supported description
cat > "$w/reviewed.json" <<'JSON'
{"schema":2,"kind":"objc-build-evidence","crates":[{"name":"demo","version":"1.0.0"}],"guards":[],"type_evidence":[],"position_evidence":[{"id":"inline-leaf","path":"demo::leaf"}]}
JSON
artifact=$w/unsupported/bin/probe
dsym="$w/unsupported/example dSYM.dSYM"
if sh "$scripts/objc-resolve.sh" --artifact "$artifact" --reviewed "$w/reviewed.json" --output "$w/unresolved.json" > "$w/log" 2>&1;then
 echo 'FAIL: inline frame was available without the dSYM';exit 1
fi
[ ! -e "$w/unresolved.json" ] && grep -q 'stale-build-evidence.*inline-leaf' "$w/log"
sh "$scripts/objc-resolve.sh" --artifact "$artifact" --reviewed "$w/reviewed.json" --output "$w/resolved.json" --dsym "$dsym"
grep -q '"inlined_path"' "$w/resolved.json"
grep -q 'demo::caller' "$w/resolved.json"
grep -q 'demo::leaf' "$w/resolved.json"
fail() { echo "FAIL: $*";cat "$w/log";exit 1; }
guard() {
 run_name=$1;expected=$2;use_dsym=$3;binary=$4;override=${5:-}
 mkdir -p "$w/$run_name.reports"
 rc=0
 MAVERGREEN_OBJC_STRICT=1 MAVERGREEN_OBJC_REFERENCES="$refs" MAVERGREEN_OBJC_DSYM="$use_dsym" \
  MAVERGREEN_OBJC_REPORT_DIR="$w/$run_name.reports" MAVERGREEN_OBJC_ROOT="${binary%/bin/*}" OBJC_COMPAT="$override" \
  sh "$scripts/assert_binary_compatible.sh" "$binary" > "$w/log" 2>&1 || rc=$?
 [ "$rc" = "$expected" ] || fail "$run_name returned $rc, expected $expected"
}
guard supported 0 "$w/supported/example dSYM.dSYM" "$w/supported/bin/probe"
guard unsupported 1 "$dsym" "$artifact"
digest=$(shasum -a 256 < "$dsym/Contents/Resources/DWARF/probe")
grep -qF "\"dsym\": {\"sha256\": \"${digest%% *}\"}" "$w/unsupported.reports/1.probe.objc-compat.json"
grep -q 'notPresentOnMavericks.*unsupported' "$w/log"
guard dwarf-file 1 "$dsym/Contents/Resources/DWARF/probe" "$artifact"
guard mismatch 4 "$w/supported/example dSYM.dSYM" "$artifact"
grep -q 'dsym-mismatch' "$w/log"
guard optional 0 '' "$w/supported/bin/probe"
cat > "$w/ignores-dsym" <<'SH'
#!/bin/sh
while [ "$#" -gt 0 ];do
 case "$1" in
  --artifact) artifact_hash=$(shasum -a 256 < "$2");;
  --references) reference_hash=$(shasum -a 256 < "$2/manifest.json");;
  --report) report=$2;;
 esac
 shift 2
done
printf '{"mode": "strict", "complete_within_boundary": true, "inputs": {"artifact": {"path": "bin/probe", "sha256": "%s"}, "references": {"manifest_sha256": "%s"}}, "findings": []}\n' "${artifact_hash%% *}" "${reference_hash%% *}" > "$report"
SH
chmod +x "$w/ignores-dsym"
guard ignored 4 "$dsym" "$artifact" "$w/ignores-dsym"
grep -q 'does not record the supplied dSYM digest' "$w/log"
printf 'PASS: objc-dsym-evidence\n'
