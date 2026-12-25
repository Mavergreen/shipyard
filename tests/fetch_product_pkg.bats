#!/usr/bin/env bats
# platform: host-agnostic -- stevedore builds the fixtures and fetch_product_pkg.sh reads them

mkcomp() {  # mkcomp IDENTIFIER ROOT OUT
  sh "$BATS_TEST_DIRNAME/../scripts/build_component_pkg.sh" --root "$2" --identifier "$1" --version 1.0 \
    --install-location / --out "$3" > /dev/null 2>&1
}

setup() {
  HELPER="$BATS_TEST_DIRNAME/../scripts/fetch_product_pkg.sh"
  WORK="$(cd -P "$(mktemp -d "${TMPDIR:-/tmp}/fetch_product_pkg_test.XXXXXX")" && pwd)"
  printf 'widget dev.mavergreen.widget widget-repo\n' > "$WORK/product-names"
  export SOURCE_DATE_EPOCH=1700000000
  if [ -z "${STEVEDORE:-}" ]; then
    STEVEDORE="$(sh "$BATS_TEST_DIRNAME/../scripts/fetch_stevedore.sh")" || { echo "fetch_stevedore.sh failed" >&2; return 1; }
  fi
  export STEVEDORE
  export MAVERGREEN_PRODUCT_NAMES="$WORK/product-names"
  export MAVERGREEN_RELEASES="file://$WORK/rel" MAVERGREEN_PKG_CACHE="$WORK/cache"
  REL="$WORK/rel/Mavergreen/widget-repo/releases/download/1.0"
  mkdir -p "$REL" "$WORK/base/usr/local/mavergreen/.base" "$WORK/prod/usr/local/mavergreen/widget/lib" \
    "$WORK/prod/usr/local/mavergreen/widget/include/widget"
  echo x > "$WORK/base/usr/local/mavergreen/.base/x"
  printf W > "$WORK/prod/usr/local/mavergreen/widget/lib/libwidget.a"
  : > "$WORK/prod/usr/local/mavergreen/widget/include/widget/w.h"
  DEST="$WORK/out/widget"
}
teardown() { rm -rf "$WORK"; }

serve() {  # serve ASSET [PRODUCT_IDENTIFIER]: build the archive (base first) and list it in SHA256SUMS
  mkcomp dev.mavergreen.base "$WORK/base" "$WORK/base.pkg"
  mkcomp "${2:-dev.mavergreen.widget}" "$WORK/prod" "$WORK/prod.pkg"
  cat > "$WORK/dist.xml" <<DIST
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <pkg-ref id="dev.mavergreen.base" version="1.0">base.pkg</pkg-ref>
  <pkg-ref id="${2:-dev.mavergreen.widget}" version="1.0">prod.pkg</pkg-ref>
  <choices-outline><line choice="dev.mavergreen.base"/><line choice="${2:-dev.mavergreen.widget}"/></choices-outline>
  <choice id="dev.mavergreen.base"><pkg-ref id="dev.mavergreen.base"/></choice>
  <choice id="${2:-dev.mavergreen.widget}"><pkg-ref id="${2:-dev.mavergreen.widget}"/></choice>
</installer-gui-script>
DIST
  "$STEVEDORE" product --distribution "$WORK/dist.xml" --package "$WORK/base.pkg" --package "$WORK/prod.pkg" \
    --mtime 1700000000 --out "$REL/$1" > /dev/null
  ( cd "$REL" && shasum -a 256 "$1" > SHA256SUMS )
}

@test "extracts the named component's tree; stdout is DEST only" {
  serve widget-1.0.pkg
  out="$(sh "$HELPER" widget 1.0 "$DEST" 2>/dev/null)"
  [ "$out" = "$DEST" ]
  [ "$(cat "$DEST/lib/libwidget.a")" = W ]
  [ -f "$DEST/include/widget/w.h" ]
  [ ! -e "$DEST/.base" ]
}

@test "the base component first does not confuse the pick" {
  mkdir -p "$WORK/base/usr/local/mavergreen/widget/lib"
  printf BASE > "$WORK/base/usr/local/mavergreen/widget/lib/libwidget.a"
  serve widget-1.0.pkg
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$DEST/lib/libwidget.a")" = W ]
}

@test "a second call for the same pkg keeps DEST in place, so a build using it is not pulled from under" {
  serve widget-1.0.pkg
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ]
  echo kept > "$DEST/marker"
  rm "$REL/widget-1.0.pkg"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$DEST/marker")" = kept ]
}

@test "a tree with no record of its pkg, or another release's, is replaced afresh" {
  serve widget-1.0.pkg
  mkdir -p "$DEST"; echo stray > "$DEST/stray"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 0 ]
  [ ! -e "$DEST/stray" ]
  [ "$(cat "$DEST/lib/libwidget.a")" = W ]
  echo stray > "$DEST/stray"
  printf 'X' >> "$WORK/prod/usr/local/mavergreen/widget/lib/libwidget.a"
  REL="$WORK/rel/Mavergreen/widget-repo/releases/download/2.0"; mkdir -p "$REL"
  serve widget-2.0.pkg
  run sh "$HELPER" widget 2.0 "$DEST"
  [ "$status" -eq 0 ]
  [ ! -e "$DEST/stray" ]
  [ "$(cat "$DEST/lib/libwidget.a")" = WX ]
}

@test "concurrent calls for the same pkg and DEST all succeed, with one whole tree" {
  serve widget-1.0.pkg
  for i in 1 2 3 4; do ( sh "$HELPER" widget 1.0 "$DEST" > "$WORK/out$i" 2> "$WORK/err$i"; echo $? > "$WORK/rc$i" ) & done
  wait
  for i in 1 2 3 4; do
    [ "$(cat "$WORK/rc$i")" = 0 ] || { cat "$WORK/err$i"; false; }
    [ "$(cat "$WORK/out$i")" = "$DEST" ]
  done
  [ "$(cat "$DEST/lib/libwidget.a")" = W ]
  [ -z "$(ls -d "$DEST".tmp.* "$DEST".old.* "$DEST".lock 2>/dev/null)" ]
}

@test "a lock nobody releases fails after SHIPYARD_LOCK_WAIT seconds, naming it" {
  serve widget-1.0.pkg
  mkdir -p "$(dirname "$DEST")"
  : > "$DEST.lock"
  SHIPYARD_LOCK_WAIT=1 run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"$DEST.lock"* ]] || false
}

@test "a host without cpio or gzip exits 2 before fetching, naming the tool and its package" {
  for missing in cpio gzip; do
    rm -rf "$WORK/bin"; mkdir -p "$WORK/bin"
    for t in dirname cpio gzip; do
      [ "$t" = "$missing" ] || ln -s "$(command -v "$t")" "$WORK/bin/$t"
    done
    PATH="$WORK/bin" run /bin/sh "$HELPER" widget 1.0 "$DEST"
    [ "$status" -eq 2 ]
    [[ "$output" == *"needs $missing"* ]] || false
    [[ "$output" == *"install the $missing package"* ]] || false
    [ ! -e "$WORK/cache" ]
  done
}

@test "a pkg whose SHA-256 does not match fails 1 and leaves no cached pkg" {
  serve widget-1.0.pkg
  printf '%064d  widget-1.0.pkg\n' 0 > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  [ ! -e "$DEST" ]
  [ -z "$(find "$WORK/cache" -name '*.pkg*' 2>/dev/null)" ]
}

@test "an asset SHA256SUMS does not list fails 1, naming the asset" {
  serve widget-1.0.pkg
  printf '%064d  other.pkg\n' 0 > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  case "$output" in *"widget-1.0.pkg is not listed"*) : ;; *) false ;; esac
}

@test "a pkg without the registry's identifier fails 1, naming the identifier" {
  serve widget-1.0.pkg dev.mavergreen.gadget
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  case "$output" in *dev.mavergreen.widget*) : ;; *) false ;; esac
  [ ! -e "$DEST" ]
}

@test "an unregistered short name fails, naming it" {
  serve widget-1.0.pkg
  run sh "$HELPER" gizmo 1.0 "$DEST"
  [ "$status" -ne 0 ]
  case "$output" in *gizmo*) : ;; *) false ;; esac
}

@test "--asset overrides the default filename" {
  serve mavericks-widget-x-1.0.pkg
  run sh "$HELPER" --asset mavericks-widget-x-1.0.pkg widget 1.0 "$DEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$DEST/lib/libwidget.a")" = W ]
}

@test "wrong argument count exits 2" {
  run sh "$HELPER" widget 1.0; [ "$status" -eq 2 ]
  run sh "$HELPER" --asset; [ "$status" -eq 2 ]
  run sh "$HELPER" widget 1.0 "$DEST" extra; [ "$status" -eq 2 ]
}

@test "a relative DEST is extracted and printed as an absolute path" {
  serve widget-1.0.pkg
  cd "$WORK"
  run sh "$HELPER" widget 1.0 out/rel
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = "$WORK/out/rel" ]
  [ "$(cat "$WORK/out/rel/lib/libwidget.a")" = W ]
}

@test "a pkg whose payload holds an AppleDouble member fails 1, naming the first, and extracts nothing" {
  mkcomp dev.mavergreen.base "$WORK/base" "$WORK/base.pkg"
  mkcomp dev.mavergreen.widget "$WORK/prod" "$WORK/clean.pkg"
  "$STEVEDORE" expand "$WORK/clean.pkg" "$WORK/x"
  printf 'junk' > "$WORK/prod/usr/local/mavergreen/widget/lib/._libwidget.a"
  printf 'junk' > "$WORK/prod/usr/local/mavergreen/widget/include/._widget"
  ( cd "$WORK/prod" && find . | LC_ALL=C sort | cpio -o -H odc 2>/dev/null | gzip -n ) > "$WORK/x/Payload" || return 1
  "$STEVEDORE" xar --mtime 1700000000 --out "$WORK/prod.pkg" none Bom "$WORK/x/Bom" none Payload "$WORK/x/Payload" none PackageInfo "$WORK/x/PackageInfo"
  cat > "$WORK/dist.xml" <<DIST
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <pkg-ref id="dev.mavergreen.base" version="1.0">base.pkg</pkg-ref>
  <pkg-ref id="dev.mavergreen.widget" version="1.0">prod.pkg</pkg-ref>
  <choices-outline><line choice="dev.mavergreen.base"/><line choice="dev.mavergreen.widget"/></choices-outline>
  <choice id="dev.mavergreen.base"><pkg-ref id="dev.mavergreen.base"/></choice>
  <choice id="dev.mavergreen.widget"><pkg-ref id="dev.mavergreen.widget"/></choice>
</installer-gui-script>
DIST
  "$STEVEDORE" product --distribution "$WORK/dist.xml" --package "$WORK/base.pkg" --package "$WORK/prod.pkg" \
    --mtime 1700000000 --out "$REL/widget-1.0.pkg" > /dev/null
  ( cd "$REL" && shasum -a 256 widget-1.0.pkg > SHA256SUMS ) || return 1
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"AppleDouble"*"usr/local/mavergreen/widget/include/._widget"* ]] || false
  [[ "$output" != *"lib/._libwidget.a"* ]] || false
  [ ! -e "$DEST" ]
}

@test "a fetch stamps its version in the pkg cache and evicts the repo's versions unused for 3 days, keeping the newest 2" {
  serve widget-1.0.pkg
  C="$MAVERGREEN_PKG_CACHE/widget-repo"
  for v in 0.9:10 0.8:100 0.7:200; do
    mkdir -p "$C/${v%%:*}"; : > "$C/${v%%:*}/.last-used"
    python3 -c 'import os,sys,time; t=time.time()-float(sys.argv[2])*3600; os.utime(sys.argv[1],(t,t))' "$C/${v%%:*}/.last-used" "${v##*:}"
  done
  sh "$HELPER" widget 1.0 "$DEST" 2>"$WORK/err" >/dev/null
  [ -f "$C/1.0/.last-used" ] && [ ! -e "$C/1.0.lock" ]
  [ -d "$C/0.9" ]
  [ ! -e "$C/0.8" ] && [ ! -e "$C/0.7" ] || { ls "$C"; return 1; }
  grep -qF "cache: removing 0.8, unused for 3 days or more" "$WORK/err"
}

# product SHORT TAG [REQUIRE...]: a released product whose tree links deps/NAME for each LINKS name, as a
# pkg derived from an archive does
product() {
  _s=$1; _t=$2; shift 2
  _st="$WORK/stage/$_s-$_t"; _rel="$WORK/rel/Mavergreen/$_s-repo/releases/download/$_t"
  mkdir -p "$_st/usr/local/mavergreen/$_s/lib" "$_rel"
  printf '%s' "$_s $_t" > "$_st/usr/local/mavergreen/$_s/lib/id"
  for _l in ${LINKS:-}; do
    mkdir -p "$_st/usr/local/mavergreen/$_s/deps"; ln -s "../../$_l" "$_st/usr/local/mavergreen/$_s/deps/$_l"
  done
  _k=$#; while [ "$_k" -gt 0 ]; do set -- "$@" --requires "$1"; shift; _k=$((_k - 1)); done
  sh "$BATS_TEST_DIRNAME/../scripts/render-manifest.sh" --stage "$_st" --product "$_s" --name "$_s" --version "$_t" "$@"
  mkcomp "dev.mavergreen.$_s" "$_st" "$WORK/$_s.comp.pkg"
  cat > "$WORK/dist.xml" <<DIST
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="1">
  <pkg-ref id="dev.mavergreen.$_s" version="1.0">$_s.comp.pkg</pkg-ref>
  <choices-outline><line choice="dev.mavergreen.$_s"/></choices-outline>
  <choice id="dev.mavergreen.$_s"><pkg-ref id="dev.mavergreen.$_s"/></choice>
</installer-gui-script>
DIST
  "$STEVEDORE" product --distribution "$WORK/dist.xml" --package "$WORK/$_s.comp.pkg" --mtime 1700000000 \
    --out "$_rel/$_s-$_t.pkg" > /dev/null
  ( cd "$_rel" && shasum -a 256 "$_s-$_t.pkg" > SHA256SUMS ) || false
  echo "$_t" > "$WORK/rel/Mavergreen/$_s-repo/releases/latest"
}
deps_registry() {
  printf '%s\n' 'tool dev.mavergreen.tool tool-repo' 'tls dev.mavergreen.tls tls-repo' 'certs dev.mavergreen.certs certs-repo' \
    'huge dev.mavergreen.huge huge-repo' > "$WORK/product-names"
  export SHIPYARD_FETCH_TRIES=1 SHIPYARD_FETCH_BACKOFF=0
  DEST="$WORK/out/mac"
}

@test "deps: without --with-deps a link to another product dangles, and nothing is put beside DEST" {
  deps_registry; product tls 2; LINKS=tls product tool 1 tls
  run sh "$HELPER" tool 1 "$DEST"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ -L "$DEST/deps/tls" ] && [ ! -e "$DEST/deps/tls" ] && [ ! -e "$WORK/out/tls" ]
}

@test "deps: --with-deps puts each linked require beside DEST, and its links' too; stdout is DEST only" {
  deps_registry; product certs 5; LINKS=certs product tls 2 certs; LINKS=tls product tool 1 'tls>=2'
  out="$(sh "$HELPER" --with-deps tool 1 "$DEST" 2> "$WORK/err")" || { cat "$WORK/err"; false; }
  [ "$out" = "$DEST" ]
  [ "$(cat "$DEST/deps/tls/lib/id")" = "tls 2" ]
  [ "$(cat "$DEST/deps/tls/deps/certs/lib/id")" = "certs 5" ]
}

@test "deps: a require nothing links to is neither resolved nor fetched" {
  deps_registry; product tls 2; LINKS=tls product tool 1 huge tls
  run sh "$HELPER" --with-deps tool 1 "$DEST"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ ! -e "$WORK/out/huge" ] && [ "$(cat "$DEST/deps/tls/lib/id")" = "tls 2" ]
}

@test "deps: a linked product that meets the floor is kept when a newer one is released" {
  deps_registry; product tls 2; LINKS=tls product tool 1 'tls>=2'
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  product tls 3
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$DEST/deps/tls/lib/id")" = "tls 2" ]
}

@test "deps: one this script extracted below the floor is replaced; one it did not is refused, untouched" {
  deps_registry; product tls 2; LINKS=tls product tool 1 tls
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  product tls 3; LINKS=tls product tool 2 'tls>=3'
  run sh "$HELPER" --with-deps tool 2 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$DEST/deps/tls/lib/id")" = "tls 3" ]
  rm -rf "$WORK/out/tls" "$WORK/out/tls.stamp"; mkdir "$WORK/out/tls"; echo mine > "$WORK/out/tls/file"
  run sh "$HELPER" --with-deps tool 2 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"did not put there"* ]] || { echo "$output"; false; }
  [ "$(cat "$WORK/out/tls/file")" = mine ]
}

@test "deps: a call without the flag, then one with it, still puts the links in place" {
  deps_registry; product tls 2; LINKS=tls product tool 1 tls
  run sh "$HELPER" tool 1 "$DEST"; [ "$status" -eq 0 ]
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$DEST/deps/tls/lib/id")" = "tls 2" ]
}

@test "deps: a floor no release meets, or a link the manifest does not require, fails naming it" {
  deps_registry; product tls 2; LINKS=tls product tool 1 'tls>=9'
  run sh "$HELPER" --with-deps tool 1 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"tls>=9 cannot be met"* ]] || { echo "$output"; false; }
  LINKS=tls product tool 2
  run sh "$HELPER" --with-deps tool 2 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"deps/tls links to tls, which its mavergreen.plist does not require"* ]] || { echo "$output"; false; }
}

@test "deps: a call that failed at a nested link is finished by the next one" {
  deps_registry; product certs 5; LINKS=certs product tls 2 certs; LINKS=tls product tool 1 'tls>=2'
  mkdir -p "$WORK/out/certs"; echo mine > "$WORK/out/certs/file"
  run sh "$HELPER" --with-deps tool 1 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"did not put there"* ]] || { echo "$output"; false; }
  [ "$(cat "$WORK/out/certs/file")" = mine ]
  rm -r "$WORK/out/certs"; echo kept > "$WORK/out/tls/marker"
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$DEST/deps/tls/deps/certs/lib/id")" = "certs 5" ]
  [ "$(cat "$WORK/out/tls/marker")" = kept ]
}

@test "deps: a kept product extracted without the flag gets its own links followed" {
  deps_registry; product certs 5; LINKS=certs product tls 2 certs; LINKS=tls product tool 1 'tls>=2'
  run sh "$HELPER" tls 2 "$WORK/out/tls"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ ! -e "$WORK/out/certs" ]; echo kept > "$WORK/out/tls/marker"
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$DEST/deps/tls/deps/certs/lib/id")" = "certs 5" ]
  [ "$(cat "$WORK/out/tls/marker")" = kept ]
}

@test "deps: two products that link each other terminate, whether DEST is one of them or not" {
  deps_registry; export SHIPYARD_LOCK_WAIT=5
  LINKS=certs product tls 2; LINKS=tls product certs 5
  # the resolver refuses a cycle of requires, so both trees are already there to be kept
  for p in tls:2:certs certs:5:tls; do
    s=${p%%:*}; r=${p##*:}; v=${p#*:}; v=${v%:*}
    run sh "$HELPER" "$s" "$v" "$WORK/out/$s"; [ "$status" -eq 0 ] || { echo "$output"; false; }
    printf '<plist version="1.0"><dict><key>version</key><string>%s</string><key>requires</key><array><string>%s</string></array></dict></plist>\n' \
      "$v" "$r" > "$WORK/out/$s/mavergreen.plist"
  done
  run sh "$HELPER" --with-deps tls 2 "$WORK/out/tls"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  LINKS=tls product tool 1 tls
  run sh "$HELPER" --with-deps tool 1 "$DEST"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ "$(cat "$DEST/deps/tls/deps/certs/deps/tls/lib/id")" = "tls 2" ]
}

@test "deps: DEST itself is never replaced to meet a floor another product sets on it" {
  deps_registry; product tls 2; LINKS=tls product certs 5 'tls>=3'
  run sh "$HELPER" certs 5 "$WORK/out/certs"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  run sh "$HELPER" tls 2 "$WORK/out/tls"; [ "$status" -eq 0 ] || { echo "$output"; false; }
  mkdir "$WORK/out/tls/deps"; ln -s ../../certs "$WORK/out/tls/deps/certs"
  printf '<plist version="1.0"><dict><key>version</key><string>2</string><key>requires</key><array><string>certs</string></array></dict></plist>\n' > "$WORK/out/tls/mavergreen.plist"
  product tls 3
  run sh "$HELPER" --with-deps tls 2 "$WORK/out/tls"
  [ "$status" -eq 1 ]
  [[ "$output" == *"needs tls>=3, and"* ]] || { echo "$output"; false; }
  [ "$(cat "$WORK/out/tls/lib/id")" = "tls 2" ]
}
