#!/usr/bin/env bats
# platform: host-agnostic
setup() {
  HELPER="$BATS_TEST_DIRNAME/../scripts/fetch_product_tar.sh"
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/linux-host.XXXXXX")"
  printf 'widget dev.mavergreen.widget widget-repo\n' > "$WORK/names"
  export MAVERGREEN_PRODUCT_NAMES="$WORK/names" MAVERGREEN_RELEASES="file://$WORK/releases" MAVERGREEN_TAR_CACHE="$WORK/cache"
  REL="$WORK/releases/Mavergreen/widget-repo/releases/download/1.0"
  mkdir -p "$REL"
  ASSET="$REL/widget-1.0-linux-x86_64.tar.gz"
  ln -s "$WORK" "$WORK/alias"
  DEST="$WORK/alias/out with spaces/widget"
}
teardown() { rm -rf "$WORK"; }
fixture() {
  python3 - "$ASSET" "${1:-safe}" <<'PY'
import io,sys,tarfile
p='opt/mavergreen/widget/'
with tarfile.open(sys.argv[1],'w:gz') as t:
 def file(n,data=b'W'):
  m=tarfile.TarInfo(n);m.mode=0o755;m.size=len(data);t.addfile(m,io.BytesIO(data))
 kind=sys.argv[2]
 if kind=='top-link':
  m=tarfile.TarInfo('opt/mavergreen');m.type=tarfile.SYMTYPE;m.linkname='/tmp';t.addfile(m)
 dirs=() if kind=='implicit' else ('opt/','opt/mavergreen/',p,p+'bin/') if kind!='top-link' else (p,p+'bin/')
 for d in dirs:
  m=tarfile.TarInfo(d);m.type=tarfile.DIRTYPE;m.mode=0o755;t.addfile(m)
 file(p+'bin/tool')
 m=tarfile.TarInfo(p+'bin/alias');m.type=tarfile.SYMTYPE;m.linkname='tool';t.addfile(m)
 if kind=='absolute':file('/tmp/escaped')
 if kind=='traversal':file(p+'../../escaped')
 if kind=='duplicate':file(p+'bin/tool',b'bad')
 if kind=='escape':
  m=tarfile.TarInfo(p+'outside');m.type=tarfile.SYMTYPE;m.linkname='../../../../tmp';t.addfile(m)
 if kind=='parent-link':file(p+'bin/alias/overwrite')
 if kind=='abslink':
  m=tarfile.TarInfo(p+'bin/abs');m.type=tarfile.SYMTYPE;m.linkname='/bin/sh';t.addfile(m)
 if kind=='setgid':
  m=tarfile.TarInfo(p+'bin/sgid');m.mode=0o2755;m.size=1;t.addfile(m,io.BytesIO(b'S'))
 if kind=='sticky':
  m=tarfile.TarInfo(p+'bin/stck');m.mode=0o1755;m.size=1;t.addfile(m,io.BytesIO(b'S'))
 if kind=='groupw':
  m=tarfile.TarInfo(p+'bin/shared');m.mode=0o664;m.size=1;t.addfile(m,io.BytesIO(b'G'))
 if kind=='setuid':
  m=tarfile.TarInfo(p+'bin/suid');m.mode=0o4755;m.size=1;t.addfile(m,io.BytesIO(b'S'))
 if kind=='special':
  m=tarfile.TarInfo(p+'device');m.type=tarfile.FIFOTYPE;t.addfile(m)
PY
  SHA="$(python3 -c 'import hashlib,pathlib,sys; print(hashlib.sha256(pathlib.Path(sys.argv[1]).read_bytes()).hexdigest())' "$ASSET")"
  printf '%s  %s\n' "$SHA" "$(basename "$ASSET")" > "$REL/SHA256SUMS"
}
@test 'fetches verified against the release SHA256SUMS, preserves links/modes and returns only prefix' {
  fixture
  out="$(sh "$HELPER" widget 1.0 "$DEST" 2>/dev/null)"
  [ "$out" = "$(cd "$DEST" && pwd -P)" ]
  [ "$(cat "$DEST/bin/tool")" = W ]
  [ -x "$DEST/bin/tool" ] && [ -L "$DEST/bin/alias" ]
}
@test 'rejects a SHA256SUMS digest that does not match and a poisoned cached archive' {
  fixture
  printf '%064d  %s\n' 0 "$(basename "$ASSET")" > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -ne 0 ]
  printf '%s  %s\n' "$SHA" "$(basename "$ASSET")" > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ]
  printf poison >> "$WORK/cache/widget-repo/1.0/widget-1.0-linux-x86_64.tar.gz"
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ]
  run sh "$HELPER" widget 1.0 "$WORK/other"; [ "$status" -ne 0 ]
}
@test 'validates cached executable contents and retains an unchanged prefix' {
  fixture
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ]
  echo kept > "$DEST/marker"
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ]
  [ -f "$DEST/marker" ]
  echo corrupt > "$DEST/bin/tool"
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -ne 0 ]
}
@test 'rejects unsafe archives and preserves an existing destination' {
  for kind in absolute traversal duplicate escape parent-link special; do
    fixture "$kind"
    rm -rf "$WORK/cache"
    mkdir -p "$DEST"; echo kept > "$DEST/marker"
    run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -ne 0 ]
    [ "$(cat "$DEST/marker")" = kept ]
  done
}
@test 'concurrent fetches return one complete unchanged prefix' {
  fixture
  for i in 1 2 3; do sh "$HELPER" widget 1.0 "$DEST" > "$WORK/out$i" 2> "$WORK/err$i" & done
  wait
  for i in 1 2 3; do [ "$(cat "$WORK/out$i")" = "$(cd "$DEST" && pwd -P)" ]; done
  [ "$(cat "$DEST/bin/tool")" = W ]
}
@test 'rejects a cached implicit parent replaced with a symlink' {
  fixture
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ]
  mv "$DEST/bin" "$DEST/other"
  ln -s other "$DEST/bin"
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -ne 0 ]
}
@test 'an asset SHA256SUMS does not list fails, saying so, and extracts nothing' {
  fixture
  printf '%s  %s\n' "$SHA" other-1.0-linux-x86_64.tar.gz > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"widget-1.0-linux-x86_64.tar.gz is not listed"*"SHA256SUMS"* ]] || { echo "$output"; return 1; }
  [ ! -e "$DEST" ]
}
@test 'a release with no SHA256SUMS fails' {
  fixture
  rm "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not fetch"*"SHA256SUMS"* ]] || { echo "$output"; return 1; }
  [ ! -e "$DEST" ]
}
@test 'a digest that does not match the archive fails naming both digests' {
  fixture
  printf '%064d  %s\n' 0 "$(basename "$ASSET")" > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"$SHA"* ]] || { echo "$output"; return 1; }
  [ ! -e "$DEST" ]
}
@test 'a name listed twice is not verified' {
  fixture
  printf '%s  %s\n%064d  %s\n' "$SHA" "$(basename "$ASSET")" 0 "$(basename "$ASSET")" > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -ne 0 ]
}
@test 'product-tar.py takes a destination beneath a symlinked ancestor' {
  fixture
  run python3 "$BATS_TEST_DIRNAME/../scripts/product-tar.py" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$WORK/direct/bin/tool")" = W ] && [ -L "$WORK/direct/bin/alias" ]
  run python3 "$BATS_TEST_DIRNAME/../scripts/product-tar.py" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
@test 'product-tar.py refuses a symlinked destination and a symlink within the tree' {
  fixture
  mkdir "$WORK/real"
  ln -s real "$WORK/linked"
  run python3 "$BATS_TEST_DIRNAME/../scripts/product-tar.py" "$ASSET" widget "$SHA" "$WORK/alias/linked"
  [ "$status" -ne 0 ]
  [[ "$output" == *"destination must not be a symlink"* ]] || { echo "$output"; return 1; }
  [ -z "$(ls "$WORK/real")" ]
  run python3 "$BATS_TEST_DIRNAME/../scripts/product-tar.py" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  mv "$WORK/direct/bin" "$WORK/direct/other"
  ln -s other "$WORK/direct/bin"
  run python3 "$BATS_TEST_DIRNAME/../scripts/product-tar.py" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -ne 0 ]
  [[ "$output" == *": bin"* ]] || { echo "$output"; return 1; }
}
@test 'product-tar.sh takes a destination beneath a symlinked ancestor' {
  fixture
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$WORK/direct/bin/tool")" = W ] && [ -L "$WORK/direct/bin/alias" ]
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
@test 'product-tar.sh refuses a symlinked destination and a symlink within the tree' {
  fixture
  mkdir "$WORK/real"
  ln -s real "$WORK/linked"
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/alias/linked"
  [ "$status" -ne 0 ]
  [[ "$output" == *"destination must not be a symlink"* ]] || { echo "$output"; return 1; }
  [ -z "$(ls "$WORK/real")" ]
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  mv "$WORK/direct/bin" "$WORK/direct/other"
  ln -s other "$WORK/direct/bin"
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/alias/direct"
  [ "$status" -ne 0 ]
  [[ "$output" == *"cached directory changed: bin"* ]] || { echo "$output"; return 1; }
}
macos_fixture() {
  MASSET="$REL/widget-1.0-macos-x86_64.tar.gz"
  python3 - "$MASSET" "${1:-safe}" <<'PY'
import io,sys,tarfile
p='widget-1.0/'
with tarfile.open(sys.argv[1],'w:gz') as t:
 for d in (p,p+'bin/'):
  m=tarfile.TarInfo(d);m.type=tarfile.DIRTYPE;m.mode=0o755;t.addfile(m)
 m=tarfile.TarInfo(p+'bin/tool');m.mode=0o755;m.size=1;t.addfile(m,io.BytesIO(b'M'))
 if sys.argv[2]=='outside':
  m=tarfile.TarInfo('stray');m.mode=0o644;m.size=1;t.addfile(m,io.BytesIO(b'S'))
PY
  MSHA="$(python3 -c 'import hashlib,pathlib,sys; print(hashlib.sha256(pathlib.Path(sys.argv[1]).read_bytes()).hexdigest())' "$MASSET")"
  printf '%s  %s\n' "$MSHA" "$(basename "$MASSET")" > "$REL/SHA256SUMS"
}
@test '--platform macos-x86_64 unpacks the standalone archive top directory into DEST' {
  macos_fixture
  out="$(sh "$HELPER" --platform macos-x86_64 widget 1.0 "$DEST" 2>/dev/null)"
  [ "$out" = "$(cd "$DEST" && pwd -P)" ]
  [ "$(cat "$DEST/bin/tool")" = M ] && [ -x "$DEST/bin/tool" ]
  [ ! -e "$DEST/widget-1.0" ]
}
@test '--platform macos-x86_64 refuses an entry outside the top directory' {
  macos_fixture outside
  run sh "$HELPER" --platform macos-x86_64 widget 1.0 "$DEST"
  [ "$status" -ne 0 ] && [ ! -e "$DEST" ]
}
@test 'an unknown platform, or --platform with no value, is a usage error' {
  run sh "$HELPER" --platform beos widget 1.0 "$DEST"; [ "$status" -eq 2 ]
  run sh "$HELPER" --platform; [ "$status" -eq 2 ]
}
@test 'product-tar.py ARCHIVE SHORT SHA DEST keeps meaning opt/mavergreen/SHORT, as release workflows call it' {
  fixture
  run python3 "$BATS_TEST_DIRNAME/../scripts/product-tar.py" "$ASSET" widget "$SHA" "$WORK/direct"
  [ "$status" -eq 0 ] && [ "$(cat "$WORK/direct/bin/tool")" = W ]
}

@test 'product-tar.sh ARCHIVE SHORT SHA DEST keeps meaning opt/mavergreen/SHORT, as release workflows call it' {
  fixture
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/direct"
  [ "$status" -eq 0 ] && [ "$(cat "$WORK/direct/bin/tool")" = W ]
}
@test 'product-tar.sh refuses each unsafe archive by its own check, leaving DEST as it was' {
  while IFS=: read -r kind why; do
    fixture "$kind"
    mkdir -p "$WORK/direct"; echo kept > "$WORK/direct/marker"
    run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/direct"
    [ "$status" -eq 1 ] || { echo "$kind: $status $output"; return 1; }
    [[ "$output" == *"$why"* ]] || { echo "$kind should say $why: $output"; return 1; }
    [ "$(cat "$WORK/direct/marker")" = kept ] || { echo "$kind changed DEST"; return 1; }
  done <<'EOF'
absolute:unsafe or duplicate archive entry: /tmp/escaped
traversal:unsafe or duplicate archive entry: opt/mavergreen/widget/../../escaped
duplicate:unsafe or duplicate archive entry: opt/mavergreen/widget/bin/tool
escape:symlink escapes product: outside
abslink:absolute symlink: bin/abs
parent-link:entry beneath a symlink: opt/mavergreen/widget/bin/alias/overwrite
special:unsupported archive entry: opt/mavergreen/widget/device
setuid:special permission bits: opt/mavergreen/widget/bin/suid
setgid:special permission bits: opt/mavergreen/widget/bin/sgid
sticky:special permission bits: opt/mavergreen/widget/bin/stck
top-link:entry outside product prefix: opt/mavergreen
EOF
}
@test 'product-tar.sh refuses a cached implicit parent replaced with a symlink, naming it' {
  fixture implicit
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  mv "$WORK/direct/bin" "$WORK/direct/other"; ln -s other "$WORK/direct/bin"
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" widget "$SHA" "$WORK/direct"
  [ "$status" -eq 1 ] && [[ "$output" == *"cached parent became a symlink: bin/"* ]] || { echo "$output"; return 1; }
}
@test 'product-tar.sh refuses an entry outside the top directory by name' {
  macos_fixture outside
  run sh "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" --top widget-1.0 "$MASSET" "$MSHA" "$WORK/direct"
  [ "$status" -eq 1 ] && [[ "$output" == *"entry outside product prefix: stray"* ]] || { echo "$output"; return 1; }
}
@test 'product-tar.sh sets each file to its archive mode, whatever the umask' {
  fixture groupw
  run sh -c 'umask 022; exec sh "$1" "$2" widget "$3" "$4"' x "$BATS_TEST_DIRNAME/../scripts/product-tar.sh" "$ASSET" "$SHA" "$WORK/direct"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(ls -l "$WORK/direct/bin/tool" | cut -c1-10)" = -rwxr-xr-x ] && [ "$(ls -l "$WORK/direct/bin/shared" | cut -c1-10)" = -rw-rw-r-- ] \
    || { ls -l "$WORK/direct/bin"; return 1; }
}
release() {  # $1 = tag, $2 = bin/tool's contents: a linux archive named for the bare version
  r="$WORK/releases/Mavergreen/widget-repo/releases/download/$1"; s="$WORK/src-$1/opt/mavergreen/widget/bin"
  mkdir -p "$r" "$s"
  printf '%s\n' "$2" > "$s/tool"
  (cd "$WORK/src-$1" && tar -czf "$r/widget-1.0-linux-x86_64.tar.gz" opt) || return 1
  printf '%s  widget-1.0-linux-x86_64.tar.gz\n' "$(python3 -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$r/widget-1.0-linux-x86_64.tar.gz")" > "$r/SHA256SUMS"
}
@test 'a pin with no v finds the release tagged with one, naming that tag in the stamp' {
  rmdir "$REL"; release v1.0 tagged
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$DEST/bin/tool")" = tagged ]
  [[ "$(cat "$DEST/.mavergreen-archive-sha256")" == *" tag=v1.0" ]] || { cat "$DEST/.mavergreen-archive-sha256"; return 1; }
}
@test 'a pin with a v finds the release tagged without one, the asset named for the bare version' {
  rmdir "$REL"; release 1.0 bare
  run sh "$HELPER" widget v1.0 "$DEST"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$DEST/bin/tool")" = bare ]
  [[ "$(cat "$DEST/.mavergreen-archive-sha256")" == *" tag=1.0" ]] || { cat "$DEST/.mavergreen-archive-sha256"; return 1; }
}
@test 'the tag as the pin gives it wins when both forms exist' {
  release 1.0 plain; release v1.0 vee
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ] && [ "$(cat "$DEST/bin/tool")" = plain ] || { echo "$output"; return 1; }
  run sh "$HELPER" widget v1.0 "$DEST"; [ "$status" -eq 0 ] && [ "$(cat "$DEST/bin/tool")" = vee ] || { echo "$output"; return 1; }
  run sh "$HELPER" widget 1.0 "$DEST"; [ "$status" -eq 0 ] && [ "$(cat "$DEST/bin/tool")" = plain ] || { echo "$output"; return 1; }
}
@test 'a release missing under both tags fails naming both' {
  rmdir "$REL"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ] && [[ "$output" == *"no release 1.0 or v1.0"* ]] || { echo "$output"; return 1; }
  run sh "$HELPER" widget v1.0 "$DEST"
  [ "$status" -eq 1 ] && [[ "$output" == *"no release v1.0 or 1.0"* ]] || { echo "$output"; return 1; }
  [ ! -e "$DEST" ]
}
@test 'a found release whose SHA256SUMS does not list the asset fails, not falling back to the other tag' {
  release 1.0 plain; release v1.0 vee
  printf '%064d  other.tar.gz\n' 0 > "$REL/SHA256SUMS"
  run sh "$HELPER" widget 1.0 "$DEST"
  [ "$status" -eq 1 ] && [[ "$output" == *"in widget-repo's release 1.0"* ]] || { echo "$output"; return 1; }
  [ ! -e "$DEST" ]
}
@test '--thin takes x86_64 or arm64 only, and a value' {
  run sh "$HELPER" --thin i386 widget 1.0 "$DEST"; [ "$status" -eq 2 ] || { echo "$output"; return 1; }
  run sh "$HELPER" --thin x86_64h --platform macos-universal widget 1.0 "$DEST"; [ "$status" -eq 2 ]
  run sh "$HELPER" --platform macos-universal --thin; [ "$status" -eq 2 ]
  [ ! -e "$DEST" ]
}
