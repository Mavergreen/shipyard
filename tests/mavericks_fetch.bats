#!/usr/bin/env bats
# platform: host-agnostic
# platform: tests for scripts/mavericks_fetch.sh run with no network -- a local fixture tarball is served via a file:// URL.

setup() {
  . "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh"
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/shipyard_fetch_test.XXXXXX")"
  mkdir -p "$WORK/stage/payload"
  echo hello > "$WORK/stage/payload/file.txt"
  ( cd "$WORK/stage" && tar cf "$WORK/fixture.tar" payload ) || return 1
  SHA="$(shasum -a 256 "$WORK/fixture.tar" | awk '{print $1}')"
  URL="file://$WORK/fixture.tar"
  CACHE="$WORK/cache"
}

teardown() { rm -rf "$WORK"; }

@test "happy path: verifies and extracts the member" {
  run shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -eq 0 ]
  [ -f "$CACHE/payload/file.txt" ]
}

@test "checksum mismatch: aborts non-zero and does not extract" {
  BAD=0000000000000000000000000000000000000000000000000000000000000000
  run shipyard_fetch_pinned "$URL" "$BAD" "$CACHE" fixture.tar payload
  [ "$status" -ne 0 ]
  [ ! -e "$CACHE/payload/file.txt" ]
}

@test "cache-hit: second call does not re-download (bogus URL still succeeds)" {
  run shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -eq 0 ]
  run shipyard_fetch_pinned "file:///no/such/file.tar" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -eq 0 ]
  [ -f "$CACHE/payload/file.txt" ]
}

@test "failed download leaves no poisoned cache (retry after a bad URL succeeds)" {
  run shipyard_fetch_pinned "file:///no/such/file.tar" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -ne 0 ]
  [ ! -f "$CACHE/fixture.tar" ]
  run shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -eq 0 ]
  [ -f "$CACHE/payload/file.txt" ]
}

@test "checksum mismatch: the bad tarball is not kept, so the next run can succeed" {
  # platform: a download that went bad (truncated, a captive portal's HTML) sits in the cache
  #           under the tarball's name; kept, it would fail every later run without re-downloading.
  mkdir -p "$CACHE"
  echo "not the tarball" > "$CACHE/fixture.tar"
  run shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -ne 0 ]
  [ ! -e "$CACHE/fixture.tar" ]
  run shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar payload
  [ "$status" -eq 0 ]
  [ -f "$CACHE/payload/file.txt" ]
}

@test "an extract that fails part-way leaves no partial tree to be trusted later" {
  # platform: a verified tarball cut off inside its second member: tar extracts the first member,
  #           then fails -- the shape of an extract interrupted mid-way.
  mkdir -p "$WORK/stage2/payload"
  echo first > "$WORK/stage2/payload/a.txt"
  head -c 65536 /dev/zero > "$WORK/stage2/payload/b.bin"
  ( cd "$WORK/stage2" && tar cf "$WORK/whole.tar" payload/a.txt payload/b.bin ) || return 1
  head -c 10240 "$WORK/whole.tar" > "$WORK/cut.tar"
  CUTSHA="$(shasum -a 256 "$WORK/cut.tar" | awk '{print $1}')"
  run shipyard_fetch_pinned "file://$WORK/cut.tar" "$CUTSHA" "$CACHE" cut.tar
  [ "$status" -ne 0 ]
  [ ! -e "$CACHE/payload" ]
  [ -z "$(find "$CACHE" -mindepth 1 ! -name cut.tar)" ]
}

@test "shipyard_fetch_verified verifies without extracting, and a mismatch says what it got" {
  run shipyard_fetch_verified "$URL" "$SHA" "$CACHE" fixture.tar
  [ "$status" -eq 0 ]
  [ -f "$CACHE/fixture.tar" ]
  [ ! -e "$CACHE/payload" ]
  BAD=0000000000000000000000000000000000000000000000000000000000000000
  run shipyard_fetch_verified "$URL" "$BAD" "$CACHE" fixture.tar
  [ "$status" -ne 0 ]
  [[ "$output" == *"is sha256 $SHA, not the pinned $BAD"* ]] || false
  [ ! -e "$CACHE/fixture.tar" ]
}

dir_fixture() {
  mkdir -p "$WORK/dstage/d"
  echo hello > "$WORK/dstage/d/f"
  ( cd "$WORK/dstage" && tar cf "$WORK/fixture.tar" d ) || return 1
  SHA="$(shasum -a 256 "$WORK/fixture.tar" | awk '{print $1}')"
}

@test "a verified fetch keeps the same bytes a concurrent fetch published first" {
  mkdir -p "$CACHE"
  shipyard_curl() { cp "${2#file://}" "$3"; cp "$WORK/fixture.tar" "$CACHE/fixture.tar"; ls -i "$CACHE/fixture.tar" | awk '{print $1}' > "$WORK/inode"; }
  run shipyard_fetch_verified "$URL" "$SHA" "$CACHE" fixture.tar
  [ "$status" -eq 0 ]
  [ "$(ls -i "$CACHE/fixture.tar" | awk '{print $1}')" = "$(cat "$WORK/inode")" ]
  [ -z "$(ls -A "$CACHE" | grep -v '^fixture.tar$')" ]
}

@test "a verified fetch replaces different bytes a concurrent fetch left first" {
  mkdir -p "$CACHE"
  shipyard_curl() { cp "${2#file://}" "$3"; echo corrupt > "$CACHE/fixture.tar"; }
  run shipyard_fetch_verified "$URL" "$SHA" "$CACHE" fixture.tar
  [ "$status" -eq 0 ]
  cmp -s "$CACHE/fixture.tar" "$WORK/fixture.tar"
  [ -z "$(ls -A "$CACHE" | grep -v '^fixture.tar$')" ]
}

@test "publish keeps an entry that appeared first" {
  dir_fixture
  mkdir -p "$CACHE/d"
  : > "$CACHE/d/marker"
  x="$(shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar d)"
  [ -d "$x" ]
  shipyard_fetch_publish "$CACHE" "$x"
  [ -f "$CACHE/d/marker" ]
  [ ! -e "$CACHE/d/d" ]
  [ ! -e "$x" ]
  [ -z "$(find "$CACHE" -name '.mav-extract.*')" ]
}

@test "publish with an empty extract dir returns non-zero and moves nothing" {
  mkdir -p "$CACHE"
  : > "$CACHE/keep"
  run shipyard_fetch_publish "$CACHE" ""
  [ "$status" -ne 0 ]
  [ "$(ls -A "$CACHE")" = "keep" ]
}

@test "two concurrent shipyard_fetch_pinned calls into an empty cache" {
  dir_fixture
  ( shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar d ) & p1=$!
  ( shipyard_fetch_pinned "$URL" "$SHA" "$CACHE" fixture.tar d ) & p2=$!
  s1=0; s2=0
  wait "$p1" || s1=$?
  wait "$p2" || s2=$?
  [ "$s1" -eq 0 ]
  [ "$s2" -eq 0 ]
  [ -f "$CACHE/d/f" ]
  [ ! -e "$CACHE/d/d" ]
  [ -z "$(find "$CACHE" -mindepth 1 -name '.*')" ]
}

@test "a held lock times out naming the lock" {
  dir_fixture
  x="$(shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar d)"
  : > "$CACHE/.mav-publish.lock"
  SHIPYARD_FETCH_LOCK_TRIES=2 run shipyard_fetch_publish "$CACHE" "$x"
  [ "$status" -eq 1 ]
  [[ "$output" == *".mav-publish.lock held"* ]] || false
  [ -f "$CACHE/.mav-publish.lock" ]
}

@test "a failing mv under set -e still releases the publish lock" {
  # platform: callers run under `set -e`; a bare failing mv would kill them while they hold the lock,
  #           and every later fetch into that cache would wait out the lock and fail.
  dir_fixture
  x="$(shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar d)"
  run sh -ec '. "$1/scripts/mavericks_fetch.sh"; mv() { return 1; }; shipyard_fetch_publish "$2" "$3"' \
    sh "$BATS_TEST_DIRNAME/.." "$CACHE" "$x"
  [ "$status" -ne 0 ]
  [ ! -e "$CACHE/.mav-publish.lock" ]
}

# platform: MAVERGREEN_PROGRESS=1 adds stderr progress; bats has no terminal, so these cover the
#           non-terminal path (whole lines, no \r) and the unset default.
@test "default output is byte-identical" {
  unset MAVERGREEN_PROGRESS
  x="$(shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar payload 2>"$WORK/err")"
  [ "$x" = "$(printf '%s' "$x" | head -n 1)" ]
  [[ "$x" == "$CACHE"/.mav-extract.* ]] || false
  [[ "$(cat "$WORK/err")" == "$CACHE/.fixture.tar."??????": OK" ]] || false
  [ "$(wc -l < "$WORK/err" | tr -d ' ')" -eq 1 ]
  x="$(shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar payload 2>"$WORK/err")"
  [ "$(cat "$WORK/err")" = "$CACHE/fixture.tar: OK" ]
}

@test "progress, not a terminal: one line per stage" {
  MAVERGREEN_PROGRESS=1 shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar payload 2>"$WORK/err" >/dev/null
  printf 'shipyard_fetch: downloading fixture.tar\nshipyard_fetch: downloaded fixture.tar\nshipyard_fetch: verified fixture.tar\nshipyard_fetch: unpacking fixture.tar\n' > "$WORK/want"
  cmp "$WORK/want" "$WORK/err"
}

@test "progress, cached tarball: no download lines" {
  shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar payload >/dev/null 2>&1
  MAVERGREEN_PROGRESS=1 shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar payload 2>"$WORK/err" >/dev/null
  printf 'shipyard_fetch: verified fixture.tar\nshipyard_fetch: unpacking fixture.tar\n' > "$WORK/want"
  cmp "$WORK/want" "$WORK/err"
}

@test "progress does not change stdout" {
  x="$(MAVERGREEN_PROGRESS=1 shipyard_fetch_extract "$URL" "$SHA" "$CACHE" fixture.tar payload 2>/dev/null)"
  [[ "$x" == "$CACHE"/.mav-extract.?????? ]] || false
  [ -f "$x/payload/file.txt" ]
}


# platform: runs one fetch under the given script and prints "status", stdout and stderr to files in
#           $WORK/$1, with the cache path and mktemp suffixes normalised so two runs compare byte for byte.
fetch_capture() {   # fetch_capture NAME SCRIPT FUNC SHA [ENV=VAL...]
  _n=$1; _s=$2; _f=$3; _h=$4; shift 4
  mkdir -p "$WORK/$_n"
  _rc=0
  env "$@" sh -c '. "$1"; "$2" "$3" "$4" "$5" fixture.tar payload' x "$_s" "$_f" "$URL" "$_h" "$WORK/$_n/cache" \
    >"$WORK/$_n/out" 2>"$WORK/$_n/err" || _rc=$?
  echo $_rc > "$WORK/$_n/status"
  sed -e "s|$WORK/$_n/cache|CACHE|g" -e 's|\.mav-extract\.[A-Za-z0-9]*|.mav-extract.X|g' \
      -e 's|\(\.fixture\.tar\)\.[A-Za-z0-9]\{6\}|\1.X|g' "$WORK/$_n/out" > "$WORK/$_n/out.n"
  sed -e "s|$WORK/$_n/cache|CACHE|g" -e 's|\.mav-extract\.[A-Za-z0-9]*|.mav-extract.X|g' \
      -e 's|\(\.fixture\.tar\)\.[A-Za-z0-9]\{6\}|\1.X|g' "$WORK/$_n/err" > "$WORK/$_n/err.n"
}

BAD0=0000000000000000000000000000000000000000000000000000000000000000

@test "default mismatch output is byte-identical to the original script's, but for the shipyard_fetch: prefix" {
  cp "$BATS_TEST_DIRNAME/fixtures/mavericks_fetch/a5c3e3d.sh" "$WORK/orig.sh"
  fetch_capture old "$WORK/orig.sh" mav_fetch_extract "$BAD0" -u MAVERGREEN_PROGRESS
  fetch_capture new "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" shipyard_fetch_extract "$BAD0" -u MAVERGREEN_PROGRESS
  sed 's/^mav_fetch: /shipyard_fetch: /' "$WORK/old/err.n" > "$WORK/old/err.renamed" && mv "$WORK/old/err.renamed" "$WORK/old/err.n"
  [ "$(cat "$WORK/new/status")" -ne 0 ]
  [ "$(cat "$WORK/old/status")" = "$(cat "$WORK/new/status")" ]
  [ -s "$WORK/new/err.n" ]
  cmp "$WORK/old/err.n" "$WORK/new/err.n"
  cmp "$WORK/old/out.n" "$WORK/new/out.n"
  [ ! -s "$WORK/new/out" ]
}

@test "a value other than 1 leaves output unchanged, on success and on mismatch" {
  S="$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh"
  fetch_capture u "$S" shipyard_fetch_extract "$SHA" -u MAVERGREEN_PROGRESS
  fetch_capture um "$S" shipyard_fetch_extract "$BAD0" -u MAVERGREEN_PROGRESS
  for v in 0 yes "" 11; do
    fetch_capture v "$S" shipyard_fetch_extract "$SHA" MAVERGREEN_PROGRESS="$v"
    cmp "$WORK/u/err.n" "$WORK/v/err.n"; cmp "$WORK/u/out.n" "$WORK/v/out.n"
    [ "$(cat "$WORK/v/status")" -eq 0 ]
    rm -rf "$WORK/v"
    fetch_capture vm "$S" shipyard_fetch_extract "$BAD0" MAVERGREEN_PROGRESS="$v"
    cmp "$WORK/um/err.n" "$WORK/vm/err.n"; cmp "$WORK/um/out.n" "$WORK/vm/out.n"
    [ "$(cat "$WORK/vm/status")" -ne 0 ]
    rm -rf "$WORK/vm"
  done
}

@test "progress: a mismatch fails and its message is the default one after the download lines" {
  S="$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh"
  fetch_capture d "$S" shipyard_fetch_extract "$BAD0" -u MAVERGREEN_PROGRESS
  fetch_capture p "$S" shipyard_fetch_extract "$BAD0" MAVERGREEN_PROGRESS=1
  [ "$(cat "$WORK/p/status")" -ne 0 ]
  { printf "shipyard_fetch: downloading fixture.tar\nshipyard_fetch: downloaded fixture.tar\n"; cat "$WORK/d/err.n"; } > "$WORK/p/want"
  cmp "$WORK/p/want" "$WORK/p/err.n"
  cmp "$WORK/d/out.n" "$WORK/p/out.n"
  run grep -c 'OK$\|verified' "$WORK/p/err"
  [ "$output" = 0 ]
}

@test "progress, not a terminal: a failed download says why, and the default stays silent" {
  S="$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh"
  NOPE="file://$WORK/no-such-file.tar"
  rc=0
  sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" fixture.tar' x "$S" "$NOPE" "$SHA" "$CACHE" 2>"$WORK/derr" || rc=$?
  [ "$rc" -ne 0 ]
  [ ! -s "$WORK/derr" ]
  rc=0
  MAVERGREEN_PROGRESS=1 sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" fixture.tar' x "$S" "$NOPE" "$SHA" "$CACHE" \
    2>"$WORK/err" || rc=$?
  [ "$rc" -ne 0 ]
  [ "$(head -n 1 "$WORK/err")" = "shipyard_fetch: downloading fixture.tar" ]
  grep -q '^curl: ([0-9]*) ' "$WORK/err"
  run grep -c 'downloaded' "$WORK/err"
  [ "$output" = 0 ]
}

@test "progress: a failed check's message keeps a backslash in the cache path" {
  S="$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh"
  C="$WORK/back\\cslash"
  rc=0
  MAVERGREEN_PROGRESS=1 sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" fixture.tar' x "$S" "$URL" "$BAD0" "$C" \
    2>"$WORK/err" || rc=$?
  [ "$rc" -ne 0 ]
  grep -qF 'back\cslash/.fixture.tar.' "$WORK/err"
  grep -q 'FAILED' "$WORK/err"
}

# platform: shipyard_curl's tests put a stub curl first on PATH. Each line of $WORK/stub/plan is one
#           attempt's "<curl exit> <http code>"; a failing attempt writes a partial body, a passing
#           one writes $WORK/stub/body. Every call's arguments land in $WORK/stub/calls.
stub_curl() {   # stub_curl "<exit> <http>"...
  mkdir -p "$WORK/stub"
  printf '%s\n' "$@" > "$WORK/stub/plan"
  printf 'the body\n' > "$WORK/stub/body"
  : > "$WORK/stub/calls"
  cat > "$WORK/stub/curl" <<'STUB'
#!/bin/sh
n=$(( $(wc -l < "$STUB_DIR/calls") + 1 ))
printf '%s\n' "$*" >> "$STUB_DIR/calls"
out=; hdr=
while [ $# -gt 0 ]; do
  case $1 in -o) out=$2; shift ;; -D) hdr=$2; shift ;; esac
  shift
done
line=$(sed -n "${n}p" "$STUB_DIR/plan")
rc=${line%% *}; http=${line#* }
if [ "$rc" = 0 ]; then cat "$STUB_DIR/body" > "$out"; else printf 'partial' > "$out"; fi
if [ -n "$hdr" ]; then
  if [ -f "$STUB_DIR/hdr.$n" ]; then cat "$STUB_DIR/hdr.$n" > "$hdr"; else printf 'HTTP/1.1 %s\r\n\r\n' "$http" > "$hdr"; fi
fi
printf '%s' "$http"
exit "$rc"
STUB
  chmod +x "$WORK/stub/curl"
}

SURL=https://example.invalid/x.tar

sc() {   # sc [ENV=VAL...] -- ARGS: shipyard_curl ARGS under sh; sets rc, $WORK/out and $WORK/err
  _env=
  while [ "$1" != -- ]; do _env="$_env $1"; shift; done; shift
  rc=0
  env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 $_env \
    sh -c '. "$1"; shift; shipyard_curl "$@"' x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$@" \
    >"$WORK/out" 2>"$WORK/err" || rc=$?
}

calls() { wc -l < "$WORK/stub/calls" | tr -d ' '; }

@test "shipyard_curl: a reset twice, then success, passes with two retry lines" {
  stub_curl "56 000" "56 000" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(cat "$WORK/x.tar")" = "the body" ]
  [ -z "$(ls "$WORK" | grep '^x\.tar\.part')" ]
  [ ! -s "$WORK/out" ]
  printf 'shipyard_curl: %s: curl exit 56; retry 1 of 7 in 2s\nshipyard_curl: %s: curl exit 56; retry 2 of 7 in 4s\n' "$SURL" "$SURL" > "$WORK/want"
  cmp "$WORK/want" "$WORK/err"
  [ "$(calls)" -eq 3 ]
  grep -qE -- "-fL -sS --connect-timeout 20 --speed-limit 1024 --speed-time 60 -H Cache-Control: no-cache -D $WORK/x.tar.hdr.[A-Za-z0-9]+ -w %\\{http_code\\} %\\{url_effective\\} -o $WORK/x.tar.part.[A-Za-z0-9]+ $SURL\$" "$WORK/stub/calls"
  run grep -c -- ' -C ' "$WORK/stub/calls"
  [ "$output" = 0 ]
}

@test "shipyard_curl: another fetch's OUT.part is never touched" {
  stub_curl "56 000" "0 200"
  printf 'theirs\n' > "$WORK/x.tar.part"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(cat "$WORK/x.tar")" = "the body" ]
  [ "$(cat "$WORK/x.tar.part")" = "theirs" ]
  run grep -c -- "-o $WORK/x.tar.part " "$WORK/stub/calls"
  [ "$output" = 0 ]
}

@test "shipyard_curl: a 404 fails at once, with no retry and no file" {
  stub_curl "22 404"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 22 ]
  [ "$(calls)" -eq 1 ]
  run grep -c retry "$WORK/err"
  [ "$output" = 0 ]
  [ ! -e "$WORK/x.tar" ]
  [ -z "$(ls "$WORK" | grep '^x\.tar\.part')" ]
}

@test "shipyard_curl: a reset seven times fails after seven tries, backing off 2, 4, 8, 16, 32, 60s" {
  stub_curl "56 000" "56 000" "56 000" "56 000" "56 000" "56 000" "56 000" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 56 ]
  [ "$(calls)" -eq 7 ]
  n=0
  for w in 2 4 8 16 32 60; do
    n=$((n + 1))
    grep -qx "shipyard_curl: $SURL: curl exit 56; retry $n of 7 in ${w}s" "$WORK/err"
  done
  [ "$(tail -n 1 "$WORK/err")" = "shipyard_curl: $SURL: curl exit 56; giving up after 7 tries" ]
  [ "$(wc -l < "$WORK/err" | tr -d ' ')" -eq 7 ]
  [ ! -e "$WORK/x.tar" ]
  [ -z "$(ls "$WORK" | grep '^x\.tar\.part')" ]
}

@test "shipyard_curl: six 504s then a 200 passes; seven 504s fail" {
  stub_curl "22 504" "22 504" "22 504" "22 504" "22 504" "22 504" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 7 ]
  [ "$(cat "$WORK/x.tar")" = "the body" ]
  stub_curl "22 504" "22 504" "22 504" "22 504" "22 504" "22 504" "22 504" "0 200"
  sc -- "$SURL" "$WORK/x.tar.2"
  [ "$rc" -eq 22 ]
  [ "$(calls)" -eq 7 ]
  [ "$(tail -n 1 "$WORK/err")" = "shipyard_curl: $SURL: HTTP 504; giving up after 7 tries" ]
  [ ! -e "$WORK/x.tar.2" ]
}

@test "shipyard_curl: SHIPYARD_FETCH_TRIES bounds the attempts" {
  stub_curl "56 000" "56 000" "0 200"
  sc SHIPYARD_FETCH_TRIES=2 -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 56 ]
  [ "$(calls)" -eq 2 ]
  sc SHIPYARD_FETCH_TRIES=none -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 2 ]
}

@test "shipyard_curl: HTTP 503 and 429 are retried, and then the download passes" {
  stub_curl "22 503" "22 429" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 3 ]
  grep -qx "shipyard_curl: $SURL: HTTP 503; retry 1 of 7 in 2s" "$WORK/err"
  grep -qx "shipyard_curl: $SURL: HTTP 429; retry 2 of 7 in 15s" "$WORK/err"
  [ "$(cat "$WORK/x.tar")" = "the body" ]
}

hdr() {   # hdr N LINE...: the response headers curl's attempt N dumps, one CRLF line each
  _n=$1; shift
  : > "$WORK/stub/hdr.$_n"
  for _l in "$@"; do printf '%s\r\n' "$_l" >> "$WORK/stub/hdr.$_n"; done
}

@test "shipyard_curl: a 429 waits the seconds its Retry-After gives" {
  stub_curl "22 429" "0 200"
  hdr 1 "HTTP/1.1 429 Too Many Requests" "Retry-After: 42" ""
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 2 ]
  grep -qx "shipyard_curl: $SURL: HTTP 429, Retry-After 42s; retry 1 of 7 in 42s" "$WORK/err"
  [ "$(cat "$WORK/x.tar")" = "the body" ]
  [ -z "$(ls "$WORK" | grep '\.hdr\.')" ]
}

@test "shipyard_curl: a 429 with no Retry-After backs off from 15s, doubling" {
  stub_curl "22 429" "22 429" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  printf 'shipyard_curl: %s: HTTP 429; retry 1 of 7 in 15s\nshipyard_curl: %s: HTTP 429; retry 2 of 7 in 30s\n' "$SURL" "$SURL" > "$WORK/want"
  cmp "$WORK/want" "$WORK/err"
}

@test "shipyard_curl: a 429 that never clears waits 15, 30, 60, 120, 240 and 300s, then gives up" {
  stub_curl "22 429" "22 429" "22 429" "22 429" "22 429" "22 429" "22 429"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 22 ]
  [ "$(calls)" -eq 7 ]
  [ "$(grep -o 'in [0-9]*s$' "$WORK/err" | tr '\n' ' ')" = "in 15s in 30s in 60s in 120s in 240s in 300s " ]
  grep -qx "shipyard_curl: $SURL: HTTP 429; giving up after 7 tries" "$WORK/err"
}

@test "shipyard_curl: a Retry-After above 300s waits 300s" {
  stub_curl "22 429" "0 200"
  hdr 1 "HTTP/1.1 429 Too Many Requests" "retry-after: 3600" ""
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  grep -qx "shipyard_curl: $SURL: HTTP 429, Retry-After 3600s; retry 1 of 7 in 300s" "$WORK/err"
}

@test "shipyard_curl: a Retry-After of 0 waits 1s" {
  stub_curl "22 429" "0 200"
  hdr 1 "HTTP/1.1 429 Too Many Requests" "Retry-After: 0" ""
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  grep -qx "shipyard_curl: $SURL: HTTP 429, Retry-After 0s; retry 1 of 7 in 1s" "$WORK/err"
}

@test "shipyard_curl: a Retry-After date is not read, so the 429 backs off from 15s" {
  stub_curl "22 429" "0 200"
  hdr 1 "HTTP/1.1 429 Too Many Requests" "Retry-After: Wed, 23 Dec 2026 07:00:00 GMT" ""
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  grep -qx "shipyard_curl: $SURL: HTTP 429; retry 1 of 7 in 15s" "$WORK/err"
}

@test "shipyard_curl: only the last response's Retry-After counts, not a redirect's" {
  stub_curl "22 429" "22 429" "0 200"
  hdr 1 "HTTP/1.1 302 Found" "Retry-After: 99" "Location: https://cdn.example.invalid/x.tar" "" \
        "HTTP/1.1 429 Too Many Requests" ""
  hdr 2 "HTTP/1.1 302 Found" "Location: https://cdn.example.invalid/x.tar" "" \
        "HTTP/1.1 429 Too Many Requests" "Retry-After: 7" ""
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  grep -qx "shipyard_curl: $SURL: HTTP 429; retry 1 of 7 in 15s" "$WORK/err"
  grep -qx "shipyard_curl: $SURL: HTTP 429, Retry-After 7s; retry 2 of 7 in 7s" "$WORK/err"
}

@test "shipyard_curl: a Retry-After on a 503 is not a 429, so it keeps the 2s schedule" {
  stub_curl "22 503" "22 429" "22 503" "0 200"
  hdr 1 "HTTP/1.1 503 Service Unavailable" "Retry-After: 120" ""
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  printf 'shipyard_curl: %s: HTTP 503; retry 1 of 7 in 2s\nshipyard_curl: %s: HTTP 429; retry 2 of 7 in 15s\nshipyard_curl: %s: HTTP 503; retry 3 of 7 in 4s\n' "$SURL" "$SURL" "$SURL" > "$WORK/want"
  cmp "$WORK/want" "$WORK/err"
}

@test "shipyard_curl: a 429 to stdout honours Retry-After and prints the body once" {
  stub_curl "22 429" "0 200"
  hdr 1 "HTTP/1.1 429 Too Many Requests" "Retry-After: 5" ""
  sc -- "$SURL" -
  [ "$rc" -eq 0 ]
  [ "$(cat "$WORK/out")" = "the body" ]
  grep -qx "shipyard_curl: $SURL: HTTP 429, Retry-After 5s; retry 1 of 7 in 5s" "$WORK/err"
}

@test "shipyard_curl: HTTP 618 and 408 are retried, and then the download passes" {
  stub_curl "22 618" "22 408" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 3 ]
  grep -qx "shipyard_curl: $SURL: HTTP 618; retry 1 of 7 in 2s" "$WORK/err"
  grep -qx "shipyard_curl: $SURL: HTTP 408; retry 2 of 7 in 4s" "$WORK/err"
  [ "$(cat "$WORK/x.tar")" = "the body" ]
}

@test "shipyard_curl: a 403 is not retried, and the cause names the exit and the status" {
  stub_curl "22 403" "0 200"
  rc=0
  env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 \
    sh -c '. "$1"; shipyard_curl --quiet "$2" "$3"; r=$?; printf "%s\n" "$shipyard_curl_why"; exit $r' \
    x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$SURL" "$WORK/x.tar" >"$WORK/out" 2>"$WORK/err" || rc=$?
  [ "$rc" -eq 22 ]
  [ "$(calls)" -eq 1 ]
  [ "$(cat "$WORK/out")" = "curl exit 22, HTTP 403" ]
}

@test "shipyard_curl: an HTTP/2 stream error (exit 92) is retried" {
  stub_curl "92 000" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 2 ]
  grep -qx "shipyard_curl: $SURL: curl exit 92; retry 1 of 7 in 2s" "$WORK/err"
}

@test "shipyard_curl: a stalled transfer (exit 28) is retried" {
  stub_curl "28 200" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 2 ]
  grep -qx "shipyard_curl: $SURL: curl exit 28; retry 1 of 7 in 2s" "$WORK/err"
}

@test "shipyard_curl: an exit it does not know (37) is not retried" {
  stub_curl "37 000" "0 200"
  sc -- "$SURL" "$WORK/x.tar"
  [ "$rc" -eq 37 ]
  [ "$(calls)" -eq 1 ]
}

@test "shipyard_curl -: a failed attempt prints nothing, and the body prints once on success" {
  stub_curl "56 000" "0 200"
  sc -- "$SURL" -
  [ "$rc" -eq 0 ]
  printf 'the body\n' > "$WORK/want"
  cmp "$WORK/want" "$WORK/out"
  stub_curl "56 000" "22 404"
  sc -- "$SURL" -
  [ "$rc" -eq 22 ]
  [ ! -s "$WORK/out" ]
}

@test "shipyard_curl: a call that makes no attempt leaves no stale HTTP code" {
  stub_curl "22 404" "22 404"
  rc=0
  env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 \
    sh -c '. "$1"; shipyard_curl "$2" "$3"; printf "first=%s\n" "$shipyard_curl_http"
           shipyard_curl "$2"; printf "usage=%s rc=%s\n" "$shipyard_curl_http" "$?"
           shipyard_curl "$2" "$3"; SHIPYARD_FETCH_TRIES=0 shipyard_curl "$2" "$3"; printf "tries=%s\n" "$shipyard_curl_http"' \
    x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$SURL" "$WORK/x.tar" >"$WORK/out" 2>"$WORK/err" || rc=$?
  cat "$WORK/out"
  printf 'first=404\nusage= rc=2\ntries=\n' > "$WORK/want"
  cmp "$WORK/want" "$WORK/out"
}

@test "shipyard_curl under set -e: a retried fetch carries on, a failed one stops the caller" {
  stub_curl "56 000" "0 200"
  run env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 \
    sh -ec '. "$1"; shipyard_curl "$2" "$3"; echo after' x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$SURL" "$WORK/x.tar"
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = after ]
  stub_curl "22 404"
  run env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 \
    sh -ec '. "$1"; shipyard_curl "$2" "$3"; echo after' x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$SURL" "$WORK/y.tar"
  [ "$status" -eq 22 ]
  [[ "$output" != *after* ]] || false
}

@test "shipyard_fetch_verified retries a reset, and its default output gains only the retry line" {
  stub_curl "56 000" "0 200"
  cp "$WORK/stub/body" "$WORK/b"
  BSHA="$(shasum -a 256 "$WORK/b" | awk '{print $1}')"
  rc=0
  env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 \
    sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" x.tar' x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$SURL" "$BSHA" "$CACHE" \
    2>"$WORK/err" || rc=$?
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 2 ]
  [ "$(head -n 1 "$WORK/err")" = "shipyard_curl: $SURL: curl exit 56; retry 1 of 7 in 2s" ]
  [ "$(wc -l < "$WORK/err" | tr -d ' ')" -eq 2 ]
  [ -f "$CACHE/x.tar" ]
}

@test "a checksum mismatch after a good download is not retried" {
  stub_curl "0 200" "0 200"
  rc=0
  env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" SHIPYARD_FETCH_BACKOFF=0 \
    sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" x.tar' x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$SURL" "$SHA" "$CACHE" \
    2>"$WORK/err" || rc=$?
  [ "$rc" -ne 0 ]
  [ "$(calls)" -eq 1 ]
  grep -q "not the pinned $SHA" "$WORK/err"
  [ -z "$(find "$CACHE" -mindepth 1)" ]
}


# spec: tests/mavericks_fetch.bats "sha256 tool" -- a Linux without perl has sha256sum but no shasum, and
#       a missing hasher used to read as a pin mismatch ("is sha256 , not the pinned ...").
bare_path() {  # $1 = dir: the tools a fetch uses, without shasum or sha256sum
  mkdir -p "$1"
  for t in curl mktemp mv rm cut awk tar mkdir sed grep rmdir ln ls cp date dirname basename wc tr head sleep cat env sh; do
    p="$(command -v "$t" 2>/dev/null)" && [ -n "$p" ] && ln -sf "$p" "$1/$t"
  done
}

@test "sha256 tool: with no shasum, sha256sum verifies the pin" {
  real="$(command -v shasum || command -v sha256sum)"
  bare_path "$WORK/bin"
  case "$real" in
    */shasum) printf '#!/bin/sh\nexec %s -a 256 "$@"\n' "$real" > "$WORK/bin/sha256sum" ;;
    *) ln -sf "$real" "$WORK/bin/sha256sum" ;;
  esac
  chmod +x "$WORK/bin/sha256sum"
  run env PATH="$WORK/bin" sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" fixture.tar' sh \
    "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$URL" "$SHA" "$CACHE"
  [ "$status" -eq 0 ]
  [ -f "$CACHE/fixture.tar" ]
}

@test "sha256 tool: with neither, it fails as a missing tool, not as a mismatch" {
  bare_path "$WORK/bin"
  run env PATH="$WORK/bin" sh -c '. "$1"; shipyard_fetch_verified "$2" "$3" "$4" fixture.tar' sh \
    "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$URL" "$SHA" "$CACHE"
  [ "$status" -ne 0 ]
  [[ "$output" == *"no SHA-256 tool"* ]] || false
  [[ "$output" != *"not the pinned"* ]] || false
  [ ! -e "$CACHE/fixture.tar" ]
}

@test "shipyard_release_sha: prints the listed digest, binary-mode name included" {
  printf '%s  a.tar\n%s *b.tar\n' "$SHA" "$SHA" > "$WORK/SHA256SUMS"
  run shipyard_release_sha "file://$WORK" a.tar; [ "$status" -eq 0 ]; [ "$output" = "$SHA" ]
  run shipyard_release_sha "file://$WORK" b.tar; [ "$status" -eq 0 ]; [ "$output" = "$SHA" ]
}

@test "shipyard_release_sha: an unlisted, ambiguous or missing SHA256SUMS fails" {
  printf '%s  a.tar\n%s  a.tar\n' "$SHA" "$SHA" > "$WORK/SHA256SUMS"
  run shipyard_release_sha "file://$WORK" c.tar; [ "$status" -eq 1 ]; [[ "$output" == *"c.tar is not listed"* ]]
  run shipyard_release_sha "file://$WORK" a.tar; [ "$status" -eq 1 ]
  rm "$WORK/SHA256SUMS"
  run shipyard_release_sha "file://$WORK" a.tar; [ "$status" -eq 1 ]; [[ "$output" == *"could not fetch"* ]]
}

@test "shipyard_latest_tag: prints the tag a file:// release root names" {
  mkdir -p "$WORK/rel/Mavergreen/longboat/releases"
  echo 20261027.8 > "$WORK/rel/Mavergreen/longboat/releases/latest"
  MAVERGREEN_RELEASES="file://$WORK/rel" run shipyard_latest_tag longboat
  [ "$status" -eq 0 ]; [ "$output" = 20261027.8 ]
}

@test "shipyard_latest_tag: a missing or empty latest fails" {
  MAVERGREEN_RELEASES="file://$WORK/rel" run shipyard_latest_tag longboat
  [ "$status" -eq 1 ]
  mkdir -p "$WORK/rel/Mavergreen/longboat/releases"
  : > "$WORK/rel/Mavergreen/longboat/releases/latest"
  MAVERGREEN_RELEASES="file://$WORK/rel" run shipyard_latest_tag longboat
  [ "$status" -eq 1 ]
}

@test "shipyard_latest_tag: retries an https 429, 5xx or 618, then reads the redirect" {
  mkdir -p "$WORK/bin"
  cat > "$WORK/bin/curl" <<'SH'
#!/bin/sh
n=$(cat "$CURL_N" 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > "$CURL_N"
case "$n" in 1) printf '429 ' ;; 2) printf '503 ' ;; 3) printf '618 ' ;; *) printf '302 https://github.com/Mavergreen/longboat/releases/tag/20261027.15' ;; esac
SH
  chmod +x "$WORK/bin/curl"
  SHIPYARD_FETCH_BACKOFF=0 CURL_N="$WORK/n" PATH="$WORK/bin:$PATH" MAVERGREEN_RELEASES=https://github.com run shipyard_latest_tag longboat
  [ "$status" -eq 0 ]; [ "${lines[${#lines[@]}-1]}" = 20261027.15 ]
  [ "$(cat "$WORK/n")" = 4 ]
}

@test "shipyard_latest_tag: a 429 honours Retry-After, else backs off from 15s" {
  mkdir -p "$WORK/bin"
  cat > "$WORK/bin/curl" <<'SH'
#!/bin/sh
n=$(cat "$CURL_N" 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > "$CURL_N"
hdr=
while [ $# -gt 0 ]; do case $1 in -D) hdr=$2; shift ;; esac; shift; done
case "$n" in
  1) [ -z "$hdr" ] || printf 'HTTP/1.1 429 Too Many Requests\r\nRetry-After: 9\r\n\r\n' > "$hdr"; printf '429 ' ;;
  2) [ -z "$hdr" ] || printf 'HTTP/1.1 429 Too Many Requests\r\n\r\n' > "$hdr"; printf '429 ' ;;
  *) [ -z "$hdr" ] || printf 'HTTP/1.1 302 Found\r\n\r\n' > "$hdr"; printf '302 https://github.com/Mavergreen/longboat/releases/tag/20261027.15' ;;
esac
SH
  chmod +x "$WORK/bin/curl"
  SHIPYARD_FETCH_BACKOFF=0 CURL_N="$WORK/n" PATH="$WORK/bin:$PATH" MAVERGREEN_RELEASES=https://github.com run shipyard_latest_tag longboat
  [ "$status" -eq 0 ]; [ "${lines[${#lines[@]}-1]}" = 20261027.15 ]
  [[ "$output" == *"HTTP 429, Retry-After 9s; retry 1 of 7 in 9s"* ]] || false
  [[ "$output" == *"HTTP 429; retry 2 of 7 in 15s"* ]] || false
}

latest_504s() {   # latest_504s N: shipyard_latest_tag under N 504s, then the redirect
  mkdir -p "$WORK/bin"
  printf '#!/bin/sh\nn=$(cat "$CURL_N" 2>/dev/null || echo 0); n=$((n + 1)); echo "$n" > "$CURL_N"\nif [ "$n" -gt %s ]; then printf "302 https://github.com/Mavergreen/longboat/releases/tag/20261027.15"; else printf "504 "; fi\n' "$1" > "$WORK/bin/curl"
  chmod +x "$WORK/bin/curl"
  rm -f "$WORK/n"
  SHIPYARD_FETCH_BACKOFF=0 CURL_N="$WORK/n" PATH="$WORK/bin:$PATH" MAVERGREEN_RELEASES=https://github.com run shipyard_latest_tag longboat
}

@test "shipyard_latest_tag: six 504s then the redirect passes; seven 504s fail, as shipyard_curl" {
  latest_504s 6
  [ "$status" -eq 0 ]; [ "${lines[${#lines[@]}-1]}" = 20261027.15 ]
  [ "$(cat "$WORK/n")" = 7 ]
  [[ "$output" == *"HTTP 504; retry 6 of 7 in 60s"* ]] || false
  latest_504s 7
  [ "$status" -eq 1 ]
  [ "$(cat "$WORK/n")" = 7 ]
  [[ "$output" == *"HTTP 504; giving up after 7 tries"* ]] || false
}

@test "shipyard_latest_tag: an https 429 that never clears names the status" {
  mkdir -p "$WORK/bin"
  printf '#!/bin/sh\nprintf "429 "\n' > "$WORK/bin/curl"; chmod +x "$WORK/bin/curl"
  SHIPYARD_FETCH_BACKOFF=0 SHIPYARD_FETCH_TRIES=2 PATH="$WORK/bin:$PATH" MAVERGREEN_RELEASES=https://github.com run shipyard_latest_tag longboat
  [ "$status" -eq 1 ]; [[ "$output" == *"HTTP 429"* ]]
}

stub_curl_by_url() {   # stub_curl_by_url "<url> <exit> <http> <body>"...: each URL's every answer
  mkdir -p "$WORK/stub"
  printf '%s\n' "$@" > "$WORK/stub/plan"
  : > "$WORK/stub/calls"
  cat > "$WORK/stub/curl" <<'STUB'
#!/bin/sh
printf '%s\n' "$*" >> "$STUB_DIR/calls"
out=
while [ $# -gt 1 ]; do
  case $1 in -o) out=$2; shift ;; esac
  shift
done
line=$(awk -v u="$1" '$1 == u' "$STUB_DIR/plan")
set -- $line
if [ "$2" = 0 ]; then printf '%s\n' "$4" > "$out"; else printf 'partial' > "$out"; fi
printf '%s' "$3"
exit "$2"
STUB
  chmod +x "$WORK/stub/curl"
}

M1=https://mirror-one.invalid/x.tar
M2=https://mirror-two.invalid/x.tar
M3=https://mirror-three.invalid/x.tar

fva() {   # fva ARGS: shipyard_fetch_verified_any ARGS under sh; sets rc, $WORK/err and $WORK/why
  rc=0
  env PATH="$WORK/stub:$PATH" STUB_DIR="$WORK/stub" WORK="$WORK" SHIPYARD_FETCH_BACKOFF=0 \
    sh -c '. "$1"; shift; shipyard_fetch_verified_any "$@"; r=$?; printf "%s" "$shipyard_fetch_why" > "$WORK/why"; exit $r' \
    x "$BATS_TEST_DIRNAME/../scripts/mavericks_fetch.sh" "$@" 2>"$WORK/err" || rc=$?
}

good_sha() { printf 'good\n' | shasum -a 256 | awk '{print $1}'; }

@test "shipyard_fetch_verified_any: a mirror that times out gives way to the next" {
  stub_curl_by_url "$M1 28 000 -" "$M2 0 200 good"
  fva "$(good_sha)" "$CACHE/x.tar" "$M1" "$M2"
  [ "$rc" -eq 0 ]
  [ "$(cat "$CACHE/x.tar")" = good ]
  grep -q "^shipyard_fetch: $M1: curl exit 28" "$WORK/err"
  [ "$(grep -c "mirror-one" "$WORK/stub/calls")" -eq 7 ]
  [ "$(grep -c "mirror-two" "$WORK/stub/calls")" -eq 1 ]
  [ ! -s "$WORK/why" ]
}

@test "shipyard_fetch_verified_any: when every URL fails it names them all and keeps the last cause" {
  stub_curl_by_url "$M1 28 000 -" "$M2 22 404 -" "$M3 22 403 -"
  fva "$(good_sha)" "$CACHE/x.tar" "$M1" "$M2" "$M3"
  [ "$rc" -eq 1 ]
  grep -q "^shipyard_fetch: $M1: curl exit 28" "$WORK/err"
  grep -q "^shipyard_fetch: $M2: curl exit 22, HTTP 404" "$WORK/err"
  grep -q "tried $M1 $M2 $M3\$" "$WORK/err"
  [ "$(cat "$WORK/why")" = "curl exit 22, HTTP 403" ]
  [ -z "$(find "$CACHE" -mindepth 1)" ]
}

@test "shipyard_fetch_verified_any: a mirror serving the wrong file never wins" {
  stub_curl_by_url "$M1 0 200 evil" "$M2 0 200 good" "$M3 0 200 evil"
  fva "$(good_sha)" "$CACHE/x.tar" "$M1" "$M2" "$M3"
  [ "$rc" -eq 0 ]
  [ "$(cat "$CACHE/x.tar")" = good ]
  grep -q "^shipyard_fetch: $M1: it did not verify" "$WORK/err"
  [ "$(grep -c "mirror-three" "$WORK/stub/calls")" -eq 0 ]
  stub_curl_by_url "$M1 0 200 evil" "$M3 0 200 evil"
  rm -f "$CACHE/x.tar"
  fva "$(good_sha)" "$CACHE/x.tar" "$M1" "$M3"
  [ "$rc" -eq 1 ]
  [ -z "$(find "$CACHE" -mindepth 1)" ]
}

@test "shipyard_fetch_verified_any: a verified DEST is not downloaded, a corrupt one is replaced" {
  stub_curl_by_url "$M1 0 200 good"
  mkdir -p "$CACHE"; printf 'good\n' > "$CACHE/x.tar"
  fva "$(good_sha)" "$CACHE/x.tar" "$M1"
  [ "$rc" -eq 0 ]
  [ "$(calls)" -eq 0 ]
  printf 'rot\n' > "$CACHE/x.tar"
  fva "$(good_sha)" "$CACHE/x.tar" "$M1" "$M1"
  [ "$rc" -eq 0 ]
  [ "$(cat "$CACHE/x.tar")" = good ]
}

@test "shipyard_fetch_verified_any: no URL is a usage error" {
  stub_curl_by_url
  fva "$(good_sha)" "$CACHE/x.tar"
  [ "$rc" -eq 2 ]
  grep -q "^usage: shipyard_fetch_verified_any SHA256 DEST URL" "$WORK/err"
}
