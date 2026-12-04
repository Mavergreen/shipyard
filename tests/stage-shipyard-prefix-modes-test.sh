#!/bin/sh
# platform: host-agnostic
# spec: scripts/build_component_pkg.sh -- Linux and pkg staging preserve the same published mode contract without group/world write.
set -eu
LC_ALL=C;export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
w=$(mktemp -d "${TMPDIR:-/tmp}/prefix-modes.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir -p "$w/project/scripts/policy" "$w/project/payload" "$w/stage"
cp "$here/scripts/policy/normalize-payload-modes.sh" "$w/project/scripts/policy/"
cp "$here/scripts/stage-shipyard-prefix.sh" "$w/project/scripts/"
printf 'data\n' > "$w/project/payload/data"
printf '#!/bin/sh\nexit 0\n' > "$w/project/payload/tool"
printf 'private\n' > "$w/project/payload/private"
printf 'outside\n' > "$w/external"
printf 'sibling\n' > "$w/stage/sibling"
chmod 775 "$w/project/payload" "$w/project/payload/tool"
chmod 664 "$w/project/payload/data"
chmod 600 "$w/project/payload/private"
chmod 666 "$w/external" "$w/stage/sibling"
ln -s "$w/external" "$w/project/payload/external"
cat > "$w/project/CMakeLists.txt" <<'CMAKE'
cmake_minimum_required(VERSION 3.16)
project(prefix_modes NONE)
install(DIRECTORY payload/ DESTINATION share USE_SOURCE_PERMISSIONS)
CMAKE
mode() { ls -ld "$1" | cut -c1-10; }
for mask in 0002 0077;do
 (
  umask "$mask"
  sh "$w/project/scripts/stage-shipyard-prefix.sh" --stage "$w/stage/$mask" --build "$w/build-$mask" --prefix /opt/example --version 1.2.3
 ) > "$w/out" 2> "$w/err" || { cat "$w/err";exit 1; }
 prefix=$w/stage/$mask/opt/example
 [ "$(cat "$w/out")" = "$prefix" ]
 for pair in 'data -rw-r--r--' 'tool -rwxr-xr-x' 'private -rw-------';do
  file=${pair%% *};expected=${pair#* }
  actual=$(mode "$prefix/share/$file")
  [ "$actual" = "$expected" ] || { echo "FAIL: umask $mask staged $file mode $actual expected $expected";exit 1; }
 done
 [ "$(mode "$prefix")" = drwxr-xr-x ]
 [ "$(mode "$prefix/share")" = drwxr-xr-x ]
 [ -L "$prefix/share/external" ] && [ "$(readlink "$prefix/share/external")" = "$w/external" ]
 [ "$(mode "$w/external")" = -rw-rw-rw- ]
 [ "$(mode "$w/stage/sibling")" = -rw-rw-rw- ]
done
printf 'PASS: stage-shipyard-prefix-modes\n'
