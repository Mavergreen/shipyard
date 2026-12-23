#!/bin/sh
# platform: host-agnostic -- a maintainer's or coordinator's tool that needs gh; no build runs it
#   usage: as-main-shadow-report.sh --since YYYY-MM-DD [--today YYYY-MM-DD] [--org ORG] [--job REGEX]
#          Sweeps ORG's (default Mavergreen) pull_request runs created since --since for the as-main shadow
#          lines check-release-version.sh writes, read as annotations of each run's version-check job (a job
#          whose name matches REGEX, case-insensitively; default "version"). One line per shadow line, tab-
#          separated:  repo  PR  run  verdict  version  reason
#          then a summary against the shadow's exit criterion: at least 20 decided runs (would-pass or
#          would-fail) across at least 10 repos, with no would-fail a false positive, or 7 days since --since,
#          whichever comes first, and how many unknowns are runs whose gh could not read releases (no GH_TOKEN
#          on the version-check step), by repo. Whether a would-fail is a false positive is for a person to judge: the
#          summary says so. --today (default: today, UTC) is for the count of days.
#          An older run's "no as-main decision" from a repo whose main declares deliberate-publish is read as
#          would-pass: its merge never publishes.
#          Exit 0 after a sweep, 1 when gh fails, 2 on a usage error.
# spec: tests/as-main-shadow-report-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage() { echo "usage: as-main-shadow-report.sh --since YYYY-MM-DD [--today YYYY-MM-DD] [--org ORG] [--job REGEX]" >&2; exit 2; }
SINCE=""; TODAY=""; ORG=Mavergreen; JOB=version
while [ $# -gt 0 ]; do
  case "$1" in
    --since) [ $# -ge 2 ] || usage; SINCE="$2"; shift 2 ;;
    --today) [ $# -ge 2 ] || usage; TODAY="$2"; shift 2 ;;
    --org) [ $# -ge 2 ] || usage; ORG="$2"; shift 2 ;;
    --job) [ $# -ge 2 ] || usage; JOB="$2"; shift 2 ;;
    *) usage ;;
  esac
done
[ -n "$SINCE" ] || usage
[ -n "$TODAY" ] || TODAY="$(date -u +%Y-%m-%d)"
for _d in "$SINCE" "$TODAY"; do
  printf '%s\n' "$_d" | grep -qxE '[0-9]{4}-[0-9]{2}-[0-9]{2}' || { echo "as-main-shadow-report: $_d is not YYYY-MM-DD" >&2; usage; }
done
command -v gh > /dev/null 2>&1 || { echo "as-main-shadow-report: needs the gh CLI" >&2; exit 1; }
work="$(mktemp -d "${TMPDIR:-/tmp}/as-main-shadow-report.XXXXXX")"; trap 'rm -rf "$work"' EXIT
gh_or_die() { gh "$@" || { echo "as-main-shadow-report: gh $* failed" >&2; exit 1; }; }

gh_or_die repo list "$ORG" --no-archived --limit 200 --json name --jq '.[].name' > "$work/repos"
: > "$work/lines"
while IFS= read -r repo; do
  gh_or_die api "repos/$ORG/$repo/actions/runs?event=pull_request&created=>=$SINCE&per_page=100" \
    --jq '.workflow_runs[] | "\(.id)\t\(.pull_requests[0].number // "")"' > "$work/runs"
  while IFS="$(printf '\t')" read -r run pr; do
    gh_or_die api "repos/$ORG/$repo/actions/runs/$run/jobs" --jq '.jobs[] | "\(.id)\t\(.name)"' > "$work/jobs"
    while IFS="$(printf '\t')" read -r job name; do
      printf '%s\n' "$name" | grep -qiE -- "$JOB" || continue
      gh_or_die api "repos/$ORG/$repo/check-runs/$job/annotations" \
        --jq '.[] | select(.message | startswith("as-main-shadow ")) | .message' > "$work/notes"
      sed -n 's/^as-main-shadow verdict=\([^ ]*\) \(version=\([^ ]*\) \)\{0,1\}reason=\(.*\)$/\1	\3	\4/p' "$work/notes" \
        | while IFS= read -r l; do printf '%s\t%s\t%s\t%s\n' "$repo" "$pr" "$run" "$l"; done >> "$work/lines"
    done < "$work/jobs"
  done < "$work/runs"
done < "$work/repos"
# spec: tests/as-main-shadow-report-test.sh "deliberate-publish" -- a run older than the shadow's reading of deliberate-publish
#       said "no as-main decision"; its repo's declaration on main decides it, read once per repo by the one parser
printf '\n' > "$work/deliberate"   # a first line, so awk's NR == FNR never reads the lines as the list
for repo in $(awk -F '\t' '$4 == "unknown" && $6 == "no as-main decision for this repo" { print $1 }' "$work/lines" | sort -u); do
  mkdir -p "$work/ing/$repo"
  gh api -H "Accept: application/vnd.github.raw" "repos/$ORG/$repo/contents/INGREDIENTS.md" \
    > "$work/ing/$repo/INGREDIENTS.md" 2>/dev/null || rm -f "$work/ing/$repo/INGREDIENTS.md"
  if sh "$SELF/deviations.sh" "$work/ing/$repo" 2>/dev/null | awk '$1 == "deliberate-publish" { f = 1 } END { exit !f }'; then
    printf '%s\n' "$repo" >> "$work/deliberate"
  fi
done
awk -F '\t' -v OFS='\t' 'NR == FNR { dp[$1] = 1; next }
  $4 == "unknown" && $6 == "no as-main decision for this repo" && ($1 in dp) {
    $4 = "would-pass"; $6 = "deliberate-publish: a merge never publishes (declared on main)" }
  { print }' "$work/deliberate" "$work/lines" > "$work/decided"
mv "$work/decided" "$work/lines"
cat "$work/lines"

awk -F '\t' -v since="$SINCE" -v today="$TODAY" '
  function days(d,   y, m, a) {   # days from civil (proleptic Gregorian)
    y = substr(d, 1, 4) + 0; m = substr(d, 6, 2) + 0; a = substr(d, 9, 2) + 0
    if (m <= 2) { y--; m += 12 }
    return 365 * y + int(y / 4) - int(y / 100) + int(y / 400) + int((153 * (m - 3) + 2) / 5) + a
  }
  $4 == "would-fail" || $4 == "would-pass" { decided++; drepo[$1] = 1 }
  $4 == "would-fail" { fail++ }  $4 == "would-pass" { pass++ }  $4 == "unknown" { unk++; urepo[$1] = 1 }
  # spec: tests/as-main-shadow-report-test.sh "no token" -- gh could not read releases: the headline, the bare
  #       tail line of the release-needed.sh explanation that older shipyards printed as the reason, or
  #       the "no GH_TOKEN on this step" headline of release-needed.sh
  $4 == "unknown" && ($6 ~ /gh could not read/ || $6 ~ /publishes a duplicate unattended$/ || $6 ~ /no GH_TOKEN on this step/) {
    tok++; if (!($1 in trepo)) { trepo[$1] = 1; tlist = tlist (tlist == "" ? "" : " ") $1 } }
  END {
    nd = 0; for (r in drepo) nd++
    nu = 0; for (r in urepo) nu++
    day = days(today) - days(since)
    printf "decided runs %d/20 across %d/10 repos; would-fail %d, would-pass %d, unknown %d (%d repo%s); day %d of 7 since %s\n", \
      decided, nd, fail, pass, unk, nu, (nu == 1 ? "" : "s"), day, since
    if (tok > 0) { nt = 0; for (r in trepo) nt++
      printf "no token: %d unknown%s in %d repo%s (%s); each needs GH_TOKEN on its version-check step before it can opt in\n", \
        tok, (tok == 1 ? "" : "s"), nt, (nt == 1 ? "" : "s"), tlist }
    if (day >= 7) print "criterion: met (7 days)"
    else if (decided >= 20 && nd >= 10) print "criterion: met (20 runs across 10 repos), if no would-fail line is a false positive"
    else print "criterion: not met"
    if (fail > 0) print "review each would-fail line: a false positive is a merge that would not have published, or whose notes were in fact enough"
  }' "$work/lines"
