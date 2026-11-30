#!/bin/sh
# platform: host-agnostic
#   usage: repo-topics-test.sh
#          repo-topics.sh check holds a repo's GitHub topics to the family rule; setup-family-repo.sh
#          create writes them, settle refuses a repo that misses them, and audit-repo-settings.sh
#          reports one, all against a fake gh.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
SC="$here/../scripts"
passed=
work="$(mktemp -d "${TMPDIR:-/tmp}/repo-topics-test.XXXXXX")"
trap 'rc=$?; rm -rf "$work"; [ "$rc" -ne 0 ] || [ -n "$passed" ] || rc=1; exit $rc' EXIT

fail() { echo "FAIL: repo-topics-test: $*" >&2; exit 1; }
FAM="mavergreen mavericks macos osx retrocomputing"

ok() { sh "$SC/repo-topics.sh" check x "$@" >"$work/out" 2>&1 || fail "check refused $*: $(cat "$work/out")"; }
refused() {
  want=$1; shift
  if sh "$SC/repo-topics.sh" check x "$@" >"$work/out" 2>&1; then fail "check passed $* (wanted: $want)"; fi
  grep -q "$want" "$work/out" || fail "check of $* did not say '$want': $(cat "$work/out")"
}

ok $FAM cli openssh ssh
[ ! -s "$work/out" ] || fail "a complete set printed: $(cat "$work/out")"
ok $FAM cli
grep -q 'no subject topic' "$work/out" || fail "no warning without a subject topic"
refused 'missing family topics: osx retrocomputing' mavergreen mavericks macos cli ssh
refused 'no kind topic' $FAM ssh
refused 'more than one kind topic: library cli' $FAM cli library ssh
refused 'retired topic macosx' $FAM cli macosx
refused "must start with" $FAM cli -ssh
refused "may hold only" $FAM cli sSh
refused "may hold only" $FAM cli c++
refused "longer than 50" $FAM cli abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijk
ok $FAM cli abcdefghijabcdefghijabcdefghijabcdefghijabcdefghij
refused "at most 20" $FAM cli s1 s2 s3 s4 s5 s6 s7 s8 s9 s10 s11 s12 s13 s14 s15
sh "$SC/repo-topics.sh" check .github || fail ".github is not exempt"
[ "$(sh "$SC/repo-topics.sh" family | paste -sd' ' -)" = "$FAM" ] || fail "family list differs"
sh "$SC/repo-topics.sh" kinds | grep -qx toolchain || fail "kinds lacks toolchain"
set +e; sh "$SC/repo-topics.sh" check >/dev/null 2>&1; rc=$?; set -e
[ "$rc" -eq 2 ] || fail "check with no NAME exited $rc, not 2"

export STUB="$work/stub"
mkdir -p "$work/bin" "$STUB"
cat > "$work/bin/gh" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "repo view") [ -e "$STUB/exists" ]; exit ;;
  "repo create") echo "create $*" >> "$STUB/log"; : > "$STUB/exists"; exit 0 ;;
  "repo list") cat "$STUB/list"; exit 0 ;;
esac
if [ "$1" = api ] && [ "$2" = -X ]; then
  printf '%s %s ' "$3" "$4" >> "$STUB/log"; cat >> "$STUB/log"; exit 0
fi
case "$2" in
  */topics) [ -e "$STUB/topics" ] || exit 1; cat "$STUB/topics"; exit 0 ;;
  */branches/main) exit 1 ;;
  */contents/*) exit 1 ;;
  repos/Mavergreen/*) case "$4" in *visibility) echo public ;; *) echo true ;; esac; exit 0 ;;
esac
echo "stub gh: unexpected $*" >&2; exit 1
EOF
chmod +x "$work/bin/gh"
PATH="$work/bin:$PATH"

printf '%s\n' $FAM cli thing > "$STUB/topics"
sh "$SC/setup-family-repo.sh" create newthing "Thing for Mavericks" cli thing >"$work/out" 2>&1 \
  || fail "create failed: $(cat "$work/out")"
grep -qx 'PUT repos/Mavergreen/newthing/topics {"names":\["mavergreen","mavericks","macos","osx","retrocomputing","cli","thing"\]}' "$STUB/log" \
  || fail "create did not write the topics: $(cat "$STUB/log")"

rm -f "$STUB/log" "$STUB/exists" "$STUB/topics"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" cli thing >"$work/out" 2>&1; then fail "create passed with unreadable topics"; fi
grep -q "could not read Mavergreen/newthing's topics" "$work/out" || fail "settle did not read the topics back: $(cat "$work/out")"
rm -f "$STUB/log" "$STUB/exists"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" thing other >"$work/out" 2>&1; then fail "create took no kind"; fi
grep -q 'no kind topic' "$work/out" || fail "create did not name the missing kind: $(cat "$work/out")"
[ ! -e "$STUB/log" ] || fail "create wrote something before refusing its topics: $(cat "$STUB/log")"
if sh "$SC/setup-family-repo.sh" create newthing "Thing" cli >/dev/null 2>&1; then fail "create took no subject"; fi
[ ! -e "$STUB/log" ] || fail "create without a subject wrote something"

: > "$STUB/exists"
printf 'mavergreen\nmavericks\nmacos\ncli\nthing\n' > "$STUB/topics"
if sh "$SC/setup-family-repo.sh" settle newthing >"$work/out" 2>&1; then fail "settle passed a repo missing family topics"; fi
grep -q 'missing family topics: osx retrocomputing' "$work/out" || fail "settle did not name them: $(cat "$work/out")"
grep -q 'gh repo edit Mavergreen/newthing --add-topic' "$work/out" || fail "settle did not name the fix"
grep -q '^PATCH repos/Mavergreen/newthing ' "$STUB/log" || fail "settle stopped before writing the settings"
printf '%s\n' $FAM cli thing > "$STUB/topics"
sh "$SC/setup-family-repo.sh" settle newthing >"$work/out" 2>&1 || fail "settle refused good topics: $(cat "$work/out")"

printf '%s\n' "good $FAM cli thing" "bare" ".github" > "$STUB/list"
if sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1; then fail "the audit passed a repo with no topics"; fi
grep -q '^bare  *-> topics: missing family topics: mavergreen mavericks macos osx retrocomputing$' "$work/out" \
  || fail "the audit did not report bare's topics: $(cat "$work/out")"
grep -q '^bare  *-> topics: no kind topic' "$work/out" || fail "the audit did not report bare's kind"
if grep -q -- '^good  *-> topics\|^\.github  *-> topics' "$work/out"; then fail "the audit flagged a compliant repo: $(cat "$work/out")"; fi
grep -q 'audit-repo-settings: 1 setting' "$work/out" || fail "the audit counted other than one fault: $(cat "$work/out")"
printf '%s\n' "good $FAM cli thing" > "$STUB/list"
sh "$SC/audit-repo-settings.sh" >"$work/out" 2>&1 || fail "the audit refused a compliant org: $(cat "$work/out")"

passed=1; echo "PASS: repo-topics-test"
