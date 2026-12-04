#!/usr/bin/env bats
# platform: host-agnostic
# Tests for scripts/build_component_pkg.sh and scripts/assert_pkg_installs_in_place.sh. A tiny real
# .app bundle stands in for a product payload. The packager is the pinned stevedore, fetched once.

setup() {
  BUILD="$BATS_TEST_DIRNAME/../scripts/build_component_pkg.sh"
  GATE="$BATS_TEST_DIRNAME/../scripts/assert_pkg_installs_in_place.sh"
  STEVEDORE="${STEVEDORE:-}"
  [ -n "$STEVEDORE" ] || STEVEDORE="$(sh "$BATS_TEST_DIRNAME/../scripts/fetch_stevedore.sh")" || { echo "fetch_stevedore.sh failed" >&2; return 1; }
  export STEVEDORE
  export SOURCE_DATE_EPOCH=1700000000
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/build_component_pkg_test.XXXXXX")"
  APP="$WORK/root/Applications/Fake.app"
  mkdir -p "$APP/Contents/MacOS"
  cat > "$APP/Contents/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>dev.mavergreen.fake</string>
<key>CFBundleName</key><string>Fake</string>
<key>CFBundleExecutable</key><string>Fake</string>
<key>CFBundleVersion</key><string>1.2.3</string>
<key>CFBundleShortVersionString</key><string>1.2.3</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PL
  printf '#!/bin/sh\ntrue\n' > "$APP/Contents/MacOS/Fake"; chmod +x "$APP/Contents/MacOS/Fake"
}
teardown() { [ -n "${WORK:-}" ] && rm -rf "$WORK"; }

build() {
  sh "$BUILD" --root "$WORK/root" --identifier dev.mavergreen.fake \
    --version 1.2.3 --install-location / --out "$1"
}

@test "build_component_pkg: writes a component that installs in place" {
  run build "$WORK/clean.pkg"
  [ "$status" -eq 0 ]
  [ -f "$WORK/clean.pkg" ]
  run sh "$GATE" "$WORK/clean.pkg"
  [ "$status" -eq 0 ]
}

@test "build_component_pkg: stdout is the out path alone and the bundle count goes to stderr" {
  out="$(build "$WORK/clean.pkg" 2>"$WORK/err")"
  [ "$out" = "$WORK/clean.pkg" ]
  grep -q 'forced install-in-place on 1 bundle component(s)' "$WORK/err"
}

@test "build_component_pkg: the logged bundle count is the bundles the pkg declares, through a linked root and a framework" {
  F="$APP/Contents/Frameworks/Sparkle.framework"
  mkdir -p "$F/Versions/A/Resources"
  sed 's/dev.mavergreen.fake/org.sparkle-project.Sparkle/' "$APP/Contents/Info.plist" > "$F/Versions/A/Resources/Info.plist"
  ln -s A "$F/Versions/Current"
  ln -s Versions/Current/Resources "$F/Resources"
  ln -s root "$WORK/linked"
  out="$(sh "$BUILD" --root "$WORK/linked" --identifier dev.mavergreen.fake --version 1.2.3 \
    --install-location / --out "$WORK/linked.pkg" 2>"$WORK/err")"
  [ "$out" = "$WORK/linked.pkg" ]
  "$STEVEDORE" expand "$WORK/linked.pkg" "$WORK/x"
  [ "$(grep -c '<bundle path=' "$WORK/x/PackageInfo")" -eq 2 ]
  grep -q 'forced install-in-place on 2 bundle component(s)' "$WORK/err"
}

@test "build_component_pkg: leaves no -components.plist" {
  run build "$WORK/clean.pkg"
  [ "$status" -eq 0 ]
  [ ! -e "$WORK/clean-components.plist" ]
}

@test "build_component_pkg: same tree same bytes" {
  build "$WORK/a.pkg" >/dev/null 2>&1
  build "$WORK/b.pkg" >/dev/null 2>&1
  cmp "$WORK/a.pkg" "$WORK/b.pkg"
}

@test "build_component_pkg: no epoch source fails naming SOURCE_DATE_EPOCH" {
  mkdir "$WORK/nogit"
  cd "$WORK/nogit"
  unset SOURCE_DATE_EPOCH
  GIT_CEILING_DIRECTORIES="$WORK" run build "$WORK/none.pkg"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q SOURCE_DATE_EPOCH
  [ ! -e "$WORK/none.pkg" ]
}

@test "build_component_pkg: a missing argument exits 2" {
  run sh "$BUILD" --root "$WORK/root" --identifier x --version 1 --install-location /
  [ "$status" -eq 2 ]
}

@test "build_component_pkg: an unknown argument exits 2" {
  run sh "$BUILD" --bogus
  [ "$status" -eq 2 ]
}

@test "build_component_pkg: a missing root exits 1" {
  run sh "$BUILD" --root "$WORK/nope" --identifier x --version 1 --install-location / --out "$WORK/x.pkg"
  [ "$status" -eq 1 ]
}

@test "build_component_pkg: rejects AppleDouble without stripping the original" {
  mkdir -p "$WORK/dirty/x"
  printf 'data\n' > "$WORK/dirty/x/f"; printf 'junk\n' > "$WORK/dirty/x/._f"
  run sh "$BUILD" --root "$WORK/dirty" --identifier dev.mavergreen.fake --version 1 \
    --install-location / --out "$WORK/dirty.pkg"
  [ "$status" -eq 1 ]
  [ -f "$WORK/dirty/x/._f" ]
  [ ! -e "$WORK/dirty.pkg" ]
  [[ "$output" == *AppleDouble* ]] || false
}

@test "gate: missing pkg fails loudly rather than passing vacuously" {
  run sh "$GATE" "$WORK/does-not-exist.pkg"
  [ "$status" -ne 0 ]
}

@test "gate: a pkg whose bundles are relocatable and version-checked is rejected (this is the shipped-bug shape)" {
  run build "$WORK/clean.pkg"
  [ "$status" -eq 0 ]
  x="$WORK/plain-x"
  "$STEVEDORE" expand "$WORK/clean.pkg" "$x"
  id="$(sed -n 's/.*<bundle path="[^"]*" id="\([^"]*\)".*/\1/p' "$x/PackageInfo" | head -1)"
  [ -n "$id" ]
  sed "s|<relocate/>|<relocate><bundle id=\"$id\"/></relocate>|; s|<bundle-version/>|<bundle-version><bundle id=\"$id\"/></bundle-version>|" "$x/PackageInfo" > "$x/PackageInfo.new"
  mv "$x/PackageInfo.new" "$x/PackageInfo"
  "$STEVEDORE" xar --mtime 1700000000 --out "$WORK/plain.pkg" none Bom "$x/Bom" none Payload "$x/Payload" none PackageInfo "$x/PackageInfo"
  run sh "$GATE" "$WORK/plain.pkg"
  [ "$status" -ne 0 ]
  echo "$output" | grep -q 'BundleIsRelocatable is ON'
  echo "$output" | grep -q 'BundleIsVersionChecked is ON'
}

@test "build_component_pkg: a umask-002 stage gives a payload with no group or world write" {
  rm -rf "$WORK/root"
  ( umask 002
    mkdir -p "$WORK/root/usr/local/mavergreen/w/bin" "$WORK/root/usr/local/mavergreen/w/share"
    printf '#!/bin/sh\n' > "$WORK/root/usr/local/mavergreen/w/bin/w"; chmod +x "$WORK/root/usr/local/mavergreen/w/bin/w"
    printf 'd\n' > "$WORK/root/usr/local/mavergreen/w/share/d"
    printf 's\n' > "$WORK/root/usr/local/mavergreen/w/bin/s"
    chgrp "$(id -gn)" "$WORK/root/usr/local/mavergreen/w/bin/s"
    chmod 6775 "$WORK/root/usr/local/mavergreen/w/bin/s"
    ln -s w "$WORK/root/usr/local/mavergreen/w/bin/l" )
  [ $? -eq 0 ] || return 1
  build "$WORK/u.pkg" > /dev/null 2> "$WORK/err"
  grep -q 'build_component_pkg: normalised 9 payload entries' "$WORK/err"
  [ -L "$WORK/root/usr/local/mavergreen/w/bin/l" ]
  "$STEVEDORE" expand "$WORK/u.pkg" "$WORK/x"
  gzip -dc "$WORK/x/Payload" | cpio -itv 2>/dev/null | awk '$1 !~ /^l/ { print $1, $NF }' | LC_ALL=C sort -k2 > "$WORK/modes"
  printf '%s\n' 'drwxr-xr-x .' 'drwxr-xr-x ./usr' 'drwxr-xr-x ./usr/local' 'drwxr-xr-x ./usr/local/mavergreen' \
    'drwxr-xr-x ./usr/local/mavergreen/w' 'drwxr-xr-x ./usr/local/mavergreen/w/bin' \
    '-rwsr-sr-x ./usr/local/mavergreen/w/bin/s' '-rwxr-xr-x ./usr/local/mavergreen/w/bin/w' \
    'drwxr-xr-x ./usr/local/mavergreen/w/share' '-rw-r--r-- ./usr/local/mavergreen/w/share/d' > "$WORK/want"
  diff "$WORK/want" "$WORK/modes"
  build "$WORK/v.pkg" > /dev/null 2> "$WORK/err"
  grep -q 'build_component_pkg: normalised 0 payload entries' "$WORK/err"
  cmp "$WORK/u.pkg" "$WORK/v.pkg"
}

@test "build_component_pkg: refuses to write output when payload chmod fails" {
  chmod 0777 "$APP/Contents/MacOS/Fake"
  mkdir "$WORK/bin"
  cat > "$WORK/bin/chmod" <<'SCRIPT'
#!/bin/sh
if [ "$1" = go-w ]; then exit 1; fi
exec /bin/chmod "$@"
SCRIPT
  chmod +x "$WORK/bin/chmod"
  export PATH="$WORK/bin:$PATH"
  run build "$WORK/unsafe.pkg"
  [ "$status" -eq 1 ]
  printf '%s\n' "$output" | grep -F 'payload-modes: cannot normalize payload members'
  [ ! -e "$WORK/unsafe.pkg" ]
}

@test "build_component_pkg: the payload root entry is 0755 whatever the staged root's mode" {
  for m in 775 700 3775; do
    chmod "$m" "$WORK/root"
    build "$WORK/r$m.pkg" >/dev/null 2>&1
    rm -rf "$WORK/x"; "$STEVEDORE" expand "$WORK/r$m.pkg" "$WORK/x"
    [ "$(gzip -dc "$WORK/x/Payload" | cpio -itv 2>/dev/null | awk '$NF == "." { print $1 }')" = drwxr-xr-x ]
  done
  cmp "$WORK/r775.pkg" "$WORK/r700.pkg"
  cmp "$WORK/r775.pkg" "$WORK/r3775.pkg"
}
