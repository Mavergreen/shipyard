#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/native-build.md -- replay a complete retained stage without granting execution authority to its evidence.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/native-recaulk-stage-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
mkdir -p "$w/runner/scripts" "$w/input/source/build" "$w/input/stage/lib/stand-in" \
 "$w/input/stage/share/recaulk" "$w/input/stage/share/sdk-metadata" "$w/input/stage/bin"
mkdir "$w/runner/scripts/policy"
for file in native-recaulk-stage.sh snapshot.sh format.sh mavericks-runtime-host.sh; do
 cp "$here/scripts/policy/$file" "$w/runner/scripts/policy/"
done
cp "$here/scripts/sdk-pins.sh" "$w/runner/scripts/sdk-pins.sh"
policy=$w/runner/scripts/policy
check=$policy/native-recaulk-stage.sh
input=$w/input
revision=1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb
printf 'tracked build program fixture\n' > "$input/source/build/build-lib.sh"
cp -R "$input/source" "$w/recaulk-$revision"
cd "$w"
tar -czf "$input/source.tar.gz" "recaulk-$revision"
for tool in clang35 receipt-libclang37 drydock-objc gnu-make sdk.tar.xz; do printf '%s\n' "$tool" > "$input/$tool";done
for file in source.tar.gz clang35 receipt-libclang37 drydock-objc gnu-make; do
 digest=$(shasum -a 256 < "$input/$file");printf '%s\t%s\n' "$file" "${digest%% *}"
done > "$policy/native-recaulk-stage.pins"
sdk=$(shasum -a 256 < "$input/sdk.tar.xz"); sdk=${sdk%% *}
sed "s/fcf88ce8ff0dd3248b97f4eb81c7909f2cc786725de277f4d05a2b935cc49de0/$sdk/g" "$here/scripts/sdk-pins.sh" > "$w/runner/scripts/sdk-pins.sh"
for file in lib/libRecaulkSystem.dylib lib/librecaulk.a lib/librecaulk-cxxabi-exports.a lib/librecaulk-objc.a \
 lib/stand-in/libRecaulkAppKit.dylib share/recaulk/objc-source.receipt share/sdk-metadata/recipes.json bin/recaulk-config;do
 printf '%s\n' "$file" > "$input/stage/$file"
done
{
 printf 'schema\tshipyard-native-recaulk-invocation/v1\nentrypoint\tbuild/build-lib.sh\n'
 printf 'shipyard-commit\t%s\n' "$revision"
} > "$input/invocation.tsv"
{
 printf '# objc-source-receipt 1\nprofile\trecaulk-objc-x86_64-10.9\n'
 i=0;while [ "$i" -lt 28 ];do
  printf 'input\tinput-%s\tdigest\n' "$i"
  if [ "$i" -lt 20 ];then printf 'unit\tunit-%s\n' "$i";fi
  i=$((i + 1))
 done
} > "$input/stage/share/recaulk/objc-source.receipt"
printf 'Darwin\t13.4.0\tx86_64\tx86_64\t10.9.5\tMacPro6,1\n' > "$input/host.tsv"
printf '0\n' > "$input/process-status"
printf '%s\n' '/scratch/22.1.8-mavericks.35/clang22/bin/clang --target=x86_64-apple-macos10.9 -isysroot /scratch/MacOSX10.9.sdk' \
 'objc-source-inventory: 28 inputs, 20 units, receipt /scratch/build/work/x86_64/objc-companion/objc-source.receipt' \
 '/scratch/build/stage/usr/local/mavergreen/recaulk' '/scratch/build' > "$input/build.log"
run() {
 expected=$1;shift
 rc=0
 sh "$check" "$@" > "$w/stdout" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { cat "$w/stdout" "$w/error";printf 'FAIL: got exit %s, expected %s\n' "$rc" "$expected";exit 1; }
}
run 0 record "$input" "$w/report"
grep -Fq "$(printf 'result\tnative-build\tpass\trecaulk')" "$w/report"
grep -Fq "$(printf 'identity\texecution-authority\tnone')" "$w/report"
run 0 verify "$input" "$w/report"
run 2 record "$input" "$input/report"
printf '\n' >> "$input/stage/lib/librecaulk.a"
run 1 verify "$input" "$w/report"
printf '1\n' > "$input/process-status"
run 1 record "$input" "$w/failed"
[ ! -e "$w/failed" ]
printf '0\n' > "$input/process-status"
printf 'unrelated output\n' >> "$input/build.log"
run 2 record "$input" "$w/failed"
sed '$d' "$input/build.log" > "$w/log";mv "$w/log" "$input/build.log"
printf 'wrong clang\n' >> "$input/clang35"
run 2 record "$input" "$w/failed"
printf 'clang35\n' > "$input/clang35"
printf 'replaced source\n' >> "$input/source/build/build-lib.sh"
run 2 record "$input" "$w/failed"
cp "$w/recaulk-$revision/build/build-lib.sh" "$input/source/build/build-lib.sh"
printf 'invalid build invocation\n' >> "$input/invocation.tsv"
run 2 record "$input" "$w/failed"
sed '$d' "$input/invocation.tsv" > "$w/invocation";mv "$w/invocation" "$input/invocation.tsv"
printf 'Linux\t6.1.0\tx86_64\tx86_64\t10.9.5\tMacPro6,1\n' > "$input/host.tsv"
run 2 record "$input" "$w/failed"
printf 'Darwin\t13.4.0\tx86_64\tx86_64\t10.9.5\tMacPro6,1\n' > "$input/host.tsv"
mv "$input/stage/lib" "$w/other-lib";ln -s "$w/other-lib" "$input/stage/lib"
run 2 record "$input" "$w/failed"
printf 'PASS: policy-native-recaulk-stage\n'
