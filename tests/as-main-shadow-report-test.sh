#!/bin/sh
# platform: host-agnostic
# spec: scripts/as-main-shadow-report.sh -- one command sweeps the family's pull request runs for the as-main shadow
#       lines check-release-version.sh prints, lists each with its repo and PR, and says whether the shadow's
#       exit criterion (20 runs across 10 repos with no false positive, or 7 days) is met
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/as-main-shadow-report.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/as-main-shadow-report-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
mkdir -p "$w/bin"
# spec: scripts/as-main-shadow-report.sh -- it reads gh only through --jq, so a fake gh answers with what each --jq prints
cat > "$w/bin/gh" <<'GH'
#!/bin/sh
printf '%s\n' "$*" >> "$FAKE/calls"
case "$*" in
  "repo list Mavergreen "*) printf 'alpha\nbeta\ngamma\ndelta\n' ;;
  "api repos/Mavergreen/alpha/actions/runs?event=pull_request&created=>=2026-12-20&per_page=100 "*)
    printf '11\t5\n12\t6\n' ;;
  "api repos/Mavergreen/beta/actions/runs?event=pull_request&created=>=2026-12-20&per_page=100 "*)
    printf '21\t9\n' ;;
  "api repos/Mavergreen/gamma/actions/runs?"*) printf '31\t2\n32\t3\n33\t4\n' ;;
  "api repos/Mavergreen/gamma/actions/runs/31/jobs "*) printf '311\tversion-check\n' ;;
  "api repos/Mavergreen/gamma/actions/runs/32/jobs "*) printf '321\tversion-check\n' ;;
  "api repos/Mavergreen/gamma/actions/runs/33/jobs "*) printf '331\tversion-check\n' ;;
  "api repos/Mavergreen/alpha/actions/runs/11/jobs "*) printf '111\tversion-check\n112\tbuild\n' ;;
  "api repos/Mavergreen/alpha/actions/runs/12/jobs "*) printf '121\tversion-check\n' ;;
  "api repos/Mavergreen/beta/actions/runs/21/jobs "*) printf '211\tVersion check\n' ;;
  "api repos/Mavergreen/alpha/check-runs/111/annotations "*)
    printf 'as-main-shadow verdict=would-fail version=1.2-mavericks.2 reason=no release notes for 1.2-mavericks.2\n' ;;
  "api repos/Mavergreen/alpha/check-runs/121/annotations "*)
    printf 'as-main-shadow verdict=would-pass version=1.2-mavericks.2 reason=committed notes in release-notes/next/changes/\n' ;;
  "api repos/Mavergreen/beta/check-runs/211/annotations "*)
    printf 'as-main-shadow verdict=unknown reason=no as-main decision for this repo\n' ;;
  "api repos/Mavergreen/gamma/check-runs/311/annotations "*)
    printf 'as-main-shadow verdict=unknown reason=release-needed: gh could not read repos/Mavergreen/gamma/releases -- refusing to decide (To use GitHub CLI in a GitHub Actions workflow, set the GH_TOKEN environment variable.)\n' ;;
  "api repos/Mavergreen/gamma/check-runs/321/annotations "*)
    printf 'as-main-shadow verdict=unknown reason=    which is how an expired token or a rate limit publishes a duplicate unattended\n' ;;
  "api repos/Mavergreen/gamma/check-runs/331/annotations "*)
    printf 'as-main-shadow verdict=unknown reason=release-needed: no GH_TOKEN on this step, so gh cannot read repos/Mavergreen/gamma/releases -- refusing to decide (set GH_TOKEN: ${{ github.token }} in the env of the step that runs release-decision.sh, or)\n' ;;
  "api repos/Mavergreen/delta/actions/runs?"*) printf '41\t7\n' ;;
  "api repos/Mavergreen/delta/actions/runs/41/jobs "*) printf '411\tversion-check\n' ;;
  "api repos/Mavergreen/delta/check-runs/411/annotations "*)
    printf 'as-main-shadow verdict=unknown reason=no as-main decision for this repo\n' ;;
  "api -H Accept: application/vnd.github.raw repos/Mavergreen/delta/contents/INGREDIENTS.md")
    [ -z "${NODP:-}" ] || exit 1
    printf '# delta\n\n## Conformance deviations\n\n- deliberate-publish: a person decides when this ships\n' ;;
  "api -H Accept: application/vnd.github.raw repos/Mavergreen/beta/contents/INGREDIENTS.md")
    printf '# beta\n\n## Conformance deviations\n\n- hold: not this one\n' ;;
  *) echo "fake gh: unexpected: $*" >&2; exit 1 ;;
esac
GH
chmod +x "$w/bin/gh"
FAKE="$w"; export FAKE
run() { PATH="$w/bin:$PATH" sh "$S" "$@" > "$w/out" 2> "$w/err"; }
fail() { echo "FAIL: $1"; sed 's/^/    | /' "$w/out" "$w/err"; exit 1; }
has() { grep -qF -- "$1" "$w/out" || fail "$2: output lacks '$1'"; echo "PASS $2"; }

run --since 2026-12-20 --today 2026-12-22 || fail "a sweep exits 0"
has "alpha	5	11	would-fail	1.2-mavericks.2	no release notes for 1.2-mavericks.2" "a would-be red names its repo, PR, run and reason"
has "alpha	6	12	would-pass	1.2-mavericks.2	committed notes in release-notes/next/changes/" "a would-be green is listed"
has "beta	9	21	unknown		no as-main decision for this repo" "an unknown repo is listed, neither green nor red"
# spec: scripts/as-main-shadow-report.sh "deliberate-publish" -- a run that predates the shadow reading deliberate-publish
#       is decided by the repo's declaration on main: its merge never publishes, so it would pass
has "delta	7	41	would-pass		deliberate-publish: a merge never publishes (declared on main)" "a deliberate-publish repo's old unknown is decided"
grep -q '112' "$FAKE/calls" && fail "only a version-check job's annotations are read"
echo "PASS only version-check jobs are read"
has "decided runs 3/20 across 2/10 repos; would-fail 1, would-pass 2, unknown 4 (2 repos); day 2 of 7 since 2026-12-20" "the summary counts against the criterion"
has "criterion: not met" "two runs meet nothing"
# spec: scripts/as-main-shadow-report.sh "no token" -- an unknown because gh could not read releases, in the
#       shadow's headline form or the bare tail line older shipyards printed, names a repo whose
#       version-check step needs GH_TOKEN before it can opt in; so does release-needed.sh's own "no GH_TOKEN" headline
has "no token: 3 unknowns in 1 repo (gamma); each needs GH_TOKEN on its version-check step before it can opt in" "the no-token unknowns are counted by repo"
has "review each would-fail line" "a would-fail is a false positive only after review"

NODP=1; export NODP
run --since 2026-12-20 --today 2026-12-22 || fail "a sweep with no deliberate-publish repo"
has "delta	7	41	unknown		no as-main decision for this repo" "with no repo declaring deliberate-publish, every line is still listed"
has "alpha	5	11	would-fail" "and the decided ones too"
unset NODP
run --since 2026-12-20 --today 2026-12-27 || fail "a week later"
has "day 7 of 7" "the seventh day"
has "criterion: met (7 days)" "seven days meet the criterion whatever the count"

run --today 2026-12-22 && fail "no --since is a usage error"
run --since 2026-12-20 --bogus && fail "an unknown option is a usage error"
_rc=0; run --since 20261220 || _rc=$?
[ "$_rc" = 2 ] || fail "a malformed date is a usage error"
echo "PASS usage"
echo "as-main-shadow-report-test: ok"
