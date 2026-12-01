#!/bin/sh
# platform: host-agnostic
# spec: scripts/extract_dmg.sh header -- exercise publication and refusal with deterministic archive-reader results.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/extract-dmg-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
mkdir -p "$T/scripts" "$T/empty" "$T/full"
cp "$ROOT/scripts/extract_dmg.sh" "$T/scripts/"
printf 'preserve me\n' > "$T/full/keep"
ln -s "$T/empty" "$T/link"
printf dmg > "$T/image with spaces.dmg"
cat > "$T/scripts/fetch_7zz.sh" <<'SH'
#!/bin/sh
printf '%s/7zz\n' "$(dirname "$0")"
SH
cat > "$T/scripts/7zz" <<'SH'
#!/bin/sh
case "$1" in
  l)
    case "${SCENARIO:-ok}" in
      hfs) printf '%s\n' -- 'Type = Dmg' -- 'Type = HFS' ---------- 'Path = Example Volume/Extras/test.pkg' ;;
      corrupt) echo 'corrupt image' >&2; exit 2 ;;
      ambiguous) printf '%s\n' -- 'Type = Dmg' ---------- 'Path = 1.apfs' 'Path = 2.apfs' ;;
      volumes) printf '%s\n' -- 'Type = Dmg' -- 'Type = APFS' 'Volume: 1' 'Volume: 2' ---------- ;;
      foreign) printf '%s\n' -- 'Type = zip' ---------- ;;
      warning) printf '%s\n' -- 'Type = Dmg' -- 'Type = APFS' 'Warnings = Unsupported Method' ---------- ;;
      *) printf '%s\n' -- 'Type = Dmg' -- 'Type = APFS' 'fs_index: 0' ---------- 'Path = Extras/test.pkg' ;;
    esac ;;
  x)
    for a in "$@"; do case "$a" in -o*) out=${a#-o} ;; esac; done
    [ "${SCENARIO:-}" != hfs ] || out="$out/Example Volume"
    mkdir -p "$out/Extras"
    printf 'pkg bytes\n' > "$out/Extras/test.pkg"
    [ "${SCENARIO:-}" != partial ] || exit 2
    ;;
esac
SH
chmod +x "$T/scripts/7zz"
fail() { echo "FAIL: $*" >&2; exit 1; }
extract() { sh "$T/scripts/extract_dmg.sh" "$T/image with spaces.dmg" "$1" >"$T/stdout" 2>"$T/stderr"; }
extract "$T/output with spaces" || fail 'absent output must succeed'
[ "$(cat "$T/output with spaces/Extras/test.pkg")" = 'pkg bytes' ] && [ ! -s "$T/stdout" ] || fail 'filesystem/pkg bytes or stdout changed'
SCENARIO=hfs; export SCENARIO
extract "$T/hfs" || fail 'HFS output must succeed'
[ -f "$T/hfs/Extras/test.pkg" ] || fail 'HFS volume wrapper must be removed to return filesystem root'
unset SCENARIO
extract "$T/empty" || fail 'empty output must succeed'
for out in "$T/full" "$T/link" "$T/link/"; do
  if extract "$out"; then fail "must refuse $out"; fi
done
[ "$(cat "$T/full/keep")" = 'preserve me' ] || fail 'existing tree changed'
for scenario in corrupt ambiguous volumes foreign warning partial; do
  SCENARIO=$scenario; export SCENARIO
  if extract "$T/fail-$scenario"; then fail "$scenario must fail"; fi
  [ ! -e "$T/fail-$scenario" ] && [ ! -s "$T/stdout" ] || fail "$scenario published partial output"
done
SCENARIO=partial; export SCENARIO
mkdir "$T/empty-failure"
if extract "$T/empty-failure"; then fail 'partial extraction must fail with existing empty output'; fi
[ -d "$T/empty-failure" ] && [ -z "$(ls -A "$T/empty-failure")" ] || fail 'failed extraction changed empty output'
unset SCENARIO
(cd "$T" && sh scripts/extract_dmg.sh 'image with spaces.dmg' 'relative output' >stdout 2>stderr) || fail 'relative paths must work'
[ -f "$T/relative output/Extras/test.pkg" ] || fail 'relative output missing'
# spec: tests/fixtures/dmg/README.md -- use the real pinned reader on Linux; other hosts must refuse.
if [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ]; then
  sh "$ROOT/scripts/extract_dmg.sh" "$ROOT/tests/fixtures/dmg/hfs-plus.dmg" "$T/real HFS" >"$T/stdout" 2>"$T/stderr" || { cat "$T/stderr" >&2; fail 'real HFS extraction'; }
  printf 'contained pkg bytes\n' > "$T/expected"
  cmp "$T/expected" "$T/real HFS/fixture.pkg" || fail 'real HFS package bytes'
  if sh "$ROOT/scripts/extract_dmg.sh" "$ROOT/tests/fixtures/dmg/escaping-symlink.dmg" "$T/unsafe-out" >"$T/stdout" 2>"$T/stderr"; then fail 'real escaping image symlink must fail'; fi
  [ ! -e "$T/unsafe-out" ] || fail 'unsafe image published partial output'
  grep -q 'Dangerous link' "$T/stderr" || fail 'real image symlink safety diagnostic'
  dd if="$ROOT/tests/fixtures/dmg/hfs-plus.dmg" of="$T/truncated.dmg" bs=1 count=1000 2>/dev/null
  if sh "$ROOT/scripts/extract_dmg.sh" "$T/truncated.dmg" "$T/truncated-out" >"$T/stdout" 2>"$T/stderr"; then fail 'real truncated DMG must fail'; fi
  [ ! -e "$T/truncated-out" ] || fail 'real corrupt image published output'
else
  if sh "$ROOT/scripts/extract_dmg.sh" "$T/image with spaces.dmg" "$T/unsupported" >"$T/stdout" 2>"$T/stderr"; then fail 'unsupported host must refuse'; fi
  [ ! -e "$T/unsupported" ] || fail 'unsupported host published output'
fi
printf 'PASS: extract-dmg transactional output, path handling and ambiguity/corruption/refusal\n'
