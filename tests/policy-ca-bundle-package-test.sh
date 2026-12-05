#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/ca-bundle-package.sh -- read the fixed CA bundle path and ownership from a genuine package.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-ca-bundle-package.XXXXXX");trap 'rm -rf "$w"' EXIT
prefix=/usr/local/mavergreen/ca-certs
leaf=etc/openssl/certs/ca-certificates.crt
mkdir -p "$w/stage/etc/openssl/certs"
printf 'fixture certificate bundle\n' > "$w/stage/$leaf"
SOURCE_DATE_EPOCH=1700000000;export SOURCE_DATE_EPOCH
STEVEDORE=$(sh "$here/scripts/fetch_stevedore.sh");export STEVEDORE
producer=$here/scripts/build_component_pkg.sh
checker=$here/scripts/policy/ca-bundle-package.sh
build() {
 sh "$producer" --root "$w/stage" --identifier "$1" --version 1.0.0 --install-location "$2" --out "$w/$3.pkg" > "$w/built"
}
run() {
 package=$1;want=$2
 rc=0;sh "$checker" "$w/$package.pkg" > "$w/out" 2> "$w/err" || rc=$?
 [ "$rc" -eq "$want" ] || { cat "$w/err" "$w/out";echo "FAIL: $package returned $rc, want $want";exit 1; }
 if [ "$want" != 0 ];then [ ! -s "$w/out" ];fi
}
build dev.mavergreen.ca-certs "$prefix" good
run good 0
sh "$here/scripts/policy/format.sh" validate "$w/out"
awk -F '\t' -v path="$prefix/$leaf" '
 $1=="result" && $2=="ca-bundle-package" && $3=="pass" && $4==path {matched++}
 END {exit matched!=1}
' "$w/out"
build dev.mavergreen.ca-certs /usr/local/mavergreen/another-directory moved
run moved 1
grep -qF 'fixed CA bundle path' "$w/err"
build dev.mavergreen.other "$prefix" different-id
run different-id 1
grep -qF 'registered CA component' "$w/err"
chmod 664 "$w/stage/$leaf"
"$STEVEDORE" component --root "$w/stage" --identifier dev.mavergreen.ca-certs --version 1.0.0 \
 --install-location "$prefix" --mtime "$SOURCE_DATE_EPOCH" --out "$w/group-write.pkg"
run group-write 1
grep -qF 'write-protected' "$w/err"
chmod 644 "$w/stage/$leaf"
mv "$w/stage/$leaf" "$w/stage/etc/openssl/certs/other.crt"
ln -s other.crt "$w/stage/$leaf"
build dev.mavergreen.ca-certs "$prefix" linked
run linked 1
grep -qF 'regular file at the fixed CA bundle path' "$w/err"
run missing 2
printf 'PASS: policy-ca-bundle-package\n'
