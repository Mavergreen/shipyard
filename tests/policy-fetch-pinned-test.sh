#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/fetch-pinned.md -- the checkout gate classifies actual fetch operands and supports a scoped review reason.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$here/tests/lib/policy_fixture.sh"
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-fetch-pinned.XXXXXX");trap 'rm -rf "$w"' EXIT
r=$w/product
policy_fixture "$r"
mkdir -p "$r/build" "$r/.github/workflows" "$r/docker"
recipe=$r/build/deps.sh
workflow=$r/.github/workflows/ci.yml
cmake=$r/build/Setup.cmake
dockerfile=$r/docker/Dockerfile
cat > "$w/valid" <<'SCRIPT'
#!/bin/sh
# platform: host-agnostic
printf '%s\n' 'example: gh release download -R example/product --pattern "*.pkg"'
feed=https://github.com/example/product/releases/latest
printf '%s\n' "$feed"
gh release view --json tagName
gh release download -R example/product v1.2.3 --pattern '*.pkg'
gh release download --repo example/product "$(cat components/tool/version)" --pattern '*.pkg'
gh api -q 'repos/example/product/releases/latest' repos/example/product/releases/tags/v1.2.3
curl --header 'Referer: https://github.com/example/product/releases/latest' 'https://example.test/tool.tgz?example=/releases/latest'
docker run alpine:3.20 printf '%s\n' docs:latest
SCRIPT
cat > "$w/workflow" <<'YAML'
on: workflow_dispatch
jobs:
  build:
    name: "An example labels image: alpine:latest in prose"
    runs-on: ubuntu-latest
    container: alpine:3.20
    steps:
      - run: printf '%s\n' 'uvx some-helper@latest'
YAML
printf 'message("Example: curl https://example.test/releases/latest")\n' > "$cmake"
printf 'FROM --platform=linux/amd64 alpine:3.20 AS builder\n' > "$dockerfile"
cp "$w/valid" "$recipe"
cp "$w/workflow" "$workflow"
check() {
 name=$1;want=$2;verdict=$3;detail=$4;status=0
 git -C "$r" add -A
 if [ "$name" = pinned ];then
  sh "$here/scripts/policy-check.sh" --root "$r" --kind product --format records > "$w/$name.report" 2> "$w/$name.log" || status=$?
 else
  sh "$here/scripts/policy/snapshot.sh" --root "$r" --out "$w/$name.snapshot"
  sh "$here/scripts/policy/rules/fetch-pinned.sh" fetch-pinned --root "$r" --snapshot "$w/$name.snapshot" > "$w/$name.report"
  sh "$here/scripts/policy/format.sh" validate "$w/$name.report"
  status=$(awk -F '\t' '$1=="result" && $3=="blocked" {blocked=1} $1=="result" && $3=="fail" {failed=1} END{print blocked?2:failed?1:0}' "$w/$name.report")
 fi
 if [ "$status" != "$want" ] ||
    ! awk -F '\t' -v verdict="$verdict" -v detail="$detail" '$1=="result" && $2=="fetch-pinned" && $3==verdict && index($5,detail) {found=1} END{exit !found}' "$w/$name.report";then
  echo "FAIL: $name returned $status expected $want and $verdict"
  awk -F '\t' '$2=="fetch-pinned" || $3~/^(fail|blocked)$/' "$w/$name.report"
  exit 1
 fi
}
check pinned 0 pass ''
printf '%s\n' 'gh --repo example/product release download --pattern "*.pkg"' >> "$recipe"
check tagless-download 1 fail 'gh release download'
printf 'ingredients\n\n## Conformance deviations\n\n- unpinned:build/deps.sh: canary of upstream releases; revisit when stable previews are available\n' > "$r/INGREDIENTS.md"
check named-exception 0 exempt-with-record 'canary'
printf 'ingredients\n' > "$r/INGREDIENTS.md"
cp "$w/valid" "$recipe"
printf '%s\n' 't="$(gh release view --repo example/product --json tagName --jq .tagName)"' >> "$recipe"
check tagless-remote-view 1 fail 'gh release view'
cp "$w/valid" "$recipe"
printf '%s\n' 'gh api --hostname github.com repos/example/product/releases/latest' >> "$recipe"
check api-latest 1 fail 'gh api'
cp "$w/valid" "$recipe"
printf '%s\n' 'curl -fsSL https://example.test/releases/latest/download/tool.tgz' >> "$recipe"
check latest-url 1 fail 'curl'
cp "$w/valid" "$recipe"
sed "s|printf .*|uvx some-helper@latest|" "$w/workflow" > "$workflow"
check latest-install 1 fail 'uvx'
sed "s|printf .*|uvx --with added-helper@latest some-helper==1.2.3|" "$w/workflow" > "$workflow"
check latest-install-dependency 1 fail 'uvx'
sed 's/container: alpine:3.20/container: alpine:latest/' "$w/workflow" > "$workflow"
check latest-job-image 1 fail 'image'
cp "$w/workflow" "$workflow"
printf 'FROM --platform=linux/amd64 alpine:latest AS builder\n' > "$dockerfile"
check latest-build-image 1 fail 'image'
printf '%s\n' 'FROM alpine:3.20' 'RUN ["curl", "https://example.test/releases/latest"]' > "$dockerfile"
check latest-docker-exec 1 fail 'curl'
printf 'FROM alpine:3.20\n' > "$dockerfile"
printf '%s\n' 'execute_process(COMMAND curl -f https://example.test/releases/latest)' > "$cmake"
check latest-cmake-command 1 fail 'curl'
printf '%s\n' 'file(DOWNLOAD "https://example.test/releases/latest" "tool.tgz")' > "$cmake"
check latest-cmake-download 1 fail 'download'
printf '%s\n' 'ExternalProject_Add(foo URL "https://example.test/releases/latest")' > "$cmake"
check latest-cmake-external-project 1 fail 'download'
printf 'PASS: policy-fetch-pinned\n'
