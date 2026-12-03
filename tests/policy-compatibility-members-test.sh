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
# spec: scripts/policy/compatibility-members.sh -- a source kind declaration cannot hide an actual outer native image.
cp "$w/dist/program" "$w/dist/opaque"
for auxiliary_kind in data feed notes build-info;do
 printf 'artifact\tfirst\tprogram\tprogram\tx86_64\nartifact\tauxiliary\t%s\topaque\t-\n' "$auxiliary_kind" > "$w/inventory"
 run "native-as-$auxiliary_kind" 2
done
printf 'ordinary data\n' > "$w/dist/opaque"
printf 'artifact\tfirst\tprogram\tprogram\tx86_64\nartifact\tauxiliary\tdata\topaque\t-\n' > "$w/inventory"
run actual-data 0
printf 'artifact\tauxiliary\tdata\topaque\t-\n' > "$w/inventory"
cp "$w/facts" "$w/native-facts"
: > "$w/facts"
run no-native-subjects 2
grep -q 'no program or container compatibility subjects were declared' "$w/error" || { echo 'FAIL: missing candidate set failed without its declared cause';cat "$w/error";exit 1; }
cp "$w/native-facts" "$w/facts"
printf 'artifact\tfirst\tprogram\tprogram\tx86_64\n' > "$w/inventory"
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
# spec: scripts/policy/compatibility-members.sh -- all outer kinds are visited while real package and standalone member paths still use their existing readers.
LIPO=$cl/bin/llvm-lipo;OTOOL=$cl/bin/llvm-otool;NM=$cl/bin/llvm-nm;STRINGS=$cl/bin/llvm-strings;AR=$cl/bin/llvm-ar
export LIPO OTOOL NM STRINGS AR
rm "$w/dist/second"
mkdir "$w/package-root"
cp -p "$w/dist/program" "$w/package-root/program"
SOURCE_DATE_EPOCH=1700000000 sh "$here/scripts/build_component_pkg.sh" --root "$w/package-root" --identifier dev.mavergreen.fixture --version 1.0 --install-location /opt/fixture --out "$w/dist/fixture.pkg" > "$w/package.log" 2>&1
mkdir -p "$w/archive-root/widget-1.2-mavericks.1/bin"
cp -p "$w/dist/program" "$w/archive-root/widget-1.2-mavericks.1/bin/program"
(cd "$w/archive-root" && tar -czf "$w/dist/widget-1.2-mavericks.1-macos-x86_64.tar.gz" widget-1.2-mavericks.1) || exit 1
printf 'artifact\tfirst\tprogram\tprogram\tx86_64\nartifact\tpackage\tpackage\tfixture.pkg\tx86_64\nartifact\tstandalone\tstandalone\twidget-1.2-mavericks.1-macos-x86_64.tar.gz\tx86_64\nartifact\tmetadata\tdata\topaque\t-\n' > "$w/inventory"
cp "$w/original-facts" "$w/facts"
while read -r arch filetype min sdk;do
 printf 'macho fixture.pkg opt/fixture/program %s %s %s %s %s\n' "$arch" "$filetype" "$min" "$sdk" "$digest"
 printf 'macho widget-1.2-mavericks.1-macos-x86_64.tar.gz widget-1.2-mavericks.1/bin/program %s %s %s %s %s\n' "$arch" "$filetype" "$min" "$sdk" "$digest"
done < "$w/slices" >> "$w/facts"
run mixed-containers 0
awk -F '\t' '{n++;if($3=="package" && $7=="volume")volume++;if($3=="standalone" && $5=="bin/program" && $7=="tree")archive++} END{exit n!=3 || volume!=1 || archive!=1}' "$w/mixed-containers/programs.tsv" || { echo 'FAIL: mixed outer kinds lost native package/archive paths';exit 1; }
printf 'PASS: policy-compatibility-members\n'
