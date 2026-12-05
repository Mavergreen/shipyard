#!/bin/sh
# platform: host-agnostic
#   usage: install-action-linux-version-test.sh
#          Off macOS, install@v1 exports SHIPYARD_VERSION, resolved from the ref the caller pinned, so
#          build-base-component.sh can name the base's version where the action's checkout has no .git
#          and no installed config (ed25519's Linux packaging, 2026-10-27). A consumer whose ref names
#          no release is warned; shipyard's own ./.github/actions/install, whose checkout is the
#          workspace and whose ref is empty, is not. Runs the step itself, with a git that cannot reach
#          the network, and with install-shipyard-prefix.sh replaced by a stub that records its
#          arguments, so nothing is installed. With TMPDIR unset or empty it exports RUNNER_TEMP, else
#          /tmp, as TMPDIR. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/install-linux-version.XXXXXX")"; trap 'rm -rf "$w"' EXIT
mkdir -p "$w/bin"; printf '#!/bin/sh\nexit 128\n' > "$w/bin/git"; chmod +x "$w/bin/git"
cat > "$w/bin/install-stub" <<EOF
#!/bin/sh
printf '%s\n' "\$*" > "$w/stub-args"
prefix="$w/mg/shipyard"
mkdir -p "$w/mg/bin" "\$prefix/bin" "\$prefix/share/cmake/MavericksShipyard/scripts"
for tool in shipyard-cmake shipyard-ctest shipyard-cpack; do
  printf '#!/bin/sh\necho stub cmake\n' > "\$prefix/bin/\$tool"
  chmod +x "\$prefix/bin/\$tool"
  ln -sf "../shipyard/bin/\$tool" "$w/mg/bin/\$tool"
done
config="\$prefix/share/cmake/MavericksShipyard/MavericksShipyardConfig.cmake"
case "\${BROKEN_INSTALL:-}" in
  yes) rm -f "\$config" ;;
  *) printf '# fixture config\n' > "\$config" ;;
esac
echo "\$prefix"
EOF
python3 - "$root/.github/actions/install/action.yml" "$w/step" <<'PY'
import sys, yaml
steps = yaml.safe_load(open(sys.argv[1]))["runs"]["steps"]
off = [s for s in steps if "runner.os != 'macOS'" in (s.get("if") or "") and "inputs.products" not in (s.get("if") or "")]
if len(off) != 1:
    print("FAIL: install-action-linux-version: expected one release step off macOS, got %d" % len(off)); sys.exit(1)
open(sys.argv[2], "w").write(off[0].get("run") or "")
PY
bad=0
run() {  # $1 = github.action_ref  $2 = GITHUB_WORKSPACE
  sed -e "s|\${{ github.action_ref }}|$1|g" -e "s|sh \"\$root/scripts/install-shipyard-prefix\.sh\"|sh \"$w/bin/install-stub\"|" \
    "$w/step" > "$w/step.sh"
  grep -q install-stub "$w/step.sh" && ! grep -q install-shipyard-prefix "$w/step.sh" || { echo "FAIL: the off-macOS step no longer runs sh \"\$root/scripts/install-shipyard-prefix.sh\""; exit 1; }
  : > "$w/env"; : > "$w/path"; : > "$w/stub-args"
  env PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" GITHUB_ENV="$w/env" GITHUB_PATH="$w/path" \
    GITHUB_WORKSPACE="$2" bash "$w/step.sh" > "$w/out" 2>&1 \
    || { echo "FAIL: the off-macOS step failed (ref '$1'):"; sed 's/^/    | /' "$w/out"; bad=1; }
}
run v1.2.3 "$w/consumer"
grep -qx 'SHIPYARD_VERSION=1.2.3' "$w/env" || { echo "FAIL: an exact pin must export SHIPYARD_VERSION=1.2.3"; bad=1; }
[ "$(cat "$w/stub-args")" = "--version 1.2.3" ] || { echo "FAIL: an exact pin must install shipyard --version 1.2.3; got '$(cat "$w/stub-args")'"; bad=1; }
grep -qx "MavericksShipyard_DIR=$w/mg/shipyard/share/cmake/MavericksShipyard" "$w/env" || { echo "FAIL: MavericksShipyard_DIR must name the installed config's directory"; bad=1; }
grep -qx "SHIPYARD_SCRIPTS=$w/mg/shipyard/share/cmake/MavericksShipyard/scripts" "$w/env" || { echo "FAIL: SHIPYARD_SCRIPTS must name the installed scripts"; bad=1; }
grep -qx "$w/mg/bin" "$w/path" || { echo "FAIL: the installed launchers' directory must go on GITHUB_PATH"; bad=1; }
! grep -q '::warning::' "$w/out" || { echo "FAIL: an exact pin must not warn:"; sed 's/^/    | /' "$w/out"; bad=1; }
run main "$w/consumer"
grep -q "::warning::'main' names no shipyard release" "$w/out" \
  || { echo "FAIL: a consumer ref that names no release must warn:"; sed 's/^/    | /' "$w/out"; bad=1; }
run '' "$root"
! grep -q '::warning::' "$w/out" \
  || { echo "FAIL: shipyard's own ./.github/actions/install must not warn about its empty ref:"; sed 's/^/    | /' "$w/out"; bad=1; }
grep -q "^MavericksShipyard_DIR=" "$w/env" || { echo "FAIL: the local checkout must still export MavericksShipyard_DIR"; bad=1; }
[ -z "$(cat "$w/stub-args")" ] || { echo "FAIL: shipyard's own checkout names no release, so it must install with no --version; got '$(cat "$w/stub-args")'"; bad=1; }
tmprun() {  # $1 = what  $2 = the TMPDIR line wanted in GITHUB_ENV, or empty for none; the rest is env arguments
  _what="$1"; _want="$2"; shift 2
  : > "$w/env"
  (
    while [ "${1:-}" = -u ]; do unset "$2"; shift 2; done
    exec env "$@" PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" GITHUB_ENV="$w/env" GITHUB_PATH="$w/path" \
      GITHUB_WORKSPACE="$w/consumer" bash "$w/step.sh"
  ) > "$w/out" 2>&1 \
    || { echo "FAIL: $_what: the off-macOS step failed:"; sed 's/^/    | /' "$w/out"; bad=1; return 0; }
  _got="$(grep '^TMPDIR=' "$w/env" || :)"
  [ "$_got" = "$_want" ] || { echo "FAIL: $_what: GITHUB_ENV's TMPDIR line is '$_got', not '$_want'"; bad=1; }
}
tmprun "TMPDIR unset with RUNNER_TEMP set exports RUNNER_TEMP" "TMPDIR=$w/rt" -u TMPDIR RUNNER_TEMP="$w/rt"
tmprun "TMPDIR empty with RUNNER_TEMP set exports RUNNER_TEMP" "TMPDIR=$w/rt" TMPDIR= RUNNER_TEMP="$w/rt"
tmprun "TMPDIR and RUNNER_TEMP unset exports /tmp" "TMPDIR=/tmp" -u TMPDIR -u RUNNER_TEMP
tmprun "TMPDIR unset with RUNNER_TEMP empty exports /tmp" "TMPDIR=/tmp" -u TMPDIR RUNNER_TEMP=
tmprun "a set TMPDIR is left alone" "" TMPDIR="$w/mine" RUNNER_TEMP="$w/rt"
# spec: scripts/policy/shipyard-install-environment.sh -- macOS and Linux share launcher paths; macOS uses normal CMake discovery.
: > "$w/env"; : > "$w/path"
GITHUB_ENV="$w/env" GITHUB_PATH="$w/path" sh "$root/scripts/policy/shipyard-install-environment.sh" macos "$w/mg/shipyard" > "$w/out" ||
  { echo 'FAIL: the macOS environment writer refused a complete prefix'; bad=1; }
grep -qxF "SHIPYARD_SCRIPTS=$w/mg/shipyard/share/cmake/MavericksShipyard/scripts" "$w/env" &&
  grep -qxF "$w/mg/bin" "$w/path" && ! grep -q '^MavericksShipyard_DIR=' "$w/env" ||
  { echo 'FAIL: macOS must publish the shared scripts and launchers while leaving CMake discovery implicit'; bad=1; }

# spec: scripts/policy/shipyard-install-environment.sh -- a GUI can resolve the installed launcher without a login shell.
launcher=$(env -i PATH=/usr/bin:/bin /bin/sh "$root/scripts/policy/shipyard-install-environment.sh" \
  --launcher cmake "$w/mg/shipyard") ||
  { echo 'FAIL: absolute launcher discovery required a login environment'; bad=1; }
[ "$launcher" = "$w/mg/bin/shipyard-cmake" ] ||
  { echo "FAIL: launcher discovery returned '$launcher'"; bad=1; }
# spec: scripts/policy/shipyard-install-environment.sh -- a partial install may not publish environment values.
: > "$w/env"; : > "$w/path"
rc=0
env BROKEN_INSTALL=yes PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" \
  GITHUB_ENV="$w/env" GITHUB_PATH="$w/path" GITHUB_WORKSPACE="$root" \
  bash "$w/step.sh" > "$w/out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { echo "FAIL: a partial installation without its CMake config must fail"; bad=1; }
if grep -qE '^(MavericksShipyard_DIR|SHIPYARD_SCRIPTS)=' "$w/env" || [ -s "$w/path" ]; then
  echo "FAIL: the action published paths into a partial installation"
  bad=1
fi
[ "$bad" -eq 0 ] || exit 1
echo "PASS: install-action-linux-version"
