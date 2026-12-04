#!/bin/sh
# platform: host-agnostic
#   usage: msc-template-test.sh
#          scripts/templates/msc.sh is how a product's build scripts find shipyard with no registry:
#          $SHIPYARD_SCRIPTS when CI exported it, else asking shipyard-cmake where find_package
#          lands. The probe cases run the template unchanged through a fixture pair's launcher.
#          Exit 0 clean, 1 on failure, 77 with no cmake for the probe case.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
. "$here/lib/cmake_fixture.sh"
T="$root/scripts/templates/msc.sh"
[ -f "$T" ] || { echo "FAIL: no $T"; exit 1; }
# platform: macOS sets TMPDIR with a trailing slash, and cmake normalizes "//" away -- so an
#           unstripped TMPDIR makes the string comparison below fail on every real macOS session
#           while looking fine here with TMPDIR unset.
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/msc-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT

mkdir -p "$w/s"
got="$(env -i PATH=/usr/bin:/bin SHIPYARD_SCRIPTS="$w/s" sh -c ". '$T'; printf '%s' \"\$SHIPYARD\"")" \
  || { echo "FAIL: with SHIPYARD_SCRIPTS set, msc.sh must succeed"; exit 1; }
[ "$got" = "$w/s" ] || { echo "FAIL: SHIPYARD must be \$SHIPYARD_SCRIPTS; got '$got'"; exit 1; }

installed_cm=/usr/local/mavergreen/bin/shipyard-cmake
grep -qF "$installed_cm" "$T" || { echo "FAIL: msc.sh must fall back to $installed_cm when shipyard-cmake is off PATH (a launchd job, a non-login shell)"; exit 1; }
# platform: both cases run against a copy whose absolute fallback is rewritten, so neither depends on
#           whether this box has shipyard installed.
sed "s#$installed_cm#$w/nowhere/shipyard-cmake#g" "$T" > "$w/msc-nofallback.sh"
if msg="$(env -i PATH=/usr/bin:/bin sh -c ". '$w/msc-nofallback.sh'" 2>&1)"; then echo "FAIL: must fail with nothing to find"; exit 1; fi
printf '%s' "$msg" | grep -q 'install the shipyard pkg' || { echo "FAIL: message must say to install the pkg; got: $msg"; exit 1; }
got="$(env -i PATH=/usr/bin:/bin sh -c ". '$w/msc-nofallback.sh' >/dev/null 2>&1; printf '%s' \"\$SHIPYARD\"" || true)"
[ "$got" != "/scripts" ] || { echo "FAIL: a failed probe set SHIPYARD to the literal '/scripts'"; exit 1; }
[ -z "$got" ] || { echo "FAIL: a failed probe must leave SHIPYARD empty; got '$got'"; exit 1; }

real="$(command -v cmake 2>/dev/null)" || { echo "SKIP: no cmake for the probe case"; exit 77; }
# platform: the launcher resolves its prefix physically, and macOS's TMPDIR is under /var, a link to
#           /private/var, so the path compared below is the physical one.
w="$(cd -P "$w" && pwd)"
printf 'message("${CMAKE_VERSION}")\n' > "$w/v.cmake"
ver="$("$real" -P "$w/v.cmake" 2>&1)"
fx="$w/fx"; mkdir -p "$w/pbin"
# spec: tests/lib/cmake_fixture.sh -- the fixture is a pair <root>/{shipyard,cmake}, as installed.
copy_cmake_product "$real" "$fx/cmake"
# platform: keep this output. Redirected to /dev/null, a failure here kills the script under set -e
#           with nothing said, and CI reports a bare "exit 1" with no way to tell what broke.
"$real" -S "$root" -B "$w/sb" -DSHIPYARD_CMAKE_MIN="$ver" > "$w/configure.log" 2>&1 \
  || { echo "FAIL: could not configure shipyard for the fixture:"; sed 's/^/    | /' "$w/configure.log"; exit 1; }
"$real" --install "$w/sb" --prefix "$fx/shipyard" > "$w/install.log" 2>&1 \
  || { echo "FAIL: could not install shipyard into the fixture prefix:"; sed 's/^/    | /' "$w/install.log"; exit 1; }
ln -s "$fx/shipyard/bin/shipyard-cmake" "$w/pbin/shipyard-cmake"
got="$(env -i PATH="$w/pbin:/usr/bin:/bin" TMPDIR="${TMPDIR:-/tmp}" sh -c ". '$T'; printf '%s|%s' \"\$SHIPYARD\" \"\$SHIPYARD_SCRIPTS\"")" \
  || { echo "FAIL: the probe must find the fixture's shipyard"; exit 1; }
want="$fx/shipyard/share/cmake/MavericksShipyard/scripts"
[ "$got" = "$want|$want" ] || { echo "FAIL: probe gave '$got', want '$want|$want'"; exit 1; }

# spec: scripts/templates/msc.sh -- a plausible path from a failed configure is not complete discovery.
mkdir -p "$w/failed-probe/bin" "$w/failed-probe/site/scripts"
cat > "$w/failed-probe/bin/shipyard-cmake" <<EOF
#!/bin/sh
printf '%s\n' '-- SHIPYARD_DIR=$w/failed-probe/site'
exit 1
EOF
chmod +x "$w/failed-probe/bin/shipyard-cmake"
if msg="$(env -i PATH="$w/failed-probe/bin:/usr/bin:/bin" TMPDIR="${TMPDIR:-/tmp}" sh -c ". '$T'" 2>&1)"; then
  echo "FAIL: the failed probe path must not select a Shipyard installation"; exit 1
fi
printf '%s\n' "$msg" | grep -q 'cannot locate shipyard'

# spec: 2026-10-09 C5 "Developer override" -- a bare dev prefix moves the scripts with the modules.
"$real" --install "$w/sb" --prefix "$w/dev" > "$w/install-dev.log" 2>&1 \
  || { echo "FAIL: could not install the dev copy:"; sed 's/^/    | /' "$w/install-dev.log"; exit 1; }
got="$(env -i PATH="$w/pbin:/usr/bin:/bin" TMPDIR="${TMPDIR:-/tmp}" CMAKE_PREFIX_PATH="$w/dev" sh -c ". '$T'; printf '%s' \"\$SHIPYARD\"")" \
  || { echo "FAIL: the probe must find the dev copy under CMAKE_PREFIX_PATH"; exit 1; }
[ "$got" = "$w/dev/share/cmake/MavericksShipyard/scripts" ] || { echo "FAIL: under CMAKE_PREFIX_PATH the probe gave '$got', want the dev copy's scripts"; exit 1; }

mkdir -p "$w/fallback"; ln -s "$fx/shipyard/bin/shipyard-cmake" "$w/fallback/shipyard-cmake"
sed "s#$installed_cm#$w/fallback/shipyard-cmake#g" "$T" > "$w/msc-fallback.sh"
got="$(env -i PATH=/usr/bin:/bin TMPDIR="${TMPDIR:-/tmp}" sh -c ". '$w/msc-fallback.sh'; printf '%s' \"\$SHIPYARD\"")" \
  || { echo "FAIL: with shipyard-cmake off PATH (a launchd job, a non-login shell), msc.sh must fall back to the absolute $installed_cm"; exit 1; }
[ "$got" = "$want" ] || { echo "FAIL: the absolute fallback must find that shipyard's scripts; got '$got', want '$want'"; exit 1; }

echo "PASS: msc-template"
