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
for tool in chmod mv mktemp cat rm; do
  cat > "$w/bin/$tool" <<'EOF'
#!/bin/sh
tool=${0##*/}
for arg do
  case "$arg" in
    */usr/local/bin/.mavergreen.new*) file=helper ;;
    */etc/paths.d/.mavergreen.new*) file=paths ;;
    */etc/manpaths.d/.mavergreen.new*) file=manpaths ;;
    */.installed-version.new*) file=marker ;;
    */installed-version) file=marker ;;
    */.base/1.0.10) file=stage ;;
    */usr/local/bin/mavergreen) file=helper ;;
    *) continue ;;
  esac
  if [ "$FAULT:$tool" = "write-$file:mktemp" ]; then
    echo "$FAULT" >&2
    printf '%s/no-parent/file\n' "${arg%/*}"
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
mode() { ls -lL "$1" | cut -c1-10; }
check_success() {
  post none || fail "clean promotion refused"
  cmp "$live" "$w/new" && [ "$(mode "$live")" = -rwxr-xr-x ] || fail "helper not promoted"
  [ "$(cat "$marker")" = "$version" ] && [ "$(mode "$marker")" = -rw-r--r-- ] || fail "wrong marker"
  [ "$(cat "$paths")" = new-paths ] && [ "$(cat "$manpaths")" = new-manpaths ] || fail "paths incomplete"
  [ "$(mode "$paths")$(mode "$manpaths")" = -rw-r--r---rw-r--r-- ] || fail "paths are not readable by all"
  [ ! -e "$stage" ] || fail "successful stage not cleared"
}
no_temp() { [ -z "$(find "$vol" -name '.*.new.*' -print)" ] || fail "temporary output left behind"; }
# a kept helper: exit 0, unchanged, and the marker says $1, so a released base cannot downgrade it either
check_kept() {
  cmp "$live" "$w/old" || fail "helper not kept"
  [ "$(cat "$marker")" = "$1" ] || fail "marker is not the kept helper's: $(cat "$marker")"
  [ "$(cat "$paths")" = old-paths ] && [ "$(cat "$manpaths")" = old-manpaths ] || fail "a kept helper's paths changed"
  [ ! -e "$stage" ] || fail "skipped stage not cleared"
  no_temp
}
restage() {
  mkdir -p "$stage"; cp "$w/new" "$stage/mavergreen"
  echo new-paths > "$stage/paths"; echo new-manpaths > "$stage/manpaths"
}

for fault in write-helper chmod-helper mv-helper; do
  setup "$fault" 1.0.9 1.0.9
  if post "$fault"; then fail "a helper that could not be installed reported success"; fi
  grep -qx "$fault" "$w/err" || fail "fault was not exercised"
  cmp "$live" "$w/old" && [ "$(cat "$marker")" = 1.0.9 ] || fail "helper or marker changed"
  [ -f "$stage/mavergreen" ] && [ -f "$stage/paths" ] && [ -f "$stage/manpaths" ] || fail "lost retry inputs"
  no_temp
  check_success
done
for fault in write-marker chmod-marker mv-marker cat-marker write-paths chmod-paths mv-paths \
    write-manpaths chmod-manpaths mv-manpaths rm-stage; do
  setup "$fault" 1.0.9 1.0.9
  post "$fault" || fail "failed the product over a file that is not the helper"
  grep -qx "$fault" "$w/err" || [ "$fault" = cat-marker ] || fail "fault was not exercised"
  cmp "$live" "$w/new" || fail "helper not promoted"
  no_temp
  restage
  check_success
done
setup stale-marker-retry 1.0.9 1.0.9
post mv-marker || fail "refused"
sh "$here/../scripts/build-base-component.sh" --emit-postinstall "$w/older" --version 1.0.9
mkdir "$base/1.0.9"; cp "$w/old" "$base/1.0.9/mavergreen"
EXEC_LOG="$w/ran" sh "$w/older" /fixture.pkg "$vol/" "$vol/" || fail "older base did not skip"
cmp "$live" "$w/new" && [ "$(cat "$marker")" = "$version" ] || fail "an older base must keep the helper and repair the marker"

setup equal-marker-stale-helper 1.0.9 1.0.10
check_success
setup high-marker-stale-helper 1.0.9 1.0.11
check_success
setup newer 1.0.11 1.0.11
post none || fail "newer helper refused"
check_kept 1.0.11
for cur in missing empty 1.0.9 1.0.12 1.0.x .1 1. 1..0 junk; do
  setup "newer-helper-marker $cur" 1.0.11 "$cur"
  case "$cur" in missing) rm "$marker" ;; empty) : > "$marker" ;; esac
  post none || fail "a wrong marker beside a newer helper failed the install"
  case "$cur" in
    missing|empty|1.0.9|1.0.12) [ ! -s "$w/err" ] || fail "a readable marker needs no report" ;;
    *) grep -qxF "mavergreen-base: malformed installed-version marker; keeping newer helper 1.0.11 (incoming $version)" "$w/err" \
         || fail "malformed marker not named" ;;
  esac
  check_kept 1.0.11
  [ "$(mode "$marker")" = -rw-r--r-- ] || fail "the repaired marker is not readable by all"
done
for fault in write-marker chmod-marker mv-marker; do
  setup "newer-helper $fault" 1.0.11 junk
  post "$fault" || fail "an unrepairable marker failed the install"
  grep -qx "$fault" "$w/err" || fail "fault was not exercised"
  grep -qxF "mavergreen-base: could not write $marker" "$w/err" || fail "unrepaired marker not reported"
  check_kept junk
done
setup newer-helper-cat-marker 1.0.11 1.0.11
post cat-marker || fail "an unreadable marker failed the install"
check_kept 1.0.11
setup newer-helper-rm-stage 1.0.11 1.0.11
post rm-stage || fail "a staged copy that cannot be removed failed the install"
grep -qxF "mavergreen-base: could not remove $stage" "$w/err" && cmp "$live" "$w/old" || fail "helper changed"
setup newer-helper-marker-directory 1.0.11 1.0.11
rm "$marker"; mkdir "$marker"
post none || fail "a marker directory failed the install"
cmp "$live" "$w/old" && [ -z "$(ls -A "$marker")" ] || fail "wrote into a marker directory"
setup newer-not-executable 1.0.11 1.0.11
chmod 644 "$live"
post none || fail "newer helper without its execute bit refused"
check_kept 1.0.11
[ -x "$live" ] || fail "execute bit not restored"
setup newer-not-executable-stuck 1.0.11 1.0.11
chmod 644 "$live"
post chmod-helper || fail "a stuck mode failed the install"
cmp "$live" "$w/old" && [ -x "$stage/mavergreen" ] || fail "the product has no helper to link with"

setup not-executable "$version" "$version"
chmod 644 "$live"
check_success
setup damaged-same-version "$version" "$version"
echo '# damaged' >> "$live"
check_success
for cur in 1.0.9 "$version" junk; do
  setup "opaque-helper-marker $cur" 1.0.9 "$cur"
  printf '#!/bin/sh\nMAVERGREEN_VERSION="1.0.11" # edited\n' > "$live"
  check_success
done
setup opaque-helper-newer-marker 1.0.9 1.0.11
echo opaque > "$live"; cp "$live" "$w/old"
post none || fail "a helper of unknown version failed the install"
grep -qxF "mavergreen-base: cannot read the version of $live; keeping it as 1.0.11 (incoming $version)" "$w/err" || fail "not reported"
check_kept 1.0.11
setup opaque-not-executable 1.0.9 1.0.11
echo opaque > "$live"; chmod 644 "$live"
check_success
setup empty-helper 1.0.9 1.0.11
: > "$live"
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
[ -L "$live" ] || fail "a link to a newer helper must be kept"
check_kept 1.0.11
setup helper-directory 1.0.9 1.0.9
rm "$live"; mkdir "$vol/dir"; ln -s "$vol/dir" "$live"
if post none; then fail "a helper linked to a directory accepted"; fi
[ -z "$(ls -A "$vol/dir")" ] && [ -d "$stage" ] || fail "wrote through a link to a directory"
for dir in marker paths manpaths; do
  setup "$dir-directory" 1.0.9 1.0.9
  eval "dest=\$$dir"
  rm "$dest"; mkdir "$dest"
  post none || fail "a directory in the way of $dir failed the product"
  grep -qxF "mavergreen-base: could not write $dest" "$w/err" || fail "not reported"
  cmp "$live" "$w/new" && [ -z "$(ls -A "$dest")" ] || fail "helper not promoted, or wrote into the directory"
  rmdir "$dest"; restage
  check_success
done
setup malformed-marker-older 1.0.9 junk
check_success
setup malformed-marker-equal "$version" junk
check_success
setup same-healthy "$version" "$version"
echo new-paths > "$paths"; echo new-manpaths > "$manpaths"
post write-helper && [ ! -s "$w/err" ] || fail "healthy helper was reinstalled"
[ ! -e "$stage" ] || fail "skipped stage not cleared"
rm "$paths"
post none || fail "a healthy helper with no staged copy must not fail"
setup same-incomplete "$version" "$version"
rm "$manpaths"
check_success
setup same-bad-stage "$version" "$version"
rm "$stage/mavergreen"
post none || fail "a bad staged helper failed the product though the same version is installed"
cmp "$live" "$w/old" || fail "helper changed"
setup linked-staged-paths 1.0.9 1.0.9
echo secret > "$vol/secret"; rm "$stage/paths"; ln -s "$vol/secret" "$stage/paths"
post none || fail "bad staged paths failed the product"
[ "$(cat "$paths")" = old-paths ] && cmp "$live" "$w/new" || fail "linked staged paths published"
setup wrong-stage 1.0.9 1.0.9
helper 1.0.8 "$stage/mavergreen"
if post none; then fail "wrong helper version published"; fi
cmp "$live" "$w/old" && [ "$(cat "$marker")" = 1.0.9 ] || fail "invalid stage changed live version"
cp "$w/new" "$stage/mavergreen"
check_success
[ ! -e "$w/ran" ] || fail "executed target code"
echo 'PASS: base-promotion'
