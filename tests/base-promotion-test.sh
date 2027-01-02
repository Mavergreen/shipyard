#!/bin/sh
# platform: host-agnostic
# spec: scripts/templates/base-postinstall.sh -- exercise the emitted script on disposable volumes.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/base-promotion.XXXXXX")"
trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $case_name: $*" >&2; cat "$w/err" >&2; exit 1; }
version=1.0.10
sh "$here/../scripts/build-base-component.sh" --emit-postinstall "$w/post" --version "$version"
mkdir "$w/bin"
for tool in cp chmod mv mktemp cat; do
  cat > "$w/bin/$tool" <<'EOF'
#!/bin/sh
tool=${0##*/}
for arg do
  case "$arg" in
    */usr/local/bin/mavergreen.new*) file=helper ;;
    */etc/paths.d/.mavergreen.new*) file=paths ;;
    */etc/manpaths.d/.mavergreen.new*) file=manpaths ;;
    */installed-version.new*) file=marker ;;
    */installed-version) file=marker ;;
    *) continue ;;
  esac
  if [ "$FAULT:$tool:$file" = write-marker:mktemp:marker ]; then
    echo "$FAULT" >&2
    printf '%s/no-parent/marker\n' "${arg%/*}"
    exit 0
  fi
  if [ "$FAULT" = "$tool-$file" ]; then
    echo "$FAULT" >&2
    exit 17
  fi
done
PATH=/usr/bin:/bin; export PATH
exec "$tool" "$@"
EOF
  chmod +x "$w/bin/$tool"
done
helper() {
  printf '#!/bin/sh\nMAVERGREEN_VERSION="%s"\necho ran >> "$EXEC_LOG"\nexit 77\n' "$1" > "$2"
  chmod 755 "$2"
}
setup() {
  case_name=$1
  vol="$w/$1 volume"
  base="$vol/usr/local/mavergreen/.base"
  stage="$base/$version"
  marker="$base/installed-version"
  live="$vol/usr/local/bin/mavergreen"
  paths="$vol/etc/paths.d/mavergreen"
  manpaths="$vol/etc/manpaths.d/mavergreen"
  mkdir -p "$stage" "${live%/*}" "${paths%/*}" "${manpaths%/*}"
  helper "$2" "$live"
  helper "$version" "$stage/mavergreen"
  printf '%s\n' "$3" > "$marker"
  echo old-paths > "$paths"; echo old-manpaths > "$manpaths"
  echo new-paths > "$stage/paths"; echo new-manpaths > "$stage/manpaths"
  cp "$live" "$w/old"
  cp "$stage/mavergreen" "$w/new"
}
post() {
  PATH="$w/bin:/usr/bin:/bin" FAULT="$1" EXEC_LOG="$w/ran" \
    /bin/sh "$w/post" /fixture.pkg "$vol/" "$vol/" 2>"$w/err"
}
check_success() {
  post none || fail "clean promotion refused"
  cmp "$live" "$w/new" && [ -x "$live" ] || fail "helper not promoted"
  [ "$(cat "$marker")" = "$version" ] || fail "wrong marker"
  [ "$(cat "$paths")" = new-paths ] && [ "$(cat "$manpaths")" = new-manpaths ] || fail "paths incomplete"
  [ ! -e "$stage" ] || fail "successful stage not cleared"
}
for fault in cp-helper chmod-helper mv-helper cp-paths cp-manpaths chmod-paths chmod-manpaths \
    mv-paths mv-manpaths cat-marker write-marker chmod-marker mv-marker; do
  setup "$fault" 1.0.9 1.0.9
  if post "$fault"; then fail "failed promotion reported success"; fi
  grep -qx "$fault" "$w/err" || fail "fault was not exercised"
  [ "$(cat "$marker")" = 1.0.9 ] || fail "marker advanced"
  [ -f "$stage/mavergreen" ] && [ -f "$stage/paths" ] && [ -f "$stage/manpaths" ] || fail "lost retry inputs"
  [ -z "$(find "$vol" -name '*.new*' -print)" ] || fail "temporary output left behind"
  if [ "$fault" = mv-marker ]; then
    cmp "$live" "$w/new" || fail "marker attempted before helper"
    sh "$here/../scripts/build-base-component.sh" --emit-postinstall "$w/older" --version 1.0.9
    mkdir "$base/1.0.9"
    cp "$w/old" "$base/1.0.9/mavergreen"
    EXEC_LOG="$w/ran" sh "$w/older" /fixture.pkg "$vol/" "$vol/" || fail "older base did not skip"
    cmp "$live" "$w/new" || fail "stale marker allowed downgrade before retry"
  else
    cmp "$live" "$w/old" || fail "helper changed early"
  fi
  check_success
done
setup equal-marker-stale-helper 1.0.9 1.0.10
check_success
setup high-marker-stale-helper 1.0.9 1.0.11
check_success
setup newer 1.0.11 1.0.11
post none || fail "newer helper refused"
cmp "$live" "$w/old" && [ "$(cat "$marker")" = 1.0.11 ] && [ ! -e "$stage" ] || fail "downgrade"
setup missing-marker-newer 1.0.11 1.0.9
rm "$marker"
post none || fail "newer helper without marker refused"
cmp "$live" "$w/old" || fail "missing marker allowed downgrade"
for bad in 1.0.x .1 1. 1..0 junk; do
  setup "malformed-marker-newer $bad" 1.0.11 "$bad"
  post none || fail "a malformed marker beside a newer helper failed the install"
  grep -qxF "mavergreen-base: malformed installed-version marker; keeping newer helper 1.0.11 (incoming $version)" "$w/err" \
    || fail "malformed marker not named"
  cmp "$live" "$w/old" && [ "$(cat "$marker")" = 1.0.11 ] || fail "malformed marker not repaired from the kept helper"
  [ "$(cat "$paths")" = old-paths ] && [ "$(cat "$manpaths")" = old-manpaths ] || fail "malformed marker changed the paths"
  [ ! -e "$stage" ] || fail "malformed marker left the staged helper"
done
for fault in write-marker chmod-marker mv-marker; do
  setup "malformed-marker-newer $fault" 1.0.11 junk
  post "$fault" || fail "an unrepairable marker failed the install"
  grep -qx "$fault" "$w/err" || fail "fault was not exercised"
  grep -qxF "mavergreen-base: could not rewrite $vol/usr/local/mavergreen/.base/installed-version" "$w/err" || fail "unrepaired marker not reported"
  cmp "$live" "$w/old" && [ "$(cat "$marker")" = junk ] && [ ! -e "$stage" ] || fail "unrepaired marker changed the helper"
  [ -z "$(find "$vol" -name '*.new*' -print)" ] || fail "temporary output left behind"
done
setup empty-marker-newer 1.0.11 1.0.9
: > "$marker"
post none || fail "an empty marker beside a newer helper must skip, like a missing one"
cmp "$live" "$w/old" && [ ! -e "$stage" ] || fail "empty marker allowed a downgrade"
setup newer-not-executable 1.0.11 1.0.11
chmod 644 "$live"
post none || fail "newer helper without its execute bit refused"
cmp "$live" "$w/old" && [ -x "$live" ] || fail "newer helper without its execute bit was not kept and repaired"
setup not-executable "$version" "$version"
cp "$stage/paths" "$paths"; cp "$stage/manpaths" "$manpaths"; chmod 644 "$live"
check_success
setup opaque-not-executable 1.0.9 1.0.9
echo opaque > "$live"; chmod 644 "$live"
check_success
for link in live paths manpaths marker; do
  setup "linked-$link" 1.0.9 1.0.9
  eval "dest=\$$link"
  mv "$dest" "$vol/elsewhere"; ln -s "$vol/elsewhere" "$dest"
  cp "$vol/elsewhere" "$w/linked"
  check_success
  [ ! -L "$dest" ] && cmp "$vol/elsewhere" "$w/linked" || fail "a linked destination must be replaced, its target left alone"
  setup "dangling-$link" 1.0.9 1.0.9
  eval "dest=\$$link"
  rm "$dest"; ln -s "$vol/nowhere" "$dest"
  check_success
  [ ! -L "$dest" ] && [ ! -e "$vol/nowhere" ] || fail "a dangling destination must be replaced, its target not created"
done
setup linked-newer 1.0.11 1.0.11
mv "$live" "$vol/elsewhere"; ln -s "$vol/elsewhere" "$live"
post none || fail "a link to a newer helper refused"
[ -L "$live" ] && cmp "$vol/elsewhere" "$w/old" || fail "a link to a newer helper must be kept"
setup linked-directory 1.0.9 1.0.9
rm "$live"; mkdir "$vol/dir"; ln -s "$vol/dir" "$live"
if post none; then fail "a helper linked to a directory accepted"; fi
[ -z "$(ls "$vol/dir")" ] && [ -d "$stage" ] || fail "wrote through a link to a directory"
setup malformed-marker-older 1.0.9 junk
check_success
setup malformed-marker-equal "$version" junk
check_success
setup same-healthy "$version" "$version"
cp "$stage/paths" "$paths"; cp "$stage/manpaths" "$manpaths"
post cp-helper || fail "healthy helper was reinstalled"
[ ! -e "$stage" ] || fail "skipped stage not cleared"
post none || fail "a healthy helper with no staged copy must not fail"
setup same-incomplete "$version" "$version"
rm "$manpaths"
check_success
setup invalid-paths "$version" "$version"
cp "$stage/paths" "$paths"; cp "$stage/manpaths" "$manpaths"
rm "$stage/paths"; ln -s "$paths" "$stage/paths"
if post none; then fail "linked staged paths accepted"; fi
rm "$stage/paths"; cp "$paths" "$stage/paths"
check_success
setup wrong-stage 1.0.9 1.0.9
helper 1.0.8 "$stage/mavergreen"
if post none; then fail "wrong helper version published"; fi
cmp "$live" "$w/old" && [ "$(cat "$marker")" = 1.0.9 ] || fail "invalid stage changed live version"
cp "$w/new" "$stage/mavergreen"
check_success
setup opaque 1.0.9 1.0.11
echo opaque > "$live"
if post none; then fail "opaque executable accepted"; fi
[ "$(cat "$live")" = opaque ] && [ "$(cat "$marker")" = 1.0.11 ] && [ -d "$stage" ] || fail "opaque state changed"
setup marker-directory 1.0.9 1.0.9
rm "$marker"; mkdir "$marker"
if post none; then fail "marker directory accepted"; fi
cmp "$live" "$w/old" || fail "changed helper with invalid marker"
rmdir "$marker"
check_success
[ ! -e "$w/ran" ] || fail "executed target code"
echo 'PASS: base-promotion'
