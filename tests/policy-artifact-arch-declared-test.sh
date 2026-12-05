#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/arch-declared.md -- bind a real shipped ARM slice to its installed path.
set -eu
unset GITHUB_REPOSITORY
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-arch.XXXXXX")
trap 'rm -rf "$w"' EXIT
version=1.0-mavericks.1
install_path=usr/local/mavergreen/fd/bin/fd
mkdir -p "$w/stage/usr/local/mavergreen/fd/bin" "$w/dist"
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
cl=$(sh "$scripts/fetch_clang22.sh" "$here/components/clang22")
sdk=$(sh "$scripts/fetch_sdk.sh" --arch arm64)
NM=$cl/bin/llvm-nm; LIPO=$cl/bin/llvm-lipo; OTOOL=$cl/bin/llvm-otool; STRINGS=$cl/bin/llvm-strings
export NM LIPO OTOOL STRINGS
printf 'int main(void){return 0;}\n' > "$w/main.c"
sdk_deviation=
if ! "$cl/bin/clang" --no-default-config -w -fuse-ld=lld --ld-path="$cl/bin/ld64.lld" -target arm64-apple-macos11 \
 -isysroot "$sdk" -Wl,-platform_version,macos,11.0,11.3 "$w/main.c" -o "$w/stage/$install_path" 2> "$w/clang.err";then
 # platform: native Mavericks clang22 has only the x86 backend; use a real ARM executable from the local Go compiler there.
 grep -q 'No available targets are compatible' "$w/clang.err" && command -v go >/dev/null 2>&1 ||
  { cat "$w/clang.err";exit 1; }
 printf 'package main\nfunc main() {}\n' > "$w/main.go"
 GOOS=darwin GOARCH=arm64 CGO_ENABLED=0 GOFLAGS= GOTOOLCHAIN=local GOPROXY=off GOWORK=off GOCACHE="$w/go-cache" \
  go build -trimpath -o "$w/stage/$install_path" "$w/main.go"
 sdk_deviation="- sdk-pin:$install_path: the fixture Go SDK stamp is independent of the architecture declaration."
fi
sh "$scripts/stage_product.sh" --stage "$w/stage" --product fd --name FD --version "$version" --scripts-out "$w/scripts"
sh "$scripts/build_component_pkg.sh" --root "$w/stage" --identifier dev.mavergreen.fd --version "$version" --install-location / \
 --scripts "$w/scripts" --out "$w/component.pkg" > "$w/build.log" 2>&1 || { cat "$w/build.log";exit 1; }
sh "$scripts/set_install_floor.sh" --identifier dev.mavergreen.fd --title FD --base-version 4.12.3 --component "$w/component.pkg" \
 --out "$w/dist/fd-$version.pkg" >> "$w/build.log" 2>&1 || { cat "$w/build.log";exit 1; }
for scenario in missing build-path installed-path;do
 printf '## Conformance deviations\n\n- no-standalone:fd: this fixture checks the packaged executable.\n' > "$w/INGREDIENTS.md"
 [ -z "$sdk_deviation" ] || printf '%s\n' "$sdk_deviation" >> "$w/INGREDIENTS.md"
 verdict=fail; expected=1
 case "$scenario" in
  build-path) printf '%s\n' '- arm64:build/build.sh: Apple Silicon developers test Mavericks artifacts.' >> "$w/INGREDIENTS.md" ;;
  installed-path)
   printf '%s\n' "- arm64:$install_path: Apple Silicon developers test Mavericks artifacts." >> "$w/INGREDIENTS.md"
   verdict=pass;expected=0 ;;
 esac
 sh "$scripts/artifact-facts.sh" "$w/dist" "$version" "$w" > "$w/$scenario.facts"
 grep -qF "macho fd-$version.pkg $install_path arm64 EXECUTE " "$w/$scenario.facts" ||
  { echo "FAIL: package does not contain the actual ARM slice";cat "$w/$scenario.facts";exit 1; }
 rc=0; sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$scenario.report" \
  < "$w/$scenario.facts" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" = "$expected" ] && awk -F '\t' -v verdict="$verdict" '
  $1=="result" && $2=="arch-declared" && $3==verdict {n++} END{exit n!=1}
 ' "$w/$scenario.report" || { cat "$w/out" "$w/err" "$w/$scenario.report";exit 1; }
done
printf 'PASS: policy-artifact-arch-declared\n'
