#!/bin/sh
# platform: host-agnostic
# usage: sh tests/xcode-export-committed-test.sh
#        mavericks_export_xcode_sources COMMITTED: the fixture project's committed export (made on 10.9 by
#        tests/xcode-inputs-test.sh) is used as is, with no host tools built; a changed project.pbxproj,
#        target list, prefix, exporter pin or body, a missing header or file, and a body line or path an
#        export never writes are each refused, naming what differs.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
fx="$here/fixtures/xcode-inputs"
SC="${CMAKE:-$(command -v shipyard-cmake || echo /usr/local/mavergreen/bin/shipyard-cmake)}"
[ -x "$SC" ] || { echo "SKIP: no shipyard-cmake"; exit 77; }
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/xcode committed.XXXXXX")"
trap 'rm -rf "$w"' EXIT
fail=0
# spec: scripts/check-shell-portability.sh -- CMake's bracket arguments are built, never written, so no
#       '[' sits before '=' in this file.
lb="$(printf '%s==%s' '[' '[')" rb="$(printf '%s==%s' ']' ']')"
bad() { echo "FAIL: $*"; fail=1; }
cp -R "$fx/src" "$w/fx"
cp "$fx/committed.export.cmake" "$w/c.cmake"
use() { # $1 module dir, $2 committed file, $3 targets, $4 prefixes, then extra -D arguments
  m="$1" c="$2" t="$3" p="$4"; shift 4
  rm -f "$w/result"
  "$SC" -DMODULE_DIR="$m" -DPROJECT="$w/fx/fx.xcodeproj" -DTARGETS="$t" -DPREFIXES="$p" -DCOMMITTED="$c" \
    -DRESULT="$w/result" "$@" -P "$fx/committed.cmake" > "$w/log" 2>&1
}
refused() { # $1 what, $2 text the refusal must name; the rest as use()
  what="$1" want="$2"; shift 2
  if use "$@"; then bad "$what was accepted"
  elif [ -e "$w/result" ]; then bad "$what: a result was written"
  elif ! tr -s ' \n' '  ' < "$w/log" | grep -qF -- "$want"; then bad "$what: the refusal does not name '$want': $(cat "$w/log")"
  fi
}

echo "== the committed export is used, and no host tools are built"
use "$root" "$w/c.cmake" "App;Lib Thing" "APP;LIB__THING" || bad "the committed export was refused: $(cat "$w/log")"
[ "$(cat "$w/result" 2>/dev/null)" = "$w/c.cmake" ] || bad "the result is not the committed file"
[ -z "$(find "$w" -name host-tools)" ] || bad "host tools were built"

echo "== a changed project, target list, prefix, exporter pin or body is refused"
cp "$w/fx/fx.xcodeproj/project.pbxproj" "$w/pbx"
printf ' ' >> "$w/fx/fx.xcodeproj/project.pbxproj"
refused "a one-byte change to project.pbxproj" "project-sha256" "$root" "$w/c.cmake" "App;Lib Thing" "APP;LIB__THING"
cp "$w/pbx" "$w/fx/fx.xcodeproj/project.pbxproj"
refused "the targets in another order" "the same targets in another order" "$root" "$w/c.cmake" "Lib Thing;App" "LIB__THING;APP"
refused "one target fewer" "target LIB__THING Lib Thing" "$root" "$w/c.cmake" "App" "APP"
refused "another prefix" "target LIB_THING Lib Thing" "$root" "$w/c.cmake" "App;Lib Thing" "APP;LIB_THING"
mkdir -p "$w/mod/components/mulle-xcode-to-cmake"
cp "$root/MavericksXcodeInputs.cmake" "$root/MavericksHostTools.cmake" "$w/mod/"
sed 's/^DIGEST=.*/DIGEST=0000000000000000000000000000000000000000/' "$root/components/mulle-xcode-to-cmake/version" \
  > "$w/mod/components/mulle-xcode-to-cmake/version"
refused "another exporter pin" "exporter 0000000000000000000000000000000000000000" "$w/mod" "$w/c.cmake" "App;Lib Thing" "APP;LIB__THING"
sed 's|^  .==.Shared]==])$|  '"$lb"'Sources]==])|' "$w/c.cmake" > "$w/edited.cmake"
cmp -s "$w/c.cmake" "$w/edited.cmake" && bad "the body edit changed nothing"
refused "a hand-edited body" "body-sha256" "$root" "$w/edited.cmake" "App;Lib Thing" "APP;LIB__THING"
sed '/^# end-of-header$/d' "$w/c.cmake" > "$w/noheader.cmake"
refused "a file with no header" "has no header" "$root" "$w/noheader.cmake" "App;Lib Thing" "APP;LIB__THING"
refused "a missing file" "does not exist" "$root" "$w/none.cmake" "App;Lib Thing" "APP;LIB__THING"
refused "regenerating with no compiler" "HOST_COMPILER must be an absolute path" "$root" "$w/c.cmake" "App;Lib Thing" \
  "APP;LIB__THING" -DMAVERICKS_REGENERATE_XCODE_EXPORT=ON

echo "== a body an export never writes is refused even under a matching header"
forge() { # $1 body file, $2 out: the body under the header this module would write for it
  "$SC" -DMODULE_DIR="$root" -DPROJECT="$w/fx/fx.xcodeproj" -DBODY="$1" -DOUT="$2" -P "$w/forge.cmake"
}
cat > "$w/forge.cmake" <<'CM'
list(APPEND CMAKE_MODULE_PATH "${MODULE_DIR}")
include(MavericksXcodeInputs)
set(A_TARGETS "App;Lib Thing")
set(A_PREFIXES "APP;LIB__THING")
file(READ "${BODY}" body)
_mxi_committed_header("${PROJECT}" "${body}" h)
file(WRITE "${OUT}" "${h}${body}")
CM
sed -n '/^# end-of-header$/,$p' "$w/c.cmake" | sed 1d > "$w/body"
forge "$w/body" "$w/same.cmake"
cmp -s "$w/same.cmake" "$w/c.cmake" || bad "the forged header differs from the committed one for the same body"
for c in "outside|  ${lb}../outside${rb}|not a plain relative path" "absolute|  ${lb}/etc/passwd${rb}|not a plain relative path" \
         "missing|  ${lb}Sources/nope.m${rb}|does not exist" "syntax|message(FATAL_ERROR boom)|does not have the shape" \
         "injection|  ${lb}x${rb} \${y}|does not have the shape" "product|set(APP_PRODUCT_RESOURCES|"; do
  name="${c%%|*}"; rest="${c#*|}"; line="${rest%%|*}"; want="${rest#*|}"
  { cat "$w/body"; printf '\n%s\n' "$line"; } > "$w/b.$name"
  [ "$name" = product ] && printf '  %sa/b.a%s)\n' "$lb" "$rb" >> "$w/b.$name" && want="not a plain product name"
  forge "$w/b.$name" "$w/f.$name.cmake"
  refused "a body with $name" "$want" "$root" "$w/f.$name.cmake" "App;Lib Thing" "APP;LIB__THING"
done
ln -s /etc "$w/fx/escape"
{ cat "$w/body"; printf '\nset(APP_X\n  %sescape/hosts%s)\n' "$lb" "$rb"; } > "$w/b.link"
forge "$w/b.link" "$w/f.link.cmake"
refused "a path through a symlink out of the project" "leads outside the project's directory" "$root" "$w/f.link.cmake" \
  "App;Lib Thing" "APP;LIB__THING"

[ "$fail" -eq 0 ] || exit 1
echo "xcode-export-committed-test: OK"
