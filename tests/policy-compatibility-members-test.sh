#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/compatibility-members.sh -- complete native discovery reconciles slices and identities, refuses unknown targets and propagates cannot-measure without completed output.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/compatibility-members-test.XXXXXX");trap 'rm -rf "$w"' EXIT
cl=$(sh "$here/scripts/fetch_clang22.sh" "$here/components/clang22")
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;export LIPO OTOOL
mkdir "$w/dist" "$w/source"
printf 'int main(void){return 99;}\n' > "$w/main.c"
"$cl/bin/clang" --no-default-config -w -nostdlib -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target x86_64-apple-macos10.9 -Wl,-e,_main -Wl,-platform_version,macos,10.9,10.9 "$w/main.c" -o "$w/dist/program"
printf 'artifact\tfirst\tprogram\tprogram\tx86_64\n' > "$w/inventory"
sh "$here/scripts/macho-slices.sh" --require-readable "$w/dist/program" > "$w/slices"
shasum -a 256 < "$w/dist/program" > "$w/hash";read -r digest rest < "$w/hash"
while read -r arch filetype min sdk;do printf 'macho program program %s %s %s %s %s\n' "$arch" "$filetype" "$min" "$sdk" "$digest";done < "$w/slices" > "$w/facts"
run() {
 name=$1;expected=$2;rc=0
 sh "$here/scripts/policy/compatibility-members.sh" "$w/inventory" "$w/facts" "$w/dist" "$w/source" "$w/$name" > "$w/out" 2> "$w/error" || rc=$?
 [ "$rc" = "$expected" ] || { echo "FAIL: member discovery $name returned $rc expected $expected";cat "$w/error";exit 1; }
 [ "$rc" = 0 ] || [ ! -e "$w/$name" ] || { echo 'FAIL: incomplete member discovery retained output';exit 1; }
}
run complete 0
awk -F '\t' 'NF==8 && $1=="first" && $2=="first" && $3=="program" && $5=="program" && $6=="x86_64" && $7=="tree" {n++} END{exit n!=1}' "$w/complete/programs.tsv" || { echo 'FAIL: complete member identity';exit 1; }
cp "$w/facts" "$w/original-facts"
: > "$w/facts"
run omitted-fact 2
cp "$w/original-facts" "$w/facts"
cat "$w/original-facts" >> "$w/facts"
run duplicate-fact 2
cp "$w/original-facts" "$w/facts"
printf 'artifact\tfirst\tprogram\tprogram\t-\n' > "$w/inventory"
run unknown-target 2
cp "$w/dist/program" "$w/dist/second"
printf 'artifact\tfirst\tprogram\tprogram\tx86_64\nartifact\tfirst\tprogram\tsecond\tx86_64\n' > "$w/inventory"
cp "$w/original-facts" "$w/facts"
sed 's/^macho program program /macho second second /' "$w/original-facts" >> "$w/facts"
run repeated-member 2
printf 'artifact\tfirst\tprogram\tprogram\tx86_64\n' > "$w/inventory"
cp "$w/original-facts" "$w/facts"
printf '#!/bin/sh\nexit 1\n' > "$w/failed-reader";chmod 755 "$w/failed-reader"
LIPO=$w/failed-reader;export LIPO
run cannot-measure 4
printf 'PASS: policy-compatibility-members\n'
