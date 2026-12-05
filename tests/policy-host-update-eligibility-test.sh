#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/host-update-eligibility.sh -- verify the proposed same-host release against its exact public digests.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
checks=$here/scripts/policy
w=$(mktemp -d "${TMPDIR:-/tmp}/host-update-eligibility-fixture.XXXXXX")
trap 'rm -rf "$w"' EXIT
repo=https://github.com/Mavergreen/shipyard
api=https://api.github.com/repos/Mavergreen/shipyard
tag=v1.0.1234
revision=1111222233334444555566667777888899990000
pkg=mavericks-shipyard-1.0.1234.pkg
tar=shipyard-$tag-linux-x86_64.tar.gz
digest() { sum=$(shasum -a 256 < "$1"); printf '%s\n' "${sum%% *}"; }
for asset in "$pkg" "$tar"; do printf 'published fixture: %s\n' "$asset" > "$w/$asset"; done
printf '%s  %s\n' "$(digest "$w/$pkg")" "$pkg" "$(digest "$w/$tar")" "$tar" > "$w/SHA256SUMS"
release() {
  cat > "$w/release.json" <<JSON
{"id":307,"tag_name":"$tag","draft":false,"prerelease":$1,"published_at":"2026-12-01T00:00:00Z","url":"$api/releases/307","html_url":"$repo/releases/tag/$tag","target_commitish":"$revision","assets":[
{"name":"SHA256SUMS","state":"uploaded","browser_download_url":"$repo/releases/download/$tag/SHA256SUMS","digest":"sha256:$(digest "$w/SHA256SUMS")"},
{"name":"$pkg","state":"uploaded","browser_download_url":"$repo/releases/download/$tag/$pkg","digest":"sha256:$(digest "$w/$pkg")"},
{"name":"$tar","state":"uploaded","browser_download_url":"$repo/releases/download/$tag/$tar","digest":"sha256:$(digest "$w/$tar")"}]}
JSON
}
release false
printf '{"ref":"refs/tags/%s","url":"%s/git/refs/tags/%s","object":{"sha":"%s","type":"commit","url":"%s/git/commits/%s"}}\n' \
  "$tag" "$api" "$tag" "$revision" "$api" "$revision" > "$w/ref.json"
proposal() {
  printf 'schema\tshipyard-policy/v1\nidentity\tsession-role\t%s\nidentity\tsession-host\t%s\nidentity\tinstall-host\t%s\n' "$1" "$2" "$3"
  printf 'identity\toperating-system\t%s\nidentity\thost-arch\t%s\nidentity\trelease-tag\t%s\nidentity\trelease-revision\t%s\nend\t7\n' "$4" "$5" "$tag" "$revision"
}
run() {
  status=0
  sh "$checks/host-update-eligibility.sh" "$2" "$w/proposal" "$w" > "$w/report" 2> "$w/err" || status=$?
  if [ "$status" != "$1" ]; then
    cat "$w/report" "$w/err" >&2
    printf 'FAIL: expected host update exit %s, got %s\n' "$1" "$status" >&2
    exit 1
  fi
  sh "$checks/format.sh" validate "$w/report"
}
proposal controller example.example example.example Darwin arm64 > "$w/proposal"
run 0 review
grep -Fxq "$(printf 'identity\tinstallation-method\tnoninteractive-macos-installer')" "$w/report"
grep -Fxq "$(printf 'identity\texecution-authority\tnone')" "$w/report"
proposal controller example.example example.example Linux x86_64 > "$w/proposal"
run 0 review
grep -Fxq "$(printf 'identity\tinstallation-method\tlinux-release-archive')" "$w/report"
run 1 local
proposal subagent example.example example.example Darwin arm64 > "$w/proposal"
run 1 review
proposal controller initiating.example different.example Linux x86_64 > "$w/proposal"
run 1 review
proposal controller example.example example.example Linux arm64 > "$w/proposal"
run 2 review
proposal controller example.example example.example Darwin x86_64 > "$w/proposal"
release true
run 2 review
release false
printf 'modified payload\n' >> "$w/$pkg"
run 2 review
printf 'PASS: policy-host-update-eligibility\n'
