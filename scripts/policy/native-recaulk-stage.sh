#!/bin/sh
# platform: host-agnostic
#   usage: native-recaulk-stage.sh record EVIDENCE_DIR NEW_RECEIPT
#          native-recaulk-stage.sh verify EVIDENCE_DIR RECEIPT
#          Reads the authorized Recaulk 20261201.1 stage retained on native Mavericks.
#          The check validates the pinned inputs, completed capture and staged outputs.
# spec: tests/policy-native-recaulk-stage-test.sh -- independently recompute the retained evidence and bind its exact bytes without executing it.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
. "$SELF/../sdk-pins.sh"
blocked() { printf 'native-recaulk-stage: %s\n' "$1" >&2;exit 2; }
failed() { printf 'native-recaulk-stage: %s\n' "$1" >&2;exit 1; }
[ "$#" = 3 ] || blocked 'use record EVIDENCE_DIR NEW_RECEIPT or verify EVIDENCE_DIR RECEIPT'
case "$1" in record|verify) mode=$1;; *) blocked 'unknown operation';; esac
[ -d "$2" ] && [ ! -L "$2" ] || blocked 'select a physical evidence directory'
root=$(CDPATH='' cd "$2" && pwd -P) || exit 2
parent=$(CDPATH='' cd "$(dirname "$3")" && pwd -P) || exit 2
out=$parent/$(basename "$3")
case "$out/" in "$root/"*) blocked 'keep the receipt outside the measured evidence directory';; esac
if [ "$mode" = record ];then
 [ ! -e "$out" ] && [ ! -L "$out" ] || blocked 'select a new receipt path'
else
 [ -f "$out" ] && [ ! -L "$out" ] || blocked 'select a regular receipt'
fi
w=$(mktemp -d "${TMPDIR:-/tmp}/native-recaulk-stage.XXXXXX")
pending=
trap 'rm -rf "$w";[ -z "$pending" ] || rm -f "$pending"' EXIT
revision=1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb
source_dir=recaulk-$revision
evidence_path() {
 name=$1
 while :;do
  [ ! -L "$root/$name" ] || blocked "$1 contains a link"
  case "$name" in */*) name=${name%/*};;*)break;;esac
 done
}
digest_file() {
 evidence_path "$1"
 [ -s "$root/$1" ] && [ -f "$root/$1" ] || blocked "$1 is not a readable regular evidence file"
 hash=$(shasum -a 256 < "$root/$1") || blocked "cannot read $1"
 printf '%s\n' "${hash%% *}"
}
identity() { printf 'identity\t%s\t%s\n' "$@" >> "$w/report"; }
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
identity scope retained-recaulk-native-stage
identity execution-authority none
identity source-commit "$revision"
evidence_path source.tar.gz
[ -f "$root/source.tar.gz" ] && cp "$root/source.tar.gz" "$w/source.tar.gz" || blocked 'cannot copy the retained source archive'
for file in source.tar.gz clang35 receipt-libclang37 drydock-objc gnu-make; do
 expected=$(awk -F '\t' -v asset="$file" '$1==asset && NF==2 && length($2)==64 && $2!~/[^a-f0-9]/ {n++; print $2} END{exit n!=1}' \
  "$SELF/native-recaulk-stage.pins") || blocked "no exact tracked pin for $file"
 actual=$(digest_file "$file") || exit 2
 [ "$actual" = "$expected" ] || blocked "$file does not match the reviewed input"
 if [ "$file" = source.tar.gz ];then
  copied=$(shasum -a 256 < "$w/source.tar.gz") || exit 2
  [ "${copied%% *}" = "$actual" ] || blocked 'source archive changed while being read'
 fi
 identity "$file-sha256" "$actual"
done
pin=$(shipyard_sdk_pin x86_64) || blocked 'cannot select the pinned SDK'
pin=${pin#* };sdk_expected=${pin%% *}
sdk_actual=$(digest_file sdk.tar.xz) || exit 2
[ "$sdk_actual" = "$sdk_expected" ] || blocked 'sdk.tar.xz does not match the 10.9 SDK pin'
identity sdk-archive-sha256 "$sdk_actual"
# spec: tests/policy-native-recaulk-stage-test.sh -- pin the archive before interpreting it and compare the whole retained source tree.
mkdir "$w/archive"
tar -xzf "$w/source.tar.gz" -C "$w/archive" || blocked 'cannot materialize the exact source archive'
evidence_path source
for tree in "$w/archive/$source_dir" "$root/source"; do
 [ -d "$tree" ] || blocked 'cannot locate complete source trees'
done
sh "$SELF/snapshot.sh" --tree --root "$w/archive/$source_dir" --out "$w/source-archive" &&
 sh "$SELF/snapshot.sh" --tree --root "$root/source" --out "$w/source-tree" || blocked 'cannot measure complete source trees'
awk -F '\t' '$1=="subject"' "$w/source-archive" > "$w/source-expected"
awk -F '\t' '$1=="subject"' "$w/source-tree" > "$w/source-actual"
cmp -s "$w/source-expected" "$w/source-actual" || blocked 'retained source tree differs from the pinned archive'
source_hash=$(shasum -a 256 < "$w/source-actual") || blocked 'cannot digest the measured source tree'
identity source-tree-sha256 "${source_hash%% *}"
for file in invocation.tsv host.tsv process-status build.log;do
 sum=$(digest_file "$file") || exit 2
 identity "$file-sha256" "$sum"
done
shipyard_revision=$(awk -F '\t' '
 NR==1 {if($1!="schema" || $2!="shipyard-native-recaulk-invocation/v1" || NF!=2)bad=1}
 NR==2 {if($1!="entrypoint" || $2!="build/build-lib.sh" || NF!=2)bad=1}
 NR==3 {if($1!="shipyard-commit" || length($2)!=40 || $2~/[^a-f0-9]/ || NF!=2)bad=1; print $2}
 END{exit bad || NR!=3}
' "$root/invocation.tsv") || blocked 'invalid retained build invocation'
identity build-entrypoint build/build-lib.sh
identity shipyard-commit "$shipyard_revision"
awk -F '\t' 'NR==1 && NF==6 && $6~/^Mac[A-Za-z0-9]+,[0-9]+$/ {ok=1} END{exit NR!=1 || !ok}' "$root/host.tsv" ||
 blocked 'invalid native host capture'
tab=$(printf '\t')
IFS="$tab" read -r host kernel process hardware version model < "$root/host.tsv" || exit 2
sh "$SELF/mavericks-runtime-host.sh" "$host" "$version" "$kernel" "$process" "$hardware" || blocked 'capture does not name a native Mavericks host'
identity runtime-os-version "$version"
identity runtime-kernel "$kernel"
identity runtime-hardware-arch "$hardware"
identity runtime-model "$model"
awk 'NR==1 && /^[0-9]+$/ {valid=1} END{exit NR!=1 || !valid}' "$root/process-status" || blocked 'invalid captured process status'
[ "$(cat "$root/process-status")" = 0 ] || failed 'retained stage process did not exit successfully'
# spec: tests/policy-native-recaulk-stage-test.sh -- verify the three completion records in the native build order.
awk '
 /22[.]1[.]8-mavericks[.]35\/clang22\/bin\/clang/ && /--target=x86_64-apple-macos10[.]9/ && /-isysroot .*MacOSX10[.]9[.]sdk/ { compile=1 }
 {
  receipt=stage;stage=build;build=$0
 }
 END {
 exit !(compile && NR>=4 && build~/^\/[^\t]+\/build$/ &&
   stage==build "/stage/usr/local/mavergreen/recaulk" &&
   receipt=="objc-source-inventory: 28 inputs, 20 units, receipt " build "/work/x86_64/objc-companion/objc-source.receipt")
}
' "$root/build.log" || blocked 'incomplete staged build transcript or Objective-C receipt'
for file in lib/libRecaulkSystem.dylib lib/librecaulk.a lib/librecaulk-cxxabi-exports.a lib/librecaulk-objc.a \
 lib/stand-in/libRecaulkAppKit.dylib share/recaulk/objc-source.receipt share/sdk-metadata/recipes.json bin/recaulk-config; do
 sum=$(digest_file "stage/$file") || exit 2
 identity "stage-$file-sha256" "$sum"
done
awk -F '\t' '
 NR==1 && $0=="# objc-source-receipt 1" {header=1}
 $1=="profile" && $2=="recaulk-objc-x86_64-10.9" {profile++}
 $1=="input" && !inputs[$2]++ {input_count++}
 $1=="unit" && !units[$2]++ {unit_count++}
 END{exit !(header && profile==1 && input_count==28 && unit_count==20)}
' "$root/stage/share/recaulk/objc-source.receipt" || blocked 'staged Objective-C receipt has incomplete input or unit records'
printf 'result\tnative-build\tpass\trecaulk\tretained native stage completed and named outputs remeasured\t-\n' >> "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ "$mode" = verify ];then
 cmp -s "$out" "$w/report" || failed 'receipt does not match the retained native stage'
else
 pending=$(mktemp "$out.pending.XXXXXX")
 cp "$w/report" "$pending" && ln "$pending" "$out" || blocked 'cannot write the new receipt'
fi
