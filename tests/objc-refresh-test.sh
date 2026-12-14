#!/bin/sh
# platform: host-agnostic
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Renovate carries reviewed Objective-C evidence"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
R="$root/scripts/objc-refresh.sh"; A="$root/scripts/objc-refresh-accept.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/objc-refresh.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: objc-refresh: $*"; bad=1; }

mkdir -p "$w/dd/bin"
cat > "$w/dd/bin/drydock-objc" <<'S'
#!/bin/sh
[ "$1" = refresh ] || exit 2
shift; [ $# -gt 0 ] || exit 2
while [ $# -gt 0 ]; do case "$1" in --reviewed) rv="$2" ;; --output) o="$2" ;; --report) rp="$2" ;; esac; shift 2; done
case "$STUB" in
  carried) sed 's/arb-3.6.1/arb-3.7.0/' "$rv" > "$o"
           printf '{"findings":[],"kind":"objc-refresh-report","repinned":[{"from":"3.6.1","name":"%s","to":"3.7.0"}],"result":"carried","schema":1}\n' "${STUB_CRATE:-arb}" > "$rp" ;;
  same) cp "$rv" "$o"; printf '{"findings":[],"kind":"objc-refresh-report","repinned":[],"result":"carried","schema":1}\n' > "$rp" ;;
  review) printf '{"findings":[{"cite_new":"crate:arb-3.7.0/src/osx.rs","cite_old":"crate:arb-3.6.1/src/osx.rs","kind":"changed","row":"t-osx","sha256_new":"b","sha256_old":"a","why":null}],"kind":"objc-refresh-report","repinned":[],"result":"needs-review","schema":1}\n' > "$rp"
          sed 's/arb-3.6.1/arb-3.7.0/' "$rv" > "$o"; exit 1 ;;
  *) exit 4 ;;
esac
S
chmod +x "$w/dd/bin/drydock-objc"
MAVERGREEN_DRYDOCK_PREFIX="$w/dd"; export MAVERGREEN_DRYDOCK_PREFIX

g() { git -C "$w/repo" -c user.name="$1" -c user.email=x@y commit -q -am "$2"; }
fresh() {   # a repo whose main has reviewed evidence, and a renovate branch that bumped upstream
  rm -rf "$w/repo" "$w/out"; mkdir -p "$w/repo/objc/x86_64-apple-darwin"
  git -C "$w/repo" init -q -b main
  printf '{"schema":2,"crates":[{"name":"arb","version":"3.6.1"}],"cite":"crate:arb-3.6.1/src/osx.rs"}\n' > "$w/repo/objc/x86_64-apple-darwin/codex-reviewed-evidence.json"
  printf '1.0\n' > "$w/repo/version"; printf '[[package]]\nname = "arb"\nversion = "3.6.1"\n' > "$w/repo/Cargo.lock"
  git -C "$w/repo" add -A; g someone base
  git -C "$w/repo" checkout -q -b renovate/codex
  printf '1.1\n' > "$w/repo/version"; printf '[[package]]\nname = "arb"\nversion = "3.7.0"\n' > "$w/repo/Cargo.lock"
  g 'renovate[bot]' bump
  : > "$w/bin.artifact"; mkdir -p "$w/crates"
}
refresh() { (cd "$w/repo" && GITHUB_STEP_SUMMARY="$w/summary" sh "$R" --lock Cargo.lock --crate-sources "$w/crates" --base main --out "$w/out" \
  objc/x86_64-apple-darwin/codex-reviewed-evidence.json="$w/bin.artifact") > "$w/log" 2>&1; }
accept() { (cd "$w/repo" && sh "$A" --base main "$@" "$w/out") > "$w/acc" 2>&1; }
E=objc/x86_64-apple-darwin/codex-reviewed-evidence.json

fresh; rc=0; STUB=carried refresh || rc=$?
[ "$rc" = 0 ] || fail "carried: exit $rc: $(cat "$w/log")"
grep -q 'arb-3.7.0' "$w/out/$E" || fail "carried: the refreshed file is not offered"
grep -qF "$(shasum -a 256 "$w/repo/Cargo.lock" | cut -c1-64)" "$w/out/lock.sha256" || fail "carried: lock.sha256"
grep -qx "[0-9a-f]\{64\}  version" "$w/out/changed" || fail "carried: changed does not record version"
rc=0; accept || rc=$?
[ "$rc" = 0 ] && [ "$(cat "$w/acc")" = "$E" ] || fail "accept carried: exit $rc, $(cat "$w/acc")"
rc=0; accept --tracked-lock Cargo.lock || rc=$?
[ "$rc" = 0 ] || fail "accept: a repin the tracked lock moved is accepted: $(cat "$w/acc")"

fresh; STUB=carried STUB_CRATE=other refresh
rc=0; accept --tracked-lock Cargo.lock || rc=$?
[ "$rc" = 1 ] && grep -q 'repins other, which the tracked lock' "$w/acc" || fail "accept: a repin the lock did not move must refuse: $rc $(cat "$w/acc")"

fresh; STUB=carried refresh
printf 'x\n' > "$w/repo/extra"; git -C "$w/repo" add extra; g 'someone' 'hand edit'
rc=0; accept || rc=$?
[ "$rc" = 1 ] && grep -q 'is by someone, not Renovate or the pins bot' "$w/acc" || fail "accept: another author must refuse: $(cat "$w/acc")"

fresh; STUB=carried refresh
printf '1.2\n' > "$w/repo/version"; g 'renovate[bot]' 'bump again'
rc=0; accept || rc=$?
[ "$rc" = 1 ] && grep -q 'changed files differ' "$w/acc" || fail "accept: a refresh of another tree must refuse: $(cat "$w/acc")"

fresh; printf 'pin\n' > "$w/repo/pin"; git -C "$w/repo" add pin; g 'mavergreen-pins-bot[bot]' pins
STUB=carried refresh; rc=0; accept || rc=$?
[ "$rc" = 0 ] || fail "accept: a pins-bot commit on the branch is allowed: $(cat "$w/acc")"

fresh; rc=0; STUB=same refresh || rc=$?
[ "$rc" = 0 ] && [ ! -e "$w/out/$E" ] || fail "same: nothing moved, nothing offered (exit $rc)"
rc=0; accept || rc=$?
[ "$rc" = 0 ] && [ ! -s "$w/acc" ] || fail "accept same: nothing to commit: $(cat "$w/acc")"

fresh; : > "$w/summary"; rc=0; STUB=review refresh || rc=$?
[ "$rc" = 1 ] || fail "review: exit $rc"
[ ! -e "$w/out/$E" ] || fail "review: a review-needing file must not be offered"
grep -q "::error file=$E::t-osx needs review: changed crate:arb-3.6.1/src/osx.rs -> crate:arb-3.7.0/src/osx.rs" "$w/log" || fail "review: no annotation: $(cat "$w/log")"
grep -q '| changed | t-osx | crate:arb-3.6.1/src/osx.rs | crate:arb-3.7.0/src/osx.rs |' "$w/summary" || fail "review: no summary row"

fresh; rc=0; STUB=boom refresh || rc=$?
[ "$rc" = 4 ] || fail "error: a Drydock error is exit 4, got $rc"

fresh; mkdir -p "$w/out/objc/x86_64-apple-darwin"
(cd "$w/repo" && git diff --name-only main HEAD | while read -r f; do printf '%s  %s\n' "$(shasum -a 256 "$f" | cut -c1-64)" "$f"; done) > "$w/out/changed" || exit 1
printf '{"schema":2}\n' > "$w/out/objc/x86_64-apple-darwin/evil-reviewed-evidence.json"
printf '{"findings":[],"kind":"objc-refresh-report","repinned":[],"result":"carried","schema":1}\n' > "$w/out/objc/x86_64-apple-darwin/evil-reviewed-evidence.json.report.json"
rc=0; accept || rc=$?
[ "$rc" = 1 ] && grep -q 'the branch has no such file' "$w/acc" || fail "accept: a new evidence file must refuse: $(cat "$w/acc")"

rc=0; sh "$R" --lock x >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || fail "usage: exit $rc"
rc=0; (cd "$w/repo" && sh "$R" --lock Cargo.lock --crate-sources c --base main --out "$w/o2" ../escape=x) >/dev/null 2>&1 || rc=$?
[ "$rc" = 2 ] || fail "usage: a reviewed path outside objc/ is refused (exit $rc)"
[ "$bad" -eq 0 ] || exit 1
echo "PASS: objc-refresh"
