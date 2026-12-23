#!/bin/sh
# platform: host-agnostic
# spec: scripts/retry-of-cut.sh -- QUEUE 360: under a hold, a runner-loss retry finishes a person's cut only when the
#       run it retries was that person's workflow_dispatch, on this head sha and this workflow, and itself decided
#       publish=yes; every other answer, an unreadable one included, keeps the hold (recaulk 51309696093 -> 51319386031)
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/retry-of-cut.sh"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/retry-of-cut-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
SHA=eff4e8990000000000000000000000000000beef
TAB="$(printf '\t')"

# The fake gh answers what each --jq would have printed. $w/run is the run's "event actor sha path" record,
# $w/jobs its job ids, $w/ann-<job> each job's annotations as "title<TAB>message"; $w/fail-<what> makes that call fail.
cat > "$w/gh" <<'GH'
#!/bin/sh
case "$2" in
  repos/Mavergreen/x/actions/runs/7) [ ! -e "$W/fail-run" ] || exit 1; cat "$W/run" ;;
  repos/Mavergreen/x/actions/runs/7/jobs*) [ ! -e "$W/fail-jobs" ] || exit 1; cat "$W/jobs" ;;
  repos/Mavergreen/x/check-runs/*/annotations*)
    j="${2#repos/Mavergreen/x/check-runs/}"; j="${j%%/*}"; [ ! -e "$W/fail-ann" ] || exit 1; cat "$W/ann-$j" 2>/dev/null || : ;;
  *) echo "fake gh: unexpected $*" >&2; exit 1 ;;
esac
GH
chmod +x "$w/gh"
W="$w"; MAVERICKS_GH="$w/gh"; GITHUB_SHA="$SHA"; GITHUB_WORKFLOW_REF="Mavergreen/x/.github/workflows/release.yml@refs/heads/main"
export W MAVERICKS_GH GITHUB_SHA GITHUB_WORKFLOW_REF

good() {
  printf 'workflow_dispatch%sa-maintainer%s%s%s.github/workflows/release.yml\n' "$TAB" "$TAB" "$SHA" "$TAB" > "$w/run"
  printf '71\n72\n' > "$w/jobs"
  printf 'release decision%sversion=20261223.1 publish=yes mode=local reason=local-release-over-hold \n' "$TAB" > "$w/ann-71"
  printf 'no runner%smodern-smoke cancelled with no runner\n' "$TAB" > "$w/ann-72"
  rm -f "$w"/fail-*
}
want() {  # $1 = exit code, $2 = stdout, $3 = what it proves; further args go to the script
  _rc="$1"; _out="$2"; _why="$3"; shift 3
  rc=0; got="$(sh "$S" "$@" 2>"$w/err")" || rc=$?
  [ "$rc" = "$_rc" ] && [ "$got" = "$_out" ] \
    || { echo "FAIL: $_why: want exit $_rc '$_out', got exit $rc '$got'"; sed 's/^/    | /' "$w/err"; exit 1; }
  echo "PASS $_why"
}

good
want 0 "OK=7" "a person's dispatch on this sha and workflow that decided publish=yes is a cut to finish" 7 --repo Mavergreen/x

good; printf 'workflow_dispatch%sgithub-actions[bot]%s%s%s.github/workflows/release.yml\n' "$TAB" "$TAB" "$SHA" "$TAB" > "$w/run"
want 1 "REFUSE=run 7 was dispatched by github-actions[bot], not a person" "a bot's dispatch is no person's cut" 7 --repo Mavergreen/x
good; printf 'workflow_dispatch%s%s%s%s.github/workflows/release.yml\n' "$TAB" "$TAB" "$SHA" "$TAB" > "$w/run"
want 1 "REFUSE=run 7 names no triggering actor" "an unnamed actor is refused" 7 --repo Mavergreen/x
good; printf 'push%sa-maintainer%s%s%s.github/workflows/release.yml\n' "$TAB" "$TAB" "$SHA" "$TAB" > "$w/run"
want 1 "REFUSE=run 7 was a push, not a workflow_dispatch" "a push is no cut" 7 --repo Mavergreen/x
good; printf 'workflow_dispatch%sa-maintainer%s0000000000000000000000000000000000000000%s.github/workflows/release.yml\n' "$TAB" "$TAB" "$TAB" > "$w/run"
want 1 "REFUSE=run 7 ran 0000000000000000000000000000000000000000, not this run's $SHA" "another commit's cut is refused" 7 --repo Mavergreen/x
good; printf 'workflow_dispatch%sa-maintainer%s%s%s.github/workflows/other.yml\n' "$TAB" "$TAB" "$SHA" "$TAB" > "$w/run"
want 1 "REFUSE=run 7 ran .github/workflows/other.yml, not this run's .github/workflows/release.yml" "another workflow's cut is refused" 7 --repo Mavergreen/x
good; printf 'release decision%sversion=20261223.1 publish=no mode=local reason=SKIP=held \n' "$TAB" > "$w/ann-71"
want 1 "REFUSE=run 7 decided publish=no" "a run that decided not to publish has nothing to finish" 7 --repo Mavergreen/x
good; rm -f "$w/ann-71"
want 1 "REFUSE=run 7 left no release decision annotation" "a decision nobody can read is no decision" 7 --repo Mavergreen/x
good; printf 'release decision%sversion=1 publish=yes mode=local reason=local-release-over-hold \n' "$TAB" > "$w/ann-72"
printf 'release decision%sversion=1 publish=no mode=local reason=SKIP=held \n' "$TAB" >> "$w/ann-72"
want 1 "REFUSE=run 7 decided publish=no" "any release decision that says no refuses" 7 --repo Mavergreen/x

good; : > "$w/fail-run"
want 1 "REFUSE=cannot read run 7" "an unreadable run keeps the hold" 7 --repo Mavergreen/x
good; : > "$w/fail-jobs"
want 1 "REFUSE=cannot read run 7's jobs" "unreadable jobs keep the hold" 7 --repo Mavergreen/x
good; : > "$w/fail-ann"
want 1 "REFUSE=cannot read job 71's annotations" "unreadable annotations keep the hold" 7 --repo Mavergreen/x
good
want 1 "REFUSE=retry_of 'abc' is not a run id" "a retry_of that is not a run id is refused" abc --repo Mavergreen/x
want 1 "REFUSE=retry_of '' is not a run id" "an empty retry_of is refused" "" --repo Mavergreen/x
( GITHUB_SHA=; want 1 "REFUSE=this run has no GITHUB_SHA to compare" "a run with no head sha cannot match one" 7 --repo Mavergreen/x ) || exit 1
( GITHUB_WORKFLOW_REF=; want 1 "REFUSE=this run has no GITHUB_WORKFLOW_REF to compare" "nor one with no workflow" 7 --repo Mavergreen/x ) || exit 1
rc=0; sh "$S" >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || { echo "FAIL: no run id is a usage error: got exit $rc"; exit 1; }
echo "PASS no run id is a usage error"
echo "PASS: retry-of-cut"
