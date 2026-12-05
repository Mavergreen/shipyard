#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/rules/shell.sh -- inspect Python 3 in actual guest input, not unrelated CI steps.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/native-guest-python.XXXXXX"); trap 'rm -rf "$w"' EXIT
policy_fixture "$w/product"
r=$w/product
mkdir -p "$r/.github/workflows"
cat > "$r/.github/workflows/guest.yml" <<'YAML'
name: CI
on: workflow_dispatch
jobs:
  hosted:
    runs-on: ubuntu-latest
    steps:
      - run: python3 -V
      - uses: vendor/other-action@v1
        with:
          run: python3 -V
  guest:
    runs-on: ubuntu-latest
    steps:
      - uses: Mavergreen/mavericks-vm@v1
        with:
          prepare: |
            # python3 is unavailable
            printf '%s\n' 'python3'
          run: |
            command -v python3 || :
            python -V
YAML
fixture="$r/.github/workflows/guest.yml"
cp "$fixture" "$w/clean"
run() {
  outcome=$1
  git -C "$r" add -A
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/input.next"
  mv "$w/input.next" "$w/input"
  sh "$here/scripts/policy/rules/shell.sh" no-python-native --root "$r" --snapshot "$w/input" --kind product > "$w/records"
  sh "$here/scripts/policy/format.sh" validate "$w/records"
  awk -F '\t' -v want="$outcome" '
    $1=="result" && $2=="no-python-native" && $3==want {n++}
    END {exit n!=1}
  ' "$w/records"
}
run pass
cat >> "$fixture" <<'YAML'
      - shell: mavericks
        run: result=$(env LANG=C /opt/bin/python3.12 -V)
YAML
run fail
grep -qF '.github/workflows/guest.yml' "$w/records"
grep -qF 'python3.12' "$w/records"
cp "$w/clean" "$fixture"
sed 's/python -V/exec python3 -V/' "$w/clean" > "$fixture"
run fail
grep -qF 'python3' "$w/records"
mkdir -p "$r/build" "$r/tools"
printf '%s\n' '#!/bin/sh' 'sh ./tools/shared.sh' > "$r/build/guest.sh"
printf '%s\n' '#!/bin/sh' 'printf hello' > "$r/tools/shared.sh"
printf '%s\n' '#!/bin/sh' 'python3 -V' > "$r/tools/hosted.sh"
sed 's/python -V/sh "build\/guest.sh"/' "$w/clean" > "$fixture"
run pass
printf '%s\n' 'exec /usr/bin/env python3.12 -V' >> "$r/tools/shared.sh"
run fail
grep -qF 'tools/shared.sh' "$w/records"
grep -qF 'python3.12' "$w/records"
printf '%s\n' '#!/bin/sh' 'sh ./build/guest.sh' > "$r/tools/shared.sh"
run pass
printf '%s\n' '#!/bin/sh' 'sh ./tools/missing.sh' > "$r/tools/shared.sh"
run blocked
grep -qF 'tools/missing.sh' "$w/records"
printf '%s\n' '#!/bin/sh' 'cd /tmp' 'sh ./build/guest.sh' > "$r/tools/shared.sh"
run blocked
grep -qF 'shell working directory' "$w/records"
printf '%s\n' '#!/bin/sh' 'sh -ec "python3 -V"' > "$r/tools/shared.sh"
run blocked
grep -qF 'dynamic shell execution near line 2' "$w/records"
printf '%s\n' '#!/bin/sh' 'sh "$GUEST_SCRIPT"' > "$r/tools/shared.sh"
run blocked
grep -qF 'dynamic shell execution near line 2' "$w/records"
printf '%s\n' '#!/bin/sh' 'eval "$GUEST_COMMAND"' > "$r/tools/shared.sh"
run blocked
grep -qF 'dynamic shell execution near line 2' "$w/records"
sed 's/python -V/.\/tools\/native-probe/' "$w/clean" > "$fixture"
printf '%s\n' '#!/usr/bin/env python3' 'print("probe")' > "$r/tools/native-probe"
chmod 755 "$r/tools/native-probe"
run fail
grep -qF 'guest script shebang invokes Python 3' "$w/records"
printf '%s\n' '#!/usr/bin/env -S python3.12 -V' > "$r/tools/native-probe"
run fail
grep -qF 'guest script shebang invokes Python 3' "$w/records"
printf '%s\n' '#!/bin/sh' '/usr/bin/env python3.12 -V' > "$r/tools/native-probe"
run fail
grep -qF 'tools/native-probe' "$w/records"
printf '%s\n' '#!/bin/sh' 'printf probe' > "$r/tools/native-probe"
run pass
printf '%s\n' '#!/usr/bin/env perl' 'print("probe")' > "$r/tools/native-probe"
run blocked
grep -qF 'unverified native executable interpreter' "$w/records"
rm "$r/tools/native-probe"
run blocked
grep -qF 'tools/native-probe' "$w/records"
printf 'PASS: policy-native-guest-python\n'
