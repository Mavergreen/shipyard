#!/bin/sh
# platform: host-agnostic
# spec: scripts/test-plan.sh -- a configured command path is not its executable identity, and reading that identity must not execute the command.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/ctest-command-binding.XXXXXX");trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
printf '# configured source\n' > "$w/product/CMakeLists.txt"
printf 'input fixture\n' > "$w/product/input"
printf 'ctest:0:actual-command\tactual compiled command behavior\tportable-files\tfixture:input\tCMakeLists.txt\t-\n' > "$w/product/test-plan.tsv"
git -C "$w/product" add .
printf '#!/bin/sh\nprintf ran > "%s"\nexit 0\n' "$w/command-ran" > "$w/probe"
chmod +x "$w/probe"
printf '{"kind":"ctestInfo","version":{"major":1,"minor":0},"tests":[{"name":"actual-command","command":["%s"]}]}\n' "$w/probe" > "$w/ctest.json"
sh "$here/scripts/policy/snapshot.sh" --root "$w/product" --out "$w/source"
plan() { sh "$here/scripts/test-plan.sh" --root "$w/product" --snapshot "$w/source" --tier checkout --host Linux/x86_64 --ctest-json "$w/ctest.json" --out "$w/$1.plan"; }
identity() { awk -F '\t' -v key="$2" '$1=="identity" && $2==key {print $3}' "$w/$1.plan"; }
plan before
before=$(identity before ctest-executables-sha256)
[ "${#before}" = 64 ] || { echo 'FAIL: configured executable bytes are not bound to the plan';exit 1; }
[ ! -e "$w/command-ran" ] || { echo 'FAIL: planning executed configured command';exit 1; }
printf '#!/bin/sh\nprintf ran > "%s"\nexit 1\n' "$w/command-ran" > "$w/probe"
plan changed
[ "$before" != "$(identity changed ctest-executables-sha256)" ] || { echo 'FAIL: changed configured executable retained old plan identity';exit 1; }
[ "$(identity before ctest-json-sha256)" = "$(identity changed ctest-json-sha256)" ] && [ "$(identity before source-snapshot-sha256)" = "$(identity changed source-snapshot-sha256)" ] || { echo 'FAIL: command binding depended on changing source or configuration';exit 1; }
[ ! -e "$w/command-ran" ] || { echo 'FAIL: planning ran changed configured command';exit 1; }
# spec: scripts/test-plan.sh -- An interpreter's script is executable input too, even outside the source tree.
printf '#!/bin/sh\nprintf script-ran > "%s"\nexit 0\n' "$w/script-ran" > "$w/script.sh"
printf '{"kind":"ctestInfo","version":{"major":1,"minor":0},"tests":[{"name":"actual-command","command":["/bin/sh","%s"]}]}\n' "$w/script.sh" > "$w/ctest.json"
plan script-before
printf '#!/bin/sh\nprintf script-ran > "%s"\nexit 1\n' "$w/script-ran" > "$w/script.sh"
plan script-changed
[ "$(identity script-before ctest-executables-sha256)" != "$(identity script-changed ctest-executables-sha256)" ] || { echo 'FAIL: changed configured shell script retained old executable identity';exit 1; }
[ ! -e "$w/script-ran" ] || { echo 'FAIL: planning executed configured script';exit 1; }
printf 'PASS: test-plan-ctest-command\n'
