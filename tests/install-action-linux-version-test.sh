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
printf '#!/bin/sh\necho own "$*" >> "%s/order"\n' "$w" > "$w/bin/own-stub"
cat > "$w/bin/install-stub" <<EOF
#!/bin/sh
printf '%s\n' "\$*" > "$w/stub-args"
echo install >> "$w/order"
mkdir -p "$w/mg/bin"; printf '#!/bin/sh\necho stub cmake\n' > "$w/mg/bin/shipyard-cmake"; chmod +x "$w/mg/bin/shipyard-cmake"
echo "$w/mg/shipyard"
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
  sed -e "s|\${{ github.action_ref }}|$1|g" -e "s|sh \"\$src/scripts/install-shipyard-prefix.sh\"|sh \"$w/bin/install-stub\"|" \
    -e "s|sh \"\$root/scripts/own-mavergreen-prefix.sh\"|sh \"$w/bin/own-stub\"|" "$w/step" > "$w/step.sh"
  grep -q own-stub "$w/step.sh" || { echo "FAIL: the off-macOS step no longer runs sh \"\$root/scripts/own-mavergreen-prefix.sh\""; exit 1; }
  grep -q install-stub "$w/step.sh" && ! grep -q 'sh "$src/scripts/install-shipyard-prefix.sh"' "$w/step.sh" || { echo "FAIL: the off-macOS step no longer runs sh \"\$src/scripts/install-shipyard-prefix.sh\""; exit 1; }
  : > "$w/env"; : > "$w/path"; : > "$w/stub-args"; : > "$w/order"
  env PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" GITHUB_ENV="$w/env" GITHUB_PATH="$w/path" GITHUB_OUTPUT="$w/output" INPUT_VERSION= \
    GITHUB_WORKSPACE="$2" bash "$w/step.sh" > "$w/out" 2>&1 \
    || { echo "FAIL: the off-macOS step failed (ref '$1'):"; sed 's/^/    | /' "$w/out"; bad=1; }
}
run v1.2.3 "$w/consumer"
[ "$(cat "$w/order")" = "$(printf 'own \ninstall')" ] \
  || { echo "FAIL: the off-macOS step must hand the prefix to the runner user, with no arguments, before it installs shipyard into it; ran: $(cat "$w/order")"; bad=1; }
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
  env "$@" PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" GITHUB_ENV="$w/env" GITHUB_PATH="$w/path" GITHUB_OUTPUT="$w/output" INPUT_VERSION= \
    GITHUB_WORKSPACE="$w/consumer" bash "$w/step.sh" > "$w/out" 2>&1 \
    || { echo "FAIL: $_what: the off-macOS step failed:"; sed 's/^/    | /' "$w/out"; bad=1; return 0; }
  _got="$(grep '^TMPDIR=' "$w/env" || :)"
  [ "$_got" = "$_want" ] || { echo "FAIL: $_what: GITHUB_ENV's TMPDIR line is '$_got', not '$_want'"; bad=1; }
}
tmprun "TMPDIR unset with RUNNER_TEMP set exports RUNNER_TEMP" "TMPDIR=$w/rt" -u TMPDIR RUNNER_TEMP="$w/rt"
tmprun "TMPDIR empty with RUNNER_TEMP set exports RUNNER_TEMP" "TMPDIR=$w/rt" TMPDIR= RUNNER_TEMP="$w/rt"
tmprun "TMPDIR and RUNNER_TEMP unset exports /tmp" "TMPDIR=/tmp" -u TMPDIR -u RUNNER_TEMP
tmprun "TMPDIR unset with RUNNER_TEMP empty exports /tmp" "TMPDIR=/tmp" -u TMPDIR RUNNER_TEMP=
tmprun "a set TMPDIR is left alone" "" TMPDIR="$w/mine" RUNNER_TEMP="$w/rt"
[ "$bad" -eq 0 ] || exit 1
echo "PASS: install-action-linux-version"
