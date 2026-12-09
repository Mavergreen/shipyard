#!/bin/sh
# platform: host-agnostic
#   usage: input-key-fixture-test.sh
#          scripts/lib/input-key.sh: fixture_path NAME builds tests/fixtures/NAME.fixture.sh once per
#          input key into a shared, read-only cache entry, under a host-aware lock, with age and size
#          eviction and an honesty mode that stages only the declared inputs. Each case uses its own
#          cache under a scratch directory. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
LIB="$here/../scripts/lib/input-key.sh"
# spec: scripts/lib/input-key.sh header -- a sourced library cannot name its own file under dash, so
#       the caller says where it lives; the helper:input-key line hashes that file.
INPUT_KEY_LIB="$LIB"; export INPUT_KEY_LIB
unset CC CXX AR NM LIPO LD OTOOL SHIPYARD_KEY_TOOLS SDKROOT CI SHIPYARD_NO_CACHE SHIPYARD_FIXTURE_HONESTY \
  SHIPYARD_FIXTURE_WAIT SHIPYARD_FIXTURE_CAP_KB SHIPYARD_FIXTURE_MAX_AGE_DAYS XDG_CACHE_HOME || true
. "$LIB"

W="$(mktemp -d "${TMPDIR:-/tmp}/input-key-fixture-test.XXXXXX")"
trap 'chmod -R u+rwx "$W" 2>/dev/null; rm -rf "$W"' EXIT
# spec: scripts/lib/input-key.sh fixture_path -- the no-cache and honesty modes leave their directories for the caller, so they go under $W.
mkdir "$W/tmp"; TMPDIR="$W/tmp"; export TMPDIR
CACHE="$W/cache"; SHIPYARD_CACHE_ROOT="$CACHE"; export SHIPYARD_CACHE_ROOT
SHIPYARD_REPO_NAME=fx; export SHIPYARD_REPO_NAME
FDIR="$CACHE/fixtures/fx"
COUNT="$W/count"; export COUNT

fails=0
pass() { printf 'PASS: input-key-fixture: %s\n' "$1"; }
fail() { printf 'FAIL: input-key-fixture: %s\n' "$1"; fails=$((fails + 1)); }
check() { # name, then a command that must succeed
  _n="$1"; shift
  if "$@"; then pass "$_n"; else fail "$_n"; fi
}
same_() { [ "$1" = "$2" ]; }
differ() { [ "$1" != "$2" ]; }
exists() { [ -e "$1" ]; }
absent() { [ ! -e "$1" ]; }
has() { grep -q -F -e "$2" "$1"; }
is_root() { [ "$(id -u)" = 0 ]; }
# platform: a bare "! cmd" is banned by the portability lint, so a refused write is an if.
not_writable() {
  if ( : > "$1/new" ) 2>/dev/null; then rm -f "$1/new"; return 1; fi
  return 0
}
runs() { if [ -f "$COUNT" ]; then wc -l < "$COUNT" | tr -d ' '; else echo 0; fi; }
wipe() { chmod -R u+w "$CACHE" 2>/dev/null || true; rm -rf "$CACHE"; : > "$COUNT"; }
mkfix() { # name, body; the header declares src/*.c
  mkdir -p "$W/r/tests/fixtures"
  { printf '#!/bin/sh\n# inputs: src/*.c\n'; printf '%s\n' "$2"; } > "$W/r/tests/fixtures/$1.fixture.sh"
}
fx() { (cd "$W/r" && fixture_path "$1"); }
keyof() { (cd "$W/r" && input_key "tests/fixtures/$1.fixture.sh"); }
size_kb() { (cd "$FDIR" && du -sk . | awk '{print $1}'); }

mkdir -p "$W/r/src"; echo one > "$W/r/src/a.c"; echo other > "$W/r/other.txt"
: > "$COUNT"

# spec: scripts/lib/input-key.sh fixture_path -- case build-once
mkfix once 'echo x >> "$COUNT"; echo "$TMPDIR" > "$COUNT.tmpdir"; echo "$2" > "$COUNT.out"; echo built > "$2/f"'
p1="$(fx once)"; p2="$(fx once)"
check build-once-same same_ "$p1" "$p2"
check build-once-ran-once same_ "$(runs)" 1
check build-once-built has "$p1/f" built
check build-once-used exists "$p1/.used"
check build-once-stamp-writable [ -w "$p1/.used" ]
if is_root; then pass build-once-readonly-skipped-root; else
  check build-once-dir-readonly not_writable "$p1"
  check build-once-file-readonly [ ! -w "$p1/f" ]
fi
check build-once-tmpdir-beside-out same_ "$(dirname "$(cat "$COUNT.tmpdir")")" "$(dirname "$(cat "$COUNT.out")")"
check build-once-tmp-removed absent "$(cat "$COUNT.out" | sed 's|/out$||')"

# spec: scripts/lib/input-key.sh fixture_path -- case rekey
echo two >> "$W/r/src/a.c"
p3="$(fx once)"
check rekey-new-path differ "$p1" "$p3"
check rekey-ran-twice same_ "$(runs)" 2

# spec: scripts/lib/input-key.sh fixture_path -- case parallel
wipe
mkfix par 'echo x >> "$COUNT"; sleep 1; echo built > "$2/f"'
for i in 1 2 3 4; do fx par > "$W/par.$i" & done
wait
check parallel-ran-once same_ "$(runs)" 1
check parallel-same-1-2 same_ "$(cat "$W/par.1")" "$(cat "$W/par.2")"
check parallel-same-1-3 same_ "$(cat "$W/par.1")" "$(cat "$W/par.3")"
check parallel-same-1-4 same_ "$(cat "$W/par.1")" "$(cat "$W/par.4")"
check parallel-built has "$(cat "$W/par.1")/f" built

# spec: scripts/lib/input-key.sh fixture_path -- case fail
wipe
mkfix bad 'echo x >> "$COUNT"; echo oops-from-fixture; exit 3'
kb="$(keyof bad)"
rc=0; fx bad > "$W/o" 2> "$W/e" || rc=$?
check fail-rc1 same_ "$rc" 1
check fail-no-entry absent "$FDIR/$kb"
check fail-no-lock absent "$FDIR/$kb.lock"
check fail-no-tmp sh -c 'for f in "$1".tmp.*; do [ -e "$f" ] && exit 1; done; exit 0' sh "$FDIR/$kb"
logp="$(head -n 1 "$W/e")"
check fail-log-named exists "$logp"
check fail-log-has-output has "$logp" oops-from-fixture
rc=0; fx bad > "$W/o" 2> "$W/e" || rc=$?
check fail-again-rc1 same_ "$rc" 1
check fail-reran same_ "$(runs)" 2

# spec: scripts/lib/input-key.sh fixture_path -- case stale-lock
wipe
mkfix stale 'echo x >> "$COUNT"; echo built > "$2/f"'
ks="$(keyof stale)"
sh -c 'exit 0' & dp=$!; wait "$dp" || true
mkdir -p "$FDIR/$ks.lock"; echo "$(uname -n):$dp" > "$FDIR/$ks.lock/holder"
rc=0; ps_="$(fx stale 2> "$W/e")" || rc=$?
check stale-lock-rc0 same_ "$rc" 0
check stale-lock-built same_ "$(runs)" 1
check stale-lock-released absent "$FDIR/$ks.lock"

# spec: scripts/lib/input-key.sh fixture_path -- case holder-uname: the host in a holder is
#       uname -n (POSIX), never a hostname command that some hosts lack or answer differently, so a
#       hostname on PATH that disagrees must not stop a dead holder's lock from being broken.
wipe
mkfix hun 'echo x >> "$COUNT"; echo built > "$2/f"'
kh="$(keyof hun)"
mkdir -p "$W/fakebin"; printf '#!/bin/sh\necho not-this-host\n' > "$W/fakebin/hostname"; chmod +x "$W/fakebin/hostname"
sh -c 'exit 0' & dp=$!; wait "$dp" || true
mkdir -p "$FDIR/$kh.lock"; echo "$(uname -n):$dp" > "$FDIR/$kh.lock/holder"
rc=0; ( PATH="$W/fakebin:$PATH"; SHIPYARD_FIXTURE_WAIT=2; export PATH SHIPYARD_FIXTURE_WAIT; fx hun ) > "$W/o" 2> "$W/e" || rc=$?
check holder-uname-broken same_ "$rc" 0
check holder-uname-built same_ "$(runs)" 1

# spec: scripts/lib/input-key.sh fixture_path -- case no-inputs: a fixture keyed on nothing it reads
#       would be reused stale forever, so one with no "# inputs:" line is refused, unbuilt.
wipe
mkdir -p "$W/r/tests/fixtures"
printf '#!/bin/sh\necho x >> "$COUNT"; echo built > "$2/f"\n' > "$W/r/tests/fixtures/noin.fixture.sh"
rc=0; fx noin > "$W/o" 2> "$W/e" || rc=$?
check no-inputs-rc1 same_ "$rc" 1
check no-inputs-named has "$W/e" 'declares no inputs'
check no-inputs-not-built same_ "$(runs)" 0
check no-inputs-no-cache absent "$FDIR"

# spec: scripts/lib/input-key.sh fixture_path -- case foreign-lock
wipe
mkfix foreign 'echo x >> "$COUNT"; echo built > "$2/f"'
kf="$(keyof foreign)"
mkdir -p "$FDIR/$kf.lock"; echo "otherhost:1" > "$FDIR/$kf.lock/holder"
t0="$(date +%s)"
rc=0; ( SHIPYARD_FIXTURE_WAIT=2; export SHIPYARD_FIXTURE_WAIT; fx foreign ) > "$W/o" 2> "$W/e" || rc=$?
t1="$(date +%s)"
check foreign-lock-rc1 same_ "$rc" 1
check foreign-lock-named has "$W/e" otherhost:1
check foreign-lock-prompt [ "$((t1 - t0))" -le 5 ]
check foreign-lock-not-broken exists "$FDIR/$kf.lock"
check foreign-lock-not-built same_ "$(runs)" 0

# spec: scripts/lib/input-key.sh fixture_path -- case evict-age
wipe
mkdir -p "$FDIR/aaaa" "$FDIR/bbbb.lock" "$FDIR/cccc.tmp.x" "$FDIR/dddd"
echo content > "$FDIR/aaaa/f"
for d in aaaa bbbb.lock cccc.tmp.x; do : > "$FDIR/$d/.used"; touch -t 202001010000 "$FDIR/$d/.used"; done
: > "$FDIR/dddd/.used"
chmod -R a-w "$FDIR/aaaa"
mkfix age 'echo built > "$2/f"'
pa="$(fx age)"
check evict-age-old-entry-gone absent "$FDIR/aaaa"
check evict-age-lock-kept exists "$FDIR/bbbb.lock"
check evict-age-tmp-kept exists "$FDIR/cccc.tmp.x"
check evict-age-fresh-kept exists "$FDIR/dddd"
check evict-age-published-kept exists "$pa/f"

# spec: scripts/lib/input-key.sh fixture_path -- case evict-cap
wipe
SHIPYARD_FIXTURE_MAX_AGE_DAYS=100000; export SHIPYARD_FIXTURE_MAX_AGE_DAYS
for n in capa capb capc capd; do mkfix $n 'echo built > "$2/f"; dd if=/dev/zero of="$2/blob" bs=1024 count=64 2>/dev/null'; done
pca="$(fx capa)"; touch -t 202101010000 "$pca/.used"
pcb="$(fx capb)"; touch -t 202201010000 "$pcb/.used"
SHIPYARD_FIXTURE_CAP_KB="$(size_kb)"; export SHIPYARD_FIXTURE_CAP_KB
pcc="$(fx capc)"
check evict-cap-oldest-gone absent "$pca"
check evict-cap-next-kept exists "$pcb"
check evict-cap-published-kept exists "$pcc"
SHIPYARD_FIXTURE_CAP_KB=1
pcd="$(fx capd)"
check evict-cap-all-older-gone sh -c '[ ! -e "$1" ] && [ ! -e "$2" ]' sh "$pcb" "$pcc"
check evict-cap-just-published-stays exists "$pcd/f"
unset SHIPYARD_FIXTURE_CAP_KB SHIPYARD_FIXTURE_MAX_AGE_DAYS

# spec: scripts/lib/input-key.sh ik_evict -- case orphan-*: a build killed without its trap (SIGKILL,
#       a power cut) leaves <key>.tmp.* and maybe <key>.tmp.brk behind; nothing else ever removes
#       them. Old scratch is reclaimed unless its key's lock is held by a live process on this host.
mkorphan() { # path, then "old" to date it 2020; the content is read-only, like a sealed build
  mkdir -p "$1/out/sub"; echo partial > "$1/out/sub/f"; chmod -R a-w "$1/out"
  if [ "${2-}" = old ]; then touch -t 202001010000 "$1"; fi
}
wipe
mkdir -p "$FDIR"
mkorphan "$FDIR/aaaa.tmp.Abc123" old
mkdir "$FDIR/aaaa.tmp.brk"; touch -t 202001010000 "$FDIR/aaaa.tmp.brk"
mkorphan "$FDIR/bbbb.tmp.Young1"
mkorphan "$FDIR/cccc.tmp.Held01" old
mkdir "$FDIR/cccc.lock"; echo "$(uname -n):$$" > "$FDIR/cccc.lock/holder"
sh -c 'exit 0' & dp=$!; wait "$dp" || true
mkorphan "$FDIR/dddd.tmp.Dead01" old
mkdir "$FDIR/dddd.lock"; echo "$(uname -n):$dp" > "$FDIR/dddd.lock/holder"
mkorphan "$FDIR/eeee.tmp.Fore01" old
mkdir "$FDIR/eeee.lock"; echo "otherhost:$$" > "$FDIR/eeee.lock/holder"
mkdir "$FDIR/ffff.tmp.brk"
mkfix orph 'echo built > "$2/f"'
po="$(fx orph)"
check orphan-reclaimed absent "$FDIR/aaaa.tmp.Abc123"
check orphan-reclaimed-brk absent "$FDIR/aaaa.tmp.brk"
check orphan-young-kept exists "$FDIR/bbbb.tmp.Young1/out/sub/f"
check orphan-young-brk-kept exists "$FDIR/ffff.tmp.brk"
check orphan-held-kept exists "$FDIR/cccc.tmp.Held01/out/sub/f"
check orphan-held-lock-kept exists "$FDIR/cccc.lock/holder"
check orphan-dead-holder-reclaimed absent "$FDIR/dddd.tmp.Dead01"
check orphan-foreign-holder-reclaimed absent "$FDIR/eeee.tmp.Fore01"
check orphan-published-kept exists "$po/f"
# spec: scripts/lib/input-key.sh ik_evict -- "old" is SHIPYARD_FIXTURE_WAIT, the time a waiter gives a
#       holder, not a fixed age: with a wait longer than the scratch's age (2020) it stays.
wipe
mkdir -p "$FDIR"
mkorphan "$FDIR/aaaa.tmp.Abc123" old
mkfix orphw 'echo built > "$2/f"'
pw="$( (SHIPYARD_FIXTURE_WAIT=1000000000; export SHIPYARD_FIXTURE_WAIT; fx orphw) )"
check orphan-young-by-wait-kept exists "$FDIR/aaaa.tmp.Abc123/out/sub/f"
check orphan-young-by-wait-published exists "$pw/f"

# platform: date -r SECONDS is BSD's (10.9) and date -d @SECONDS GNU's; GNU reads -r as a file and
#           fails, so it falls through. ago SECONDS prints that long ago in touch -t's local format.
ago() {
  _s=$(( $(date +%s) - $1 ))
  date -r "$_s" +%Y%m%d%H%M.%S 2>/dev/null || date -d "@$_s" +%Y%m%d%H%M.%S
}
# spec: scripts/lib/input-key.sh ik_evict -- case orphan-brk-minutes: the breaker mutex has its own
#       minute, not the wait, so one ten minutes old goes under the default two-hour wait.
wipe
mkdir -p "$FDIR/aaaa.tmp.brk"; touch -t "$(ago 600)" "$FDIR/aaaa.tmp.brk"
mkorphan "$FDIR/bbbb.tmp.Ten001"; touch -t "$(ago 600)" "$FDIR/bbbb.tmp.Ten001"
mkfix orphb 'echo built > "$2/f"'
fx orphb > /dev/null
check orphan-brk-minutes-reclaimed absent "$FDIR/aaaa.tmp.brk"
check orphan-brk-minutes-scratch-kept exists "$FDIR/bbbb.tmp.Ten001/out/sub/f"
# spec: scripts/lib/input-key.sh ik_evict -- case orphan-wait-rounding: the wait in seconds becomes
#       whole minutes rounded up, so scratch younger than the wait is kept whatever find's rounding.
wipe
mkorphan "$FDIR/aaaa.tmp.Three1"; touch -t "$(ago 180)" "$FDIR/aaaa.tmp.Three1"
mkfix orphr 'echo built > "$2/f"'
rc=0; ( SHIPYARD_FIXTURE_WAIT=240; export SHIPYARD_FIXTURE_WAIT; fx orphr ) > /dev/null || rc=$?
check orphan-wait-rounding-240-built same_ "$rc" 0
check orphan-wait-rounding-240-kept exists "$FDIR/aaaa.tmp.Three1/out/sub/f"
wipe
mkorphan "$FDIR/bbbb.tmp.Three2"; touch -t "$(ago 190)" "$FDIR/bbbb.tmp.Three2"
rc=0; ( SHIPYARD_FIXTURE_WAIT=200; export SHIPYARD_FIXTURE_WAIT; fx orphr ) > /dev/null || rc=$?
check orphan-wait-rounding-200-built same_ "$rc" 0
check orphan-wait-rounding-200-kept exists "$FDIR/bbbb.tmp.Three2/out/sub/f"

# spec: scripts/lib/input-key.sh fixture_path -- case orphan-in-flight: a host that cannot see the
#       builder (its holder is on another host) reclaims scratch still being built. The build must
#       not publish what it writes after that (its out recreated by mkdir -p, holding only the rest),
#       so it fails naming the reclaim and publishes nothing.
wipe
mkdir -p "$W/otherbin"; printf '#!/bin/sh\necho otherhost\n' > "$W/otherbin/uname"; chmod +x "$W/otherbin/uname"
FLAG="$W/flag"; export FLAG; rm -f "$FLAG"
mkfix fly 'echo early > "$2/early"; while [ ! -f "$FLAG" ]; do sleep 1; done; mkdir -p "$2/late"; echo late > "$2/late/f"'
kfly="$(keyof fly)"
fx fly > "$W/fly.o" 2> "$W/fly.e" & fp=$!
i=0; while [ "$i" -lt 60 ]; do
  set -- "$FDIR/$kfly".tmp.*/out/early
  if [ -f "$1" ]; then break; fi
  sleep 1; i=$((i + 1))
done
check orphan-in-flight-started exists "$1"
for s in "$FDIR/$kfly".tmp.*; do touch -t 202001010000 "$s"; done
( PATH="$W/otherbin:$PATH"; ik_evict "$FDIR" none ) || true
check orphan-in-flight-reclaimed sh -c 'for f in "$1".tmp.*; do [ -e "$f" ] && exit 1; done; exit 0' sh "$FDIR/$kfly"
: > "$FLAG"
rc=0; wait "$fp" || rc=$?
check orphan-in-flight-rc1 same_ "$rc" 1
check orphan-in-flight-not-published absent "$FDIR/$kfly"
check orphan-in-flight-named has "$W/fly.e" reclaimed
check orphan-in-flight-no-tmp sh -c 'for f in "$1".tmp.*; do [ -e "$f" ] && exit 1; done; exit 0' sh "$FDIR/$kfly"
check orphan-in-flight-lock-released absent "$FDIR/$kfly.lock"
rm -f "$FLAG"

# spec: scripts/lib/input-key.sh ik_evsize -- case orphan-counts-to-cap: scratch that is kept still
#       takes disk, so it counts toward the cap, and published entries go oldest-used first to make
#       room. CAP fits the three entries with half the scratch: over only when the scratch counts,
#       and back under once the oldest entry goes.
wipe
SHIPYARD_FIXTURE_MAX_AGE_DAYS=100000; export SHIPYARD_FIXTURE_MAX_AGE_DAYS
for n in toca tocb tocc; do mkfix $n 'echo built > "$2/f"; dd if=/dev/zero of="$2/blob" bs=1024 count=64 2>/dev/null'; done
ptA="$(fx toca)"; touch -t 202101010000 "$ptA/.used"
ptB="$(fx tocb)"; touch -t 202201010000 "$ptB/.used"
mkdir -p "$FDIR/ffff.tmp.Build1"; dd if=/dev/zero of="$FDIR/ffff.tmp.Build1/blob" bs=1024 count=64 2>/dev/null
kbT="$(du -sk "$FDIR/ffff.tmp.Build1" | awk '{print $1}')"
kbE="$(du -sk "$ptA" | awk '{print $1}')"
kbAB="$(du -sk "$ptA" "$ptB" | awk '{ s += $1 } END { print s }')"
SHIPYARD_FIXTURE_CAP_KB=$((kbAB + kbE + kbT / 2)); export SHIPYARD_FIXTURE_CAP_KB
ptC="$(fx tocc)"
check orphan-counts-to-cap-oldest-gone absent "$ptA"
check orphan-counts-to-cap-next-kept exists "$ptB/f"
check orphan-counts-to-cap-published-kept exists "$ptC/f"
check orphan-counts-to-cap-scratch-kept exists "$FDIR/ffff.tmp.Build1/blob"
unset SHIPYARD_FIXTURE_CAP_KB SHIPYARD_FIXTURE_MAX_AGE_DAYS

# spec: scripts/lib/input-key.sh fixture_lookup -- case lookup-*: the published entry for the current
#       key, or 1 and nothing; never a build, a lock or scratch. A hit stamps .used: seeding a build
#       from the entry is a use, and an unstamped entry would age out while still being seeded from.
wipe
mkfix look 'echo x >> "$COUNT"; echo built > "$2/f"'
kl="$(keyof look)"
lk() { (cd "$W/r" && fixture_lookup "$1"); }
rc=0; lm="$(lk look 2> "$W/e")" || rc=$?
check lookup-miss-rc1 same_ "$rc" 1
check lookup-miss-silent same_ "$lm" ""
check lookup-no-build same_ "$(runs)" 0
check lookup-no-build-no-cache absent "$CACHE/fixtures"
mkdir -p "$FDIR"
rc=0; lm="$(lk look 2> "$W/e")" || rc=$?
check lookup-miss-again-rc1 same_ "$rc" 1
check lookup-no-build-no-lock absent "$FDIR/$kl.lock"
check lookup-no-build-no-tmp sh -c 'for f in "$1".tmp.*; do [ -e "$f" ] && exit 1; done; exit 0' sh "$FDIR/$kl"
check lookup-no-build-no-entry absent "$FDIR/$kl"
pl="$(fx look)"
touch -t 202001010000 "$pl/.used"
rc=0; lh="$(lk look)" || rc=$?
check lookup-hit-rc0 same_ "$rc" 0
check lookup-hit-path same_ "$lh" "$pl"
check lookup-stamps-used sh -c '[ -n "$(find "$1" -mmin -10)" ]' sh "$pl/.used"
check lookup-hit-no-build same_ "$(runs)" 1
for v in CI=true SHIPYARD_NO_CACHE=1 SHIPYARD_FIXTURE_HONESTY=1; do
  rc=0; lo="$( (export "$v"; lk look) )" || rc=$?
  check "lookup-off-${v%%=*}" sh -c '[ "$1" -eq 1 ] && [ -z "$2" ]' sh "$rc" "$lo"
done
check lookup-off-no-build same_ "$(runs)" 1


# spec: scripts/lib/input-key.sh fixture_path -- case partial-lock
wipe
mkfix part 'echo x >> "$COUNT"; echo built > "$2/f"'
kp="$(keyof part)"
mkdir -p "$FDIR/$kp.lock"; echo "$(uname -n):" > "$FDIR/$kp.lock/holder"
t0="$(date +%s)"
rc=0; ( SHIPYARD_FIXTURE_WAIT=2; export SHIPYARD_FIXTURE_WAIT; fx part ) > "$W/o" 2> "$W/e" || rc=$?
check partial-lock-fresh-is-waited-for same_ "$rc" 1
check partial-lock-fresh-kept exists "$FDIR/$kp.lock"
touch -t 202001010000 "$FDIR/$kp.lock"
rc=0; ( SHIPYARD_FIXTURE_WAIT=2; export SHIPYARD_FIXTURE_WAIT; fx part ) > "$W/o" 2> "$W/e" || rc=$?
check partial-lock-old-broken same_ "$rc" 0
check partial-lock-old-built same_ "$(runs)" 1

# spec: scripts/lib/input-key.sh ik_lock_break -- case break-race: a break mutex left by a dead breaker
#       is cleared when old, and held while fresh
wipe
mkfix brk 'echo x >> "$COUNT"; echo built > "$2/f"'
kk="$(keyof brk)"
sh -c 'exit 0' & dp=$!; wait "$dp" || true
mkdir -p "$FDIR/$kk.lock" "$FDIR/$kk.tmp.brk"; echo "$(uname -n):$dp" > "$FDIR/$kk.lock/holder"
rc=0; ( SHIPYARD_FIXTURE_WAIT=2; export SHIPYARD_FIXTURE_WAIT; fx brk ) > "$W/o" 2> "$W/e" || rc=$?
check break-race-fresh-mutex-waited-for same_ "$rc" 1
touch -t 202001010000 "$FDIR/$kk.tmp.brk"
rc=0; ( SHIPYARD_FIXTURE_WAIT=2; export SHIPYARD_FIXTURE_WAIT; fx brk ) > "$W/o" 2> "$W/e" || rc=$?
check break-race-old-mutex-cleared same_ "$rc" 0
check break-race-mutex-gone absent "$FDIR/$kk.tmp.brk"
# spec: scripts/lib/input-key.sh ik_lock_break -- a lock that is live when the breaker looks again
#       (it was retaken after the caller read a dead holder) must stay
mkdir -p "$FDIR/live.lock"; echo "$(uname -n):$$" > "$FDIR/live.lock/holder"
(ik_lock_break "$FDIR/live.lock" "$(uname -n):$dp" "$(uname -n)") || true
check break-race-live-lock-kept exists "$FDIR/live.lock"
(ik_lock_break "$FDIR/live.lock" "$(uname -n):$$" "$(uname -n)") || true
check break-race-live-lock-still-kept exists "$FDIR/live.lock"
rm -rf "$FDIR/live.lock"

# spec: scripts/lib/input-key.sh fixture_path -- case lost-lock: a lock retaken mid-build is not published
#       over and not released
wipe
mkfix lost 'echo x >> "$COUNT"; echo other:9 > "$LOCKH"; echo built > "$2/f"'
kl="$(keyof lost)"; LOCKH="$FDIR/$kl.lock/holder"; export LOCKH
rc=0; fx lost > "$W/o" 2> "$W/e" || rc=$?
check lost-lock-rc1 same_ "$rc" 1
check lost-lock-named has "$W/e" "lost"
check lost-lock-not-published absent "$FDIR/$kl"
check lost-lock-successor-kept has "$FDIR/$kl.lock/holder" other:9
check lost-lock-no-tmp sh -c 'for f in "$1".tmp.*; do [ -e "$f" ] && exit 1; done; exit 0' sh "$FDIR/$kl"

# spec: scripts/lib/input-key.sh fixture_path -- case no-cache
wipe
mkfix nc 'echo x >> "$COUNT"; echo built > "$2/f"'
n1="$(SHIPYARD_NO_CACHE=1 fx nc)"; n2="$(SHIPYARD_NO_CACHE=1 fx nc)"
check no-cache-fresh differ "$n1" "$n2"
check no-cache-ran-twice same_ "$(runs)" 2
check no-cache-built has "$n1/f" built
check no-cache-cache-untouched absent "$CACHE/fixtures"

# spec: scripts/lib/input-key.sh fixture_path -- case honesty
wipe
mkfix hok 'cat "$1/src/a.c" > "$2/copy"'
mkfix hbad 'cat "$1/other.txt" > "$2/o"'
rc=0; ho="$(SHIPYARD_FIXTURE_HONESTY=1 fx hok 2> "$W/e")" || rc=$?
check honesty-ok-rc0 same_ "$rc" 0
check honesty-ok-built exists "$ho/copy"
rc=0; ( SHIPYARD_FIXTURE_HONESTY=1; export SHIPYARD_FIXTURE_HONESTY; fx hbad ) > "$W/o" 2> "$W/e" || rc=$?
check honesty-undeclared-fails same_ "$rc" 1
rc=0; hn="$(fx hbad 2> "$W/e")" || rc=$?
check honesty-off-undeclared-succeeds same_ "$rc" 0
check honesty-cache-untouched-by-honesty absent "$FDIR/$(keyof hok)"
mkfix hrel 'cat other.txt > "$2/o"'
rc=0; ( SHIPYARD_FIXTURE_HONESTY=1; export SHIPYARD_FIXTURE_HONESTY; fx hrel ) > "$W/o" 2> "$W/e" || rc=$?
check honesty-undeclared-relative-fails same_ "$rc" 1
rc=0; hr="$(fx hrel 2> "$W/e")" || rc=$?
check honesty-off-relative-succeeds same_ "$rc" 0

# spec: scripts/lib/input-key.sh fixture_path -- case ci
wipe
mkfix ci 'echo x >> "$COUNT"; echo built > "$2/f"'
c1="$(CI=true fx ci)"; c2="$(CI=true fx ci)"
check ci-reuses-within-run same_ "$c1" "$c2"
check ci-ran-once same_ "$(runs)" 1

# spec: scripts/lib/input-key.sh ik_cache_root, ik_repo_name -- shared with the pass records
check cache-root-default same_ "$(unset SHIPYARD_CACHE_ROOT XDG_CACHE_HOME; HOME=/h; ik_cache_root)" /h/.cache/mavergreen
check cache-root-xdg same_ "$(unset SHIPYARD_CACHE_ROOT; XDG_CACHE_HOME=/x; ik_cache_root)" /x/mavergreen
mkdir -p "$W/Wt"
(cd "$W/Wt" && git init -q . && git remote add origin 'git@example.com:org/Named.git') || exit 1
check repo-name-remote same_ "$(cd "$W/Wt" && unset SHIPYARD_REPO_NAME; ik_repo_name)" Named
mkdir -p "$W/Plain"
(cd "$W/Plain" && git init -q .) || exit 1
check repo-name-toplevel same_ "$(cd "$W/Plain" && unset SHIPYARD_REPO_NAME; ik_repo_name)" Plain
check repo-name-env same_ "$(ik_repo_name)" fx

[ "$fails" -eq 0 ]
