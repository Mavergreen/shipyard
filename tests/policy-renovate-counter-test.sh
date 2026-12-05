#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/pin-suffix-compared.md -- bind the actual capture and comparison component to the same suffix bytes.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-counter.XXXXXX")"
trap 'rm -rf "$w"' EXIT
root="$w/product"
mkdir -p "$root/.github" "$root/components/tool"
git -C "$root" init -q
config="$root/.github/renovate.json"
pin="$root/components/tool/version"
R="${SHIPYARD_TEST_SCRIPTS:-$here/scripts}/policy/renovate-counter.sh"
normal_path=$PATH
write_config() {
  printf '{"customManagers":[{"customType":"regex","managerFilePatterns":["components/**/version"],"matchStrings":["(?:^|\\\\n)PIN=(?<currentValue>[^\\\\r\\\\n]+)"],"depNameTemplate":"Mavergreen/tool"%s}]}\n' "$1" > "$config"
}
check() {
  want=$1
  expected=$2
  git -C "$root" add -A
  status=0
  sh "$R" "$root" > "$w/out" 2>&1 || status=$?
  [ "$status" = "$want" ] && grep -F "$expected" "$w/out" >/dev/null ||
    { printf 'FAIL: counter status=%s, expected %s and %s\n' "$status" "$want" "$expected" >&2; cat "$w/out" >&2; exit 1; }
}
printf 'unrelated=7.8.9-mavericks.3\nPIN=1.2.3-mavericks.3\n' > "$pin"
write_config ''
check 1 'Mavergreen/tool'
write_config ',"versioningTemplate":"regex:^(?<major>[0-9]+)\\.(?<minor>[0-9]+)\\.(?<patch>[0-9]+)-mavericks\\.(?<build>[0-9]+)$"'
check 0 'compares the captured suffix'
write_config ',"versioningTemplate":"regex:^(?<major>[0-9]+)\\.(?<minor>[0-9]+)\\.(?<patch>[0-9]+)-mavericks\\.[0-9]+$"'
check 1 'comparison capture'
write_config ',"versioningTemplate":"regex:^(?<major>[0-9]+)\\.(?<minor>[0-9]+)\\.(?<patch>[0-9]+)-mavericks\\.(?<prerelease>[0-9]+)$"'
check 1 'comparison capture'
write_config ',"versioningTemplate":"regex:^(?<major>[0-9]+)\\.[0-9]+\\.[0-9]+-mavericks\\.(?<revision>[0-9]+)$"'
check 1 'comparison capture'
write_config ',"versioningTemplate":"regex:^(?<major>[0-9]+)\\.[0-9]+\\.(?<build>[0-9]+)-mavericks\\.(?<revision>[0-9]+)$"'
check 0 'compares the captured suffix'
write_config ',"versioningTemplate":"regex:^[0-9.]+-mavericks\\.(?<build>[0-9]+)$"'
check 1 'comparison capture'
write_config ',"versioningTemplate":"regex:^(?<major>x[0-9]+)\\.[0-9]+\\.[0-9]+-mavericks\\.(?<build>[0-9]+)$"'
printf 'PIN=x1.2.3-mavericks.3\n' > "$pin"
check 1 'comparison capture'
printf 'PIN=1.2.3-mavericks.3\n' > "$pin"
write_config ',"versioningTemplate":"regex:^(?<major>[0-9]+)\\.(?<minor>[0-9]+)\\.(?<patch>[0-9]+)-mavericks\\.(?<build>[0-9]+)$","matchStringsStrategy":"combination"'
check 2 'unsupported matchStringsStrategy'
mkdir "$root/components/untracked"
printf 'components/untracked/version\n' >> "$root/.git/info/exclude"
printf 'PIN=1.2.3-mavericks.4\n' > "$root/components/untracked/version"
printf 'UNRELATED=1.2.3-mavericks.4\nPIN=1.2.3\n' > "$pin"
write_config ''
check 0 'no captured Mavericks release counters'
printf 'NO_MATCH=1.2.3-mavericks.4\n' > "$pin"
check 0 'no captured Mavericks release counters'
mkdir "$w/no-compiler"
printf '#!/bin/sh\nexit 127\n' > "$w/no-compiler/go"
chmod +x "$w/no-compiler/go"
PATH="$w/no-compiler:$normal_path"
check 2 'could not build the native RE2 reader offline'
printf '{"customManagers":[]}\n' > "$config"
check 0 'no declared regex managers'
printf 'PASS: policy-renovate-counter\n'
