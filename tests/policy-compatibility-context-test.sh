#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-observation.sh -- fresh reader invocation and actual reference bytes invalidate old raw-program observations before verification output.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-context.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist" "$w/trusted" "$w/readers"
cp -R "$here/scripts" "$w/trusted/scripts"
mkdir -p "$w/trusted/components/drydock" "$w/trusted/reference"
cp "$here/components/drydock/version" "$w/trusted/components/drydock/version"
references=$(sh "$here/scripts/objc-reference-dir.sh")
cp -pR "$references" "$w/trusted/reference/objc"
scripts=$w/trusted/scripts
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
printf '%s\n' "$cl/bin/llvm-nm" > "$w/readers/program"
cat > "$w/readers/reader" <<'READER'
#!/bin/sh
case "$0" in */broken)printf invoked > "${0}.ran";exit 55;;esac
IFS= read -r program < "${0%/*}/program"
exec "$program" "$@"
READER
chmod 755 "$w/readers/reader"
ln -s reader "$w/readers/normal";ln -s reader "$w/readers/broken"
NM=$w/readers/normal;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'int main(void){return 99;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/dist/widget-1.2-mavericks.1"
sh "$scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
sh "$scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/conformance" > "$w/out" 2> "$w/error" || { echo 'FAIL: actual context fixture conformance';cat "$w/error";exit 1; }
rc=0
MAVERGREEN_OBJC_BUILD_EVIDENCE="$w/undeclared-evidence" sh "$scripts/policy/compatibility-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$w/conformance" --evidence "$w/ambient" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/ambient" ] || { echo "FAIL: unsupported ambient build context silently ignored ($rc)";cat "$w/error";exit 1; }
sh "$scripts/policy/compatibility-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$w/conformance" --evidence "$w/compatibility" > "$w/out" 2> "$w/error" || { echo 'FAIL: real pinned analyzer and copied references';cat "$w/error";exit 1; }
verify() {
 name=$1;expected=$2;rc=0
 sh "$scripts/policy/compatibility-observation.sh" verify --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$w/conformance" --evidence "$w/compatibility" --out "$w/$name" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: $name returned $rc expected $expected";cat "$w/error";exit 1; }
 if [ "$expected" = 2 ];then [ ! -e "$w/$name" ] || { echo 'FAIL: stale context published verification';exit 1; };fi
}
verify unchanged 0
NM=$w/readers/broken;export NM
verify changed-invocation 2
[ ! -e "$w/readers/broken.ran" ] || { echo 'FAIL: stale reader invocation executed';exit 1; }
NM=$w/readers/normal;export NM
find "$w/trusted/reference/objc" -type f -print > "$w/reference-files"
IFS= read -r reference_file < "$w/reference-files"
cp -p "$reference_file" "$w/reference-saved"
printf '\n' >> "$reference_file"
verify changed-reference 2
cp -p "$w/reference-saved" "$reference_file"
printf '1.3\n' > "$r/UPSTREAM_VERSION"
verify changed-source 2
printf 'PASS: policy-compatibility-context\n'
