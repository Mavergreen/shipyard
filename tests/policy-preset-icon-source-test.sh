#!/bin/sh
# platform: host-agnostic
# spec: scripts/check-preset-icon-source.sh -- the selected shipped preset config must have a tracked shared call on push and at least weekly.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/preset-icon-source.XXXXXX")
trap 'rm -rf "$w"' EXIT
r=$w/source
mkdir -p "$r/.github/workflows"
git -C "$r" init -q
printf "APT_REPO='deb https://vendor.invalid/apt stable main'\nAPT_KEY_URL=https://vendor.invalid/key.gpg\nAPT_PKGS=widget\nICON_URL=https://vendor.invalid/icon.png\nICON_GLOB=/usr/share/icons/vendor.png\n" > "$r/widget.conf"
cat > "$w/valid.yml" <<'YAML'
name: icons
on:
  push:
  schedule:
    - cron: '17 9 * * 1'
jobs:
  preset:
    uses: Mavergreen/shipyard/.github/workflows/preset-icons.yml@v1
    with:
      conf: widget.conf
YAML
commit() {
  git -C "$r" add .
  git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm fixture
}
check() {
  want=$1;case_name=$2;status=0;shift 2
  sh "$here/scripts/check-preset-icon-source.sh" "$r" widget.conf "$@" > "$w/out" 2>&1 || status=$?
  [ "$status" = "$want" ] || { printf 'FAIL: %s returned %s, expected %s\n' "$case_name" "$status" "$want";cat "$w/out";exit 1; }
}
cp "$w/valid.yml" "$r/.github/workflows/icons.yml"
git -C "$r" add widget.conf
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid commit -qm config
check 1 'an untracked caller'
commit
check 0 'push and weekly shared caller'
cp "$r/widget.conf" "$w/installed.conf"
printf 'APP_VERSION=1.0\n' >> "$w/installed.conf"
check 0 'packaged config with generated app version' "$w/installed.conf"
sed 's|/icon.png|/replacement.png|' "$r/widget.conf" > "$w/installed.conf"
check 1 'packaged config selects another icon source' "$w/installed.conf"
printf '\n# local change\n' >> "$r/widget.conf"
check 2 'unbound config bytes'
git -C "$r" checkout -q -- widget.conf

sed "s/17 9 \* \* 1/17 9 1 * */" "$w/valid.yml" > "$r/.github/workflows/icons.yml"
commit
check 1 'monthly-only schedule'
sed 's/conf: widget.conf/conf: other.conf/' "$w/valid.yml" > "$r/.github/workflows/icons.yml"
commit
check 1 'wrong selected conf'
awk '{print} /^  push:$/ {print "    paths-ignore: [widget.conf]"}' "$w/valid.yml" > "$r/.github/workflows/icons.yml"
commit
check 1 'the config change cannot trigger the caller'
awk '{print} /^  preset:$/ {print "    if: false"}' "$w/valid.yml" > "$r/.github/workflows/icons.yml"
commit
check 1 'a disabled shared call'
sh "$here/scripts/policy/workflow/model.sh" read "$here/.github/workflows/preset-icons.yml" --out "$w/reusable"
awk -F '\t' '
  $1=="scalar" && $2~/^[$]\/jobs\/icons\/steps\/[0-9]+\/run$/ {
    source_check=index($4,"check-preset-icon-source.sh ."); runtime_check=index($4,"check-preset-icons.sh --require-sources")
    if(source_check && runtime_check>source_check)bound++
  }
  END{exit bound!=1}
' "$w/reusable"
printf 'PASS: policy-preset-icon-source\n'
