#!/bin/sh
# platform: host-agnostic
#   usage: install-action-products-test.sh
#          install@v1's optional `products` input installs named products and their requires on every
#          runner, after shipyard on macOS, and `pins` holds their requires at chosen tags. Exit 0 clean,
#          1 on failure.
# spec: tests/install-products-test.sh
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
python3 - "$here/../.github/actions/install/action.yml" <<'PY'
import sys, yaml
a = yaml.safe_load(open(sys.argv[1]))
steps = a["runs"]["steps"]
bad = []
inp = (a.get("inputs") or {}).get("products")
if inp is None:
    bad.append("no `products` input")
else:
    if inp.get("required"):
        bad.append("`products` must be optional")
    if inp.get("default") != "":
        bad.append("`products` must default to the empty string")
def run(s): return s.get("run") or ""
prod = [s for s in steps if "install-products.sh" in run(s) and "inputs.products" in (s.get("if") or "")]
shipyard = [s for s in steps if "mavericks-shipyard-" in run(s)]
if len(prod) != 1:
    bad.append("expected exactly one products step (if: inputs.products) running install-products.sh, got %d" % len(prod))
if len(shipyard) != 1:
    bad.append("expected exactly one shipyard install step, got %d" % len(shipyard))
if prod and shipyard:
    m = prod[0]
    if steps.index(m) < steps.index(shipyard[0]):
        bad.append("products must install after shipyard")
    if "MAVERGREEN_INSTALLED" not in run(m) or "GITHUB_ENV" not in run(m):
        bad.append("the products step must export MAVERGREEN_INSTALLED via GITHUB_ENV")
    if "inputs.products" not in str(m.get("env")):
        bad.append("products must reach the script through env, not interpolated into the script")
    if "inputs.products" not in (m.get("if") or ""):
        bad.append("the products step must run only when products is non-empty")
    if "runner.os" in (m.get("if") or ""):
        bad.append("the products step must run on every runner, Linux included")
    # spec: scripts/install-products.sh --pin -- `pins` reaches the script through env, one --pin each
    if "inputs.pins" not in str(m.get("env")):
        bad.append("pins must reach the script through env, not interpolated into the script")
    if "--pin" not in run(m):
        bad.append("the products step must pass each pin as --pin")
pin = (a.get("inputs") or {}).get("pins")
if pin is None or pin.get("required") or pin.get("default") != "":
    bad.append("`pins` must be an optional input defaulting to the empty string")
if [s for s in steps if "needs a macOS runner" in run(s)]:
    bad.append("no step may refuse products on a non-macOS runner")
if bad:
    print("FAIL: install-action-products:\n  " + "\n  ".join(bad)); sys.exit(1)
print("PASS: install-action-products")
PY
