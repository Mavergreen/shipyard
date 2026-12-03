#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-observation.sh -- an exception locator must resolve within the source snapshot; ignored files cannot silently authorize a native compatibility decision.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
. "$here/tests/lib/release_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-source.XXXXXX");trap 'rm -rf "$w"' EXIT
release_fixture "$w";r=$w/product
printf 'program\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
printf 'ignored-review.json\n' >> "$r/.gitignore"
printf '{}\n' > "$r/ignored-review.json"
printf '\n## Conformance deviations\n\n- objc-api:widget-*: evidence=ignored-review.json#fixture ignored source locator fixture\n' >> "$r/INGREDIENTS.md"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="identity" && $2=="package" {$3="false"} {print}' "$w/context" > "$w/no-package"
mkdir "$w/dist"
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
NM=$cl/bin/llvm-nm;LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export NM LIPO OTOOL STRINGS AR
printf 'int main(void){return 99;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/dist/widget-1.2-mavericks.1"
sh "$here/scripts/release-plan.sh" --root "$r" --context "$w/no-package" --out "$w/plan"
sh "$here/scripts/policy/artifact-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --evidence "$w/conformance" > "$w/out" 2> "$w/error" || { echo 'FAIL: genuine ignored-reference conformance fixture';cat "$w/error";exit 1; }
rc=0
sh "$here/scripts/policy/compatibility-observation.sh" produce --root "$r" --plan "$w/plan" --dist "$w/dist" --artifact-evidence "$w/conformance" --evidence "$w/compatibility" > "$w/out" 2> "$w/error" || rc=$?
[ "$rc" = 2 ] && [ ! -e "$w/compatibility" ] && grep -q 'ignored reference' "$w/error" || { echo "FAIL: source-invisible exception locator returned $rc or started evidence";cat "$w/error";exit 1; }
printf 'PASS: policy-compatibility-source\n'
