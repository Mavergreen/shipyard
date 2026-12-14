#!/bin/sh
# platform: host-agnostic
#   usage: install-action-run-version-test.sh
#          install@v1 with no `version` installs the shipyard release published by the run's
#          created_at, so a release mid-run cannot split a run: the mav-run-version step resolves it
#          for a moving ref, skips an exact pin, and warns and installs the ref's when GitHub cannot
#          say; every install step takes that version when `version` is empty. Stubbed gh; nothing
#          is installed. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/install-action-run-version.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: install-action-run-version: $*"; bad=1; }
python3 - "$root/.github/actions/install/action.yml" "$w" <<'PY' || exit 1
import sys, yaml
a = yaml.safe_load(open(sys.argv[1])); w = sys.argv[2]
steps = a["runs"]["steps"]; bad = []
ids = [s.get("id") for s in steps]
rv = [s for s in steps if s.get("id") == "mav-run-version"]
if len(rv) != 1:
    bad.append("expected one mav-run-version step")
else:
    if rv[0].get("if") != "inputs.version == ''":
        bad.append("mav-run-version must run only when `version` is empty")
    if "github.token" not in str((rv[0].get("env") or {}).get("GH_TOKEN", "")):
        bad.append("mav-run-version needs GH_TOKEN to ask GitHub")
    open(w + "/rv.step", "w").write(rv[0]["run"])
    want = "${{ inputs.version || steps.mav-run-version.outputs.version }}"
    for sid, pred in (("mav-mac-version", lambda s: s.get("id") == "mav-mac-version"),
                      ("mav-linux", lambda s: s.get("id") == "mav-linux"),
                      ("products", lambda s: "install-products.sh" in (s.get("run") or "") and "inputs.products" in (s.get("if") or ""))):
        m = [s for s in steps if pred(s)]
        if len(m) != 1 or (m[0].get("env") or {}).get("INPUT_VERSION") != want:
            bad.append("%s must take INPUT_VERSION from %s" % (sid, want))
        elif steps.index(m[0]) < steps.index(rv[0]):
            bad.append("%s must come after mav-run-version" % sid)
if bad:
    print("FAIL: install-action-run-version:\n  " + "\n  ".join(bad)); sys.exit(1)
PY
mkdir -p "$w/bin"
cat > "$w/bin/gh" <<STUB
#!/bin/sh
printf '%s\n' "\$*" >> "$w/gh-args"
[ -f "$w/gh-fails" ] && exit 1
case "\$2" in
  repos/o/r/actions/runs/7) echo 2026-12-13T10:00:00Z ;;
  repos/Mavergreen/shipyard/releases*) printf 'v1.0.1090 2026-12-13T10:05:00Z\nv1.0.1089 2026-12-12T08:00:00Z\n' ;;
esac
STUB
chmod +x "$w/bin/gh"
step() {  # $1 = github.action_ref
  : > "$w/output"; : > "$w/gh-args"; rm -rf "$w/rt"; mkdir -p "$w/rt"
  sed -e "s|\${{ github.action_ref }}|$1|g" "$w/rv.step" > "$w/rv.sh"
  env PATH="$w/bin:$PATH" GITHUB_ACTION_PATH="$root/.github/actions/install" GITHUB_OUTPUT="$w/output" \
    RUNNER_TEMP="$w/rt" GITHUB_REPOSITORY=o/r GITHUB_RUN_ID=7 bash "$w/rv.sh" > "$w/out" 2>&1
}
step v1 || fail "the step failed: $(cat "$w/out")"
grep -qxF version=1.0.1089 "$w/output" || fail "@v1 must install the release published before the run, 1.0.1089: $(cat "$w/output")"
step v1.0.1090 || fail "the step failed on an exact pin: $(cat "$w/out")"
[ ! -s "$w/output" ] && [ ! -s "$w/gh-args" ] || fail "an exact pin already is the version: no lookup, no output"
step '' || fail "the step failed with no ref: $(cat "$w/out")"
[ ! -s "$w/output" ] || fail "a checkout naming no moving ref resolves nothing"
: > "$w/gh-fails"
step v1 || fail "a failed lookup must not fail the job: $(cat "$w/out")"
grep -q '^::warning::cannot tell which shipyard this run started with (resolve-run-version: cannot read run 7 of o/r' "$w/out" \
  || fail "a failed lookup must warn and say why: $(cat "$w/out")"
[ ! -s "$w/output" ] || fail "a failed lookup leaves the ref's version to install"
[ "$bad" -eq 0 ] || exit 1
echo "PASS: install-action-run-version"
