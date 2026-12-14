#!/bin/sh
# platform: host-agnostic
#   usage: install-action-cmake-closure-test.sh
#          On macOS install@v1 installs the cmake product with everything it requires (openssl35 and
#          ca-certs, once cmake links them), through install-products.sh at the pinned cmake release,
#          before shipyard, honouring the consumer's `pins`; never a lone pkg handed to installer.
#          Exit 0 clean, 1 on failure.
# spec: tests/install-products-test.sh
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
python3 - "$here/../.github/actions/install/action.yml" <<'PY'
import sys, yaml
a = yaml.safe_load(open(sys.argv[1]))
steps = a["runs"]["steps"]
bad = []
def run(s): return s.get("run") or ""
cm = [s for s in steps if "cmake@" in run(s)]
shipyard = [s for s in steps if "mavericks-shipyard-" in run(s)]
if len(cm) != 1:
    bad.append("expected exactly one step installing cmake@<pin>, got %d" % len(cm))
else:
    c = cm[0]
    if "install-products.sh" not in run(c):
        bad.append("cmake must install through install-products.sh, so its requires install first")
    if "steps.mav-mac-version.outputs.cmake" not in run(c) + str(c.get("env")):
        bad.append("cmake must install at the pin the installed shipyard carries")
    if "runner.os == 'macOS'" not in (c.get("if") or ""):
        bad.append("the cmake step runs on macOS only")
    if "inputs.pins" not in str(c.get("env")) or "--pin" not in run(c):
        bad.append("the consumer's pins must hold cmake's requires, passed as --pin through env")
    if shipyard and steps.index(c) > steps.index(shipyard[0]):
        bad.append("cmake must install before shipyard, whose pkg refuses to install without it")
if [s for s in steps if "fetch-release-pkg.sh\" cmake" in run(s) or "fetch-release-pkg.sh cmake" in run(s)]:
    bad.append("no step may install the cmake pkg alone: its requires would be missing")
if bad:
    print("FAIL: install-action-cmake-closure:\n  " + "\n  ".join(bad)); sys.exit(1)
print("PASS: install-action-cmake-closure")
PY
