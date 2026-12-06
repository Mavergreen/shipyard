#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/explain/renovate-manager-current.md -- verify current fields and declared tag/ref extraction through the native config reader.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)"
. "$here/tests/lib/policy_fixture.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-renovate-manager.XXXXXX")"
trap 'rm -rf "$w"' EXIT
root="$w/product"
policy_fixture "$root"
mkdir "$root/.github"
config="$root/.github/renovate.json"
snapshot="$w/snapshot"
result() {
  stage=$1
  detail=$2
  git -C "$root" add .github/renovate.json
  rm -f "$snapshot"
  sh "$here/scripts/policy/snapshot.sh" --root "$root" --out "$snapshot" &&
    sh "$here/scripts/policy/rules/renovate.sh" renovate-manager-current --root "$root" --snapshot "$snapshot" > "$w/result" ||
    { printf '%s\n' 'FAIL: could not run native Renovate manager inspection' >&2; exit 1; }
  awk -F '\t' -v stage="$stage" -v detail="$detail" '
    $1=="result" && $2=="renovate-manager-current" && $3==stage && index($5,detail) {found++}
    END{exit found!=1}
  ' "$w/result" || { cat "$w/result" >&2; exit 1; }
  rc=0
  (cd "$root" && sh "$here/scripts/check-family-conventions.sh") > "$w/ordinary" 2>&1 || rc=$?
  case "$stage" in
    pass|not-applicable) [ "$rc" = 0 ] ;;
    fail) [ "$rc" = 1 ] && grep -Fq "$detail" "$w/ordinary" ;;
  esac || { cat "$w/ordinary"; printf 'FAIL: ordinary Renovate manager expected %s for %s\n' "$stage" "$detail"; exit 1; }
}
cat > "$config" <<'JSON'
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["github>Mavergreen/shipyard"],
  "customManagers": [
    {
      "customType": "regex",
      "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
      "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
      "depNameTemplate": "acme/tags",
      "datasourceTemplate": "github-tags",
      "extractVersionTemplate": "^v(?<version>.+)$"
    },
    {
      "customType": "regex",
      "managerFilePatterns": ["components/**/version"],
      "matchStrings": ["^(?<currentDigest>[0-9a-f]{40})\\s*$"],
      "depNameTemplate": "acme/commit",
      "datasourceTemplate": "git-refs",
      "currentValueTemplate": "main"
    }
  ]
}
JSON
cp "$config" "$w/current"
result pass 'current managerFilePatterns'
sed 's/"managerFilePatterns"/"fileMatch"/' "$w/current" > "$config"
result fail 'deprecated fileMatch'
sed 's/"components\/\*\*\/version"//' "$w/current" > "$config"
result fail 'nonempty managerFilePatterns'
sed 's/"components\/\*\*\/version"/"\\t"/' "$w/current" > "$config"
result fail 'nonempty managerFilePatterns'
sed 's/\^v(?<version>.+)\$/^v(.+)\$/' "$w/current" > "$config"
result fail 'version capture'
sed 's/"components\/\*\*\/version"/"UPSTREAM_COMMIT"/; s/"git-refs"/"github-tags"/' "$w/current" > "$config"
result fail 'UPSTREAM_COMMIT requires git-refs'
sed '/currentValueTemplate/d; s/"git-refs",/"git-refs"/' "$w/current" > "$config"
result fail 'currentDigest requires an associated ref'
sed 's/(?<currentDigest>/[(?<currentDigest>)](/' "$w/current" > "$config"
result fail 'currentDigest capture'
printf '{"$schema":"https://docs.renovatebot.com/renovate-schema.json","extends":["github>Mavergreen/shipyard"]}\n' > "$config"
result not-applicable 'no custom managers'
printf 'PASS: policy-renovate-manager\n'
