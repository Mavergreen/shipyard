#!/bin/sh
# platform: host-agnostic
#   usage: install-action-version-test.sh
#          install@v1's optional `version` input installs exactly that shipyard release instead of the
#          ref's, so a workflow's later jobs can match its first job's shipyard when a release lands
#          mid-run. A malformed version fails. On macOS the shipyard pkg and the cmake pin are that
#          release's (the pin read from its tag's source through a stub gh); on Linux the prefix is laid
#          down by that tag's own install-shipyard-prefix.sh (cloned by a stub git). Either way
#          SHIPYARD_VERSION and the `version` output name it, and the products step runs the installed
#          scripts. A version equal to the ref's, or none, installs from the action's own checkout as
#          before. Every step runs with stubs; nothing is installed. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/install-action-version.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: install-action-version: $*"; bad=1; }
python3 - "$root/.github/actions/install/action.yml" "$w" <<'PY' || exit 1
import sys, yaml
a = yaml.safe_load(open(sys.argv[1])); w = sys.argv[2]
bad = []
i = (a.get("inputs") or {}).get("version")
if i is None or i.get("required") or i.get("default") != "":
    bad.append("`version` must be an optional input defaulting to ''")
o = (a.get("outputs") or {}).get("version") or {}
v = str(o.get("value", ""))
if "steps.mav-mac-version.outputs.version" not in v or "steps.mav-linux.outputs.version" not in v:
    bad.append("the `version` output must report the installed version on macOS and Linux")
steps = a["runs"]["steps"]
def run(s): return s.get("run") or ""
def iff(s): return s.get("if") or ""
pick = {
    "validate": [s for s in steps if iff(s) == "inputs.version != ''"],
    "macver": [s for s in steps if s.get("id") == "mav-mac-version"],
    "macpkg": [s for s in steps if "mavericks-shipyard-" in run(s)],
    "linux": [s for s in steps if "runner.os != 'macOS'" in iff(s) and "install-shipyard-prefix" in run(s)],
    "products": [s for s in steps if "install-products.sh" in run(s) and "inputs.products" in (s.get("if") or "")],
}
for k, v in pick.items():
    if len(v) != 1:
        bad.append("expected one %s step, got %d" % (k, len(v)))
    else:
        open("%s/%s.step" % (w, k), "w").write(run(v[0]))
if bad:
    print("FAIL: install-action-version:\n  " + "\n  ".join(bad)); sys.exit(1)
PY
mkdir -p "$w/bin"
cat > "$w/bin/git" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$w/git-args"
[ "\$1" = clone ] || exit 128
for d; do :; done
mkdir -p "\$d/scripts"; : > "\$d/scripts/install-shipyard-prefix.sh"
EOF
cat > "$w/bin/gh" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$w/gh-args"
printf '3.99.1-mavericks.7\n'
EOF
cat > "$w/bin/install-stub" <<EOF
#!/bin/sh
printf '%s\n' "\$*" > "$w/stub-args"
mkdir -p "$w/mg/bin"; printf '#!/bin/sh\necho stub cmake\n' > "$w/mg/bin/shipyard-cmake"; chmod +x "$w/mg/bin/shipyard-cmake"
echo "$w/mg/shipyard"
EOF
chmod +x "$w/bin/git" "$w/bin/gh" "$w/bin/install-stub"
step() {  # $1 = step  $2 = github.action_ref  $3 = INPUT_VERSION; the rest is env arguments
  _s="$1"; _ref="$2"; _iv="$3"; shift 3
  : > "$w/env"; : > "$w/path"; : > "$w/output"; : > "$w/stub-args"; : > "$w/git-args"; : > "$w/gh-args"
  rm -rf "$w/rt"; mkdir -p "$w/rt"
  env "$@" PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" GITHUB_ENV="$w/env" \
    GITHUB_PATH="$w/path" GITHUB_OUTPUT="$w/output" GITHUB_WORKSPACE="$w/consumer" RUNNER_TEMP="$w/rt" \
    INPUT_VERSION="$_iv" bash "$w/$_s.sh" > "$w/out" 2>&1
}
has() { grep -qxF "$2" "$w/$1"; }

for v in 1.0 v1.0.5 '1.0.5; true' 1.0.5.1 '1.0.5
2.0.0'; do
  cp "$w/validate.step" "$w/validate.sh"
  if step validate '' "$v"; then fail "version '$v' must be refused"
  elif ! grep -q '::error::' "$w/out"; then fail "refusing version '$v' must say ::error::"; fi
done
cp "$w/validate.step" "$w/validate.sh"
step validate '' 1.0.1059 || fail "version 1.0.1059 must be accepted: $(cat "$w/out")"

sed -e "s|\${{ github.action_ref }}|v1.0.1060|g" "$w/macver.step" > "$w/macver.sh"
step macver v1.0.1060 1.0.1059 || fail "macOS: the version step failed: $(cat "$w/out")"
has output version=1.0.1059 || fail "macOS: version 1.0.1059 must be the step's version output"
has output cmake=3.99.1-mavericks.7 || fail "macOS: the cmake pin must be v1.0.1059's own: $(cat "$w/output")"
grep -q 'contents/components/cmake/version?ref=v1.0.1059' "$w/gh-args" || fail "macOS: the cmake pin must be read at tag v1.0.1059"
step macver v1.0.1060 1.0.1060 || fail "macOS: the version step failed: $(cat "$w/out")"
has output version=1.0.1060 || fail "macOS: version equal to the ref's must install it"
has output "cmake=$(cat "$root/components/cmake/version")" || fail "macOS: version equal to the ref's must take the checkout's cmake pin"
[ ! -s "$w/gh-args" ] || fail "macOS: version equal to the ref's must not ask GitHub for the cmake pin"
step macver v1.0.1060 '' || fail "macOS: the version step failed: $(cat "$w/out")"
has output version=1.0.1060 || fail "macOS: no version must install the ref's"
sed -e "s|\${{ github.action_ref }}|main|g" "$w/macver.step" > "$w/macver.sh"
if step macver main ''; then fail "macOS: a ref naming no release must still fail with no version"; fi

cat > "$w/fetch-stub" <<EOF
#!/bin/sh
printf '%s\n' "\$*" > "$w/fetch-args"; echo "\$4/\$3"
EOF
sed -e "s|\${{ steps.mav-mac-version.outputs.version }}|1.0.1059|g" \
    -e "s|sh \"\$root/scripts/fetch-release-pkg.sh\"|sh \"$w/fetch-stub\"|" \
    -e "s|sudo installer|true|" -e "s|/usr/local/mavergreen|$w/mg|g" "$w/macpkg.step" > "$w/macpkg.sh"
if grep -q -e sudo -e /usr/local/mavergreen -e '\${{' "$w/macpkg.sh"; then
  fail "macOS: the shipyard pkg step could not be stubbed; not running it"
else
  mkdir -p "$w/mg/bin" "$w/mg/shipyard/share/cmake/MavericksShipyard/scripts"
  printf '#!/bin/sh\necho stub cmake\n' > "$w/mg/bin/shipyard-cmake"; chmod +x "$w/mg/bin/shipyard-cmake"
  step macpkg v1.0.1060 1.0.1059 || fail "macOS: the shipyard pkg step failed: $(cat "$w/out")"
  grep -q '^shipyard v1.0.1059 mavericks-shipyard-1.0.1059.pkg ' "$w/fetch-args" || fail "macOS: the pkg must be v1.0.1059's: $(cat "$w/fetch-args")"
  has env SHIPYARD_VERSION=1.0.1059 || fail "macOS: SHIPYARD_VERSION must name the installed 1.0.1059"
fi

sed -e "s|\${{ github.action_ref }}|v1.0.1060|g" \
    -e "s|sh \"\$src/scripts/install-shipyard-prefix.sh\"|sh \"$w/bin/install-stub\" \"\$src\"|" "$w/linux.step" > "$w/linux.sh"
grep -q install-stub "$w/linux.sh" || fail "Linux: the step no longer runs sh \"\$src/scripts/install-shipyard-prefix.sh\""
step linux v1.0.1060 1.0.1059 || fail "Linux: the step failed: $(cat "$w/out")"
grep -q -- '--branch v1.0.1059 https://github.com/Mavergreen/shipyard ' "$w/git-args" || fail "Linux: v1.0.1059's source must be fetched: $(cat "$w/git-args")"
[ "$(cat "$w/stub-args")" = "$w/rt/shipyard-src-1.0.1059 --version 1.0.1059" ] \
  || fail "Linux: v1.0.1059's own install-shipyard-prefix.sh must install it; got '$(cat "$w/stub-args")'"
has env SHIPYARD_VERSION=1.0.1059 || fail "Linux: SHIPYARD_VERSION must name the installed 1.0.1059"
has output version=1.0.1059 || fail "Linux: the version output must name the installed 1.0.1059"
has env "SHIPYARD_SCRIPTS=$w/mg/shipyard/share/cmake/MavericksShipyard/scripts" || fail "Linux: SHIPYARD_SCRIPTS must name the installed scripts"
has env "MavericksShipyard_DIR=$w/mg/shipyard/share/cmake/MavericksShipyard" || fail "Linux: MavericksShipyard_DIR must name the installed config"
has path "$w/mg/bin" || fail "Linux: the installed launchers must go on PATH"
for iv in 1.0.1060 ''; do
  step linux v1.0.1060 "$iv" || fail "Linux: the step failed (version '$iv'): $(cat "$w/out")"
  [ ! -s "$w/git-args" ] || fail "Linux: version '$iv' must not fetch another release's source"
  [ "$(cat "$w/stub-args")" = "$root --version 1.0.1060" ] || fail "Linux: version '$iv' must install from the checkout; got '$(cat "$w/stub-args")'"
  has env SHIPYARD_VERSION=1.0.1060 || fail "Linux: version '$iv' must export SHIPYARD_VERSION=1.0.1060"
  has output version=1.0.1060 || fail "Linux: version '$iv' must output version=1.0.1060"
done

sed -e "s|sh \"\$s/install-products.sh\"|printf '%s\\\\n' \"\$s\" > \"$w/products-from\"; :|" "$w/products.step" > "$w/products.sh"
if ! grep -q products-from "$w/products.sh"; then
  fail "products: the step no longer runs sh \"\$s/install-products.sh\""
else
  step products v1.0.1060 1.0.1059 PRODUCTS=x@1 SHIPYARD_SCRIPTS="$w/installed/scripts" || fail "products: the step failed: $(cat "$w/out")"
  has products-from "$w/installed/scripts" || fail "products: with version set they must install through the installed SHIPYARD_SCRIPTS"
  step products v1.0.1060 '' PRODUCTS=x@1 SHIPYARD_SCRIPTS="$w/installed/scripts" || fail "products: the step failed: $(cat "$w/out")"
  has products-from "$root/scripts" || fail "products: with no version they install through the checkout's scripts as before"
fi
[ "$bad" -eq 0 ] || exit 1
echo "PASS: install-action-version"
