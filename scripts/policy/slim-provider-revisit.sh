#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-slim-provider-revisit-test.sh -- compare retained provider terms and a measured release asset size.
set -eu
LC_ALL=C; export LC_ALL
here=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
blocked() { printf 'slim-provider-revisit: %s\n' "$1" >&2; exit 2; }
[ "$#" = 2 ] || [ "$#" = 3 ] || blocked 'use BASELINE_DIR CURRENT_DIR [MERGED.pkg]'
w=$(mktemp -d "${TMPDIR:-/tmp}/slim-provider-revisit.XXXXXX")
trap 'rm -rf "$w"' EXIT
digest() { sum=$(shasum -a 256 < "$1") || return 2; printf '%s\n' "${sum%% *}"; }
terms() (
  label=$1; observed=$2
  for name in terms.tsv provider-source; do
    [ -f "$observed/$name" ] && [ ! -L "$observed/$name" ] && [ -s "$observed/$name" ] ||
      blocked "missing physical $label $name"
  done
  cat < "$observed/terms.tsv" > "$w/$label.terms" &&
    sh "$here/format.sh" validate "$w/$label.terms" || blocked "invalid $label terms"
  source_sha=$(digest "$observed/provider-source") || blocked "cannot digest the $label provider source"
  awk -F '\t' -v digest="$source_sha" '
    NR==1 || $1=="end" {next}
    $1!="identity" || seen[$2]++ {bad=1;next}
    {v[$2]=$3;n++}
    END {
      date=v["observed-date"];runner=v["runner-label"];availability=v["runner-availability"]
      rate=v["runner-usd-micros-per-minute"];limit=v["asset-max-exclusive-bytes"]
      if(bad || n!=7 || v["provider"]!="github" || v["provider-source-sha256"]!=digest ||
         date!~/^[0-9][0-9][0-9][0-9]-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$/ ||
         runner!~/^macos-[A-Za-z0-9._-]+$/ || availability!~/^(available|unavailable)$/ ||
         (availability=="available" && (rate!~/^(0|[1-9][0-9]*)$/ || length(rate)>9)) ||
         (availability=="unavailable" && rate!="-") ||
         limit!~/^[1-9][0-9]*$/ || length(limit)>12)exit 2
      print date,runner,availability,rate,limit,digest
    }' "$w/$label.terms" > "$w/$label.inventory" || blocked "incomplete $label GitHub terms or changed source"
  cmp -s "$observed/terms.tsv" "$w/$label.terms" || blocked "the $label terms changed during measurement"
)
terms baseline "$1"
terms current "$2"
read -r base_date base_runner base_availability base_rate base_limit base_source < "$w/baseline.inventory"
read -r current_date current_runner current_availability current_rate current_limit current_source < "$w/current.inventory"
[ "$base_runner" = "$current_runner" ] || blocked 'compare the same macOS runner label'
printf '%s\n%s\n' "$base_date" "$current_date" | LC_ALL=C sort -c || blocked 'current terms predate the baseline'
economics=not-observed
[ "$base_availability:$base_rate" = "$current_availability:$current_rate" ] || economics=triggered
storage=deferred
if [ "$#" = 3 ];then
  [ -f "$3" ] && [ ! -L "$3" ] && [ "$(head -c 4 < "$3")" = 'xar!' ] || blocked 'select one physical flat package'
  package_sha=$(digest "$3") || blocked 'cannot digest the release package'
  bytes=$(wc -c < "$3" | tr -d '[:space:]')
  [ "$(digest "$3")" = "$package_sha" ] || blocked 'candidate package changed during the measurement'
  storage=not-observed
  [ "$bytes" -lt "$current_limit" ] || storage=triggered
fi
{
  printf 'schema\tshipyard-policy/v1\nidentity\tscope\tgithub-slimming-revisit\nidentity\texecution-authority\tnone\n'
  printf 'identity\tmacos-runner-label\t%s\nidentity\tmacos-runner-economics\t%s\n' "$current_runner" "$economics"
  printf 'identity\tbaseline-observed-date\t%s\nidentity\tcurrent-observed-date\t%s\n' "$base_date" "$current_date"
  printf 'identity\tbaseline-provider-source-sha256\t%s\nidentity\tcurrent-provider-source-sha256\t%s\n' "$base_source" "$current_source"
  printf 'identity\tbaseline-availability\t%s\nidentity\tcurrent-availability\t%s\n' "$base_availability" "$current_availability"
  printf 'identity\tbaseline-usd-micros-per-minute\t%s\nidentity\tcurrent-usd-micros-per-minute\t%s\n' "$base_rate" "$current_rate"
  printf 'identity\tbaseline-asset-max-exclusive-bytes\t%s\nidentity\tcurrent-asset-max-exclusive-bytes\t%s\n' "$base_limit" "$current_limit"
  if [ "$storage" = deferred ];then
    printf 'deferred\trelease-package-storage\tsupply the complete merged release package\n'
  else
    printf 'identity\trelease-package-storage\t%s\nidentity\tcandidate-bytes\t%s\nidentity\tcandidate-sha256\t%s\n' \
      "$storage" "$bytes" "$package_sha"
  fi
} > "$w/report"
printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$w/report")" >> "$w/report"
sh "$here/format.sh" validate "$w/report"
cat "$w/report"
