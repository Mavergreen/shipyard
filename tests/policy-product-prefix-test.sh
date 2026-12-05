#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/product-single-prefix.md -- apply real generated install scripts and package payloads to a disposable target, then uninstall via the packaged helper.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
scripts=$here/scripts
w=$(mktemp -d "${TMPDIR:-/tmp}/product-prefix.XXXXXX")
w=$(CDPATH='' cd "$w" && pwd -P)
trap 'rm -rf "$w"' EXIT
volume=$w/volume
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
STEVEDORE=$(sh "$scripts/fetch_stevedore.sh"); export STEVEDORE
MAVERGREEN_PLISTBUDDY=$w/no-plistbuddy; export MAVERGREEN_PLISTBUDDY
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
sh "$scripts/build-base-component.sh" --version 4.12.3 --out "$w/base.pkg" > "$w/base.log" 2>&1 ||
 fail "$(cat "$w/base.log")"
sh "$scripts/pkg_read.sh" expand "$w/base.pkg" "$w/base-expanded"
sh "$scripts/pkg_read.sh" volume "$w/base.pkg" "$volume"
sh "$w/base-expanded/Scripts/postinstall" "$w/base.pkg" "$volume/" "$volume/"
farm=$volume/usr/local/mavergreen
installed_product=$farm/fd
state=$farm/var/fd
install_fixture() {
  version=$1; shift
  scratch=$w/build-$version
  product=$scratch/stage/usr/local/mavergreen/fd
  mkdir -p "$product/bin" "$product/share/man/man1"
  printf 'tool from %s\n' "$version" > "$product/bin/fd"
  printf 'manpage from %s\n' "$version" > "$product/share/man/man1/fd.1"
  for retired in "$@";do
    printf 'retired command\n' > "$product/bin/$retired"
  done
  sh "$scripts/policy/rules/stage-product.sh" --stage "$scratch/stage" --product fd --name FD --version "$version" \
   --scripts-out "$scratch/scripts"
  sh "$scripts/build_component_pkg.sh" --root "$scratch/stage" --identifier dev.mavergreen.fd --version "$version" \
   --install-location / --scripts "$scratch/scripts" --out "$scratch/fd-component.pkg" > "$scratch/build.log" 2>&1 ||
   fail "$(cat "$scratch/build.log")"
  pkg=$scratch/fd-$version.pkg
  sh "$scripts/set_install_floor.sh" --identifier dev.mavergreen.fd --title FD --base-version 4.12.3 \
   --component "$scratch/fd-component.pkg" --out "$pkg" >> "$scratch/build.log" 2>&1 ||
   fail "$(cat "$scratch/build.log")"
  sh "$scripts/pkg_read.sh" expand "$pkg" "$scratch/expanded"
  sh "$scripts/pkg_read.sh" volume "$pkg" "$scratch/payload"
  [ -f "$scratch/payload/usr/local/mavergreen/fd/mavergreen.plist" ]
  [ "$(find "$scratch/payload/usr/local/mavergreen" -mindepth 1 -maxdepth 1 ! -name .base -print)" = \
    "$scratch/payload/usr/local/mavergreen/fd" ] || fail "the product package owns exactly one tree"
  sh "$scratch/expanded/fd-component.pkg/Scripts/preinstall" "$pkg" "$volume/" "$volume/"
  [ ! -e "$installed_product" ] || fail "preinstall did not clear the entire old prefix"
  cp -R "$scratch/payload/usr/local/mavergreen/fd" "$farm/"
  sh "$scratch/expanded/fd-component.pkg/Scripts/postinstall" "$pkg" "$volume/" "$volume/"
  installed_id=$("$STEVEDORE" plist get "$installed_product/mavergreen.plist" product)
  [ "$installed_id" = fd ] && [ "$(cat "$farm/bin/fd")" = "tool from $version" ] &&
   [ "$(cat "$farm/share/man/man1/fd.1")" = "manpage from $version" ] ||
   fail "the packaged commands and manpages do not resolve through their product prefix"
}
install_fixture 1.0-mavericks.1 older-command
[ -L "$farm/bin/older-command" ]
mkdir -p "$state" "$farm/other-product"
printf 'keep on upgrade\n' > "$state/preferences"
printf 'independent product\n' > "$farm/other-product/data"
install_fixture 1.0-mavericks.2
[ ! -e "$installed_product/bin/older-command" ] && [ ! -L "$farm/bin/older-command" ]
[ "$(cat "$state/preferences")" = 'keep on upgrade' ]
mkdir "$w/receipt-tools"
FIXTURE_VOLUME=$volume;export FIXTURE_VOLUME
cat > "$w/receipt-tools/pkgutil" <<'RECEIPTS'
#!/bin/sh
# platform: host-agnostic
[ "$#" -ge 3 ] && [ "$1" = --volume ] && [ "$2" = "$FIXTURE_VOLUME" ]
RECEIPTS
chmod 755 "$w/receipt-tools/pkgutil"
PATH="$w/receipt-tools:$PATH" sh "$scripts/policy/rules/installed-helper.sh" mavergreen-uninstall --root "$volume" fd
[ ! -e "$installed_product" ] && [ ! -e "$state" ] && [ ! -L "$farm/bin/fd" ] &&
 [ ! -L "$farm/share/man/man1/fd.1" ] && [ "$(cat "$farm/other-product/data")" = 'independent product' ]
printf 'PASS: policy-product-prefix\n'
