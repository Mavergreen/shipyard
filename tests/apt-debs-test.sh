#!/bin/sh
# platform: host-agnostic
#   usage: apt-debs-test.sh
#          apt-sources.sh, lock-debs.sh, fetch-debs.sh, stage-apt-debs.sh and check-apt-debs.sh install a
#          locked Ubuntu package set by hash, from any source -- against fixtures and a fake apt-helper.
# spec: README.md "Linux build images"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts"
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/apt-debs-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }

root() { # FILE NAME SHA256
  fp="$(openssl x509 -in "$S/apt-roots/$1" -noout -fingerprint -sha256 | sed 's/.*=//')"
  [ "$fp" = "$3" ] || bad "apt-roots/$1 is not $2 (sha256 $fp)"
  grep -q "$1" "$S/apt-sources.sh" || bad "apt-sources.sh does not use apt-roots/$1"
}
root isrg-root-x1.pem 'ISRG Root X1' 96:BC:EC:06:26:49:76:F3:74:60:77:9A:CF:28:C5:A7:CF:E8:A3:C0:AA:E1:1A:8F:FC:EE:05:C0:BD:DF:08:C6
root digicert-global-root-g2.pem 'DigiCert Global Root G2' CB:3C:CB:B7:60:31:E5:E0:13:8F:8D:D3:9A:23:F9:DE:47:FF:C3:5E:43:C1:14:4C:EA:27:D4:6A:5A:B1:CB:5F
[ "$(ls "$S/apt-roots" | wc -l | tr -d ' ')" = 2 ] || bad "apt-roots holds a root no host uses: $(ls "$S/apt-roots")"

for host in snapshot.ubuntu.com launchpad.net launchpadlibrarian.net; do
  grep -q "Acquire::https::$host::CaInfo" "$S/apt-sources.sh" || bad "apt-sources.sh does not pin TLS for $host"
done
grep -q 'Acquire::Retries' "$S/apt-sources.sh" || bad "apt-sources.sh does not make apt retry transient failures"
grep -q "! grep -E '^deb .*(archive|security)" "$S/apt-sources.sh" \
  || bad "apt-sources.sh does not refuse a sources.list that still names the live archive"
grep -q 'https://snapshot.ubuntu.com/ubuntu/$1/' "$S/apt-sources.sh" || bad "apt-sources.sh does not name the snapshot by https"
grep -iq 'Verify-Peer' "$S/apt-sources.sh" "$S/fetch-debs.sh" "$S/lock-debs.sh" && bad "a script turns off TLS peer verification"
# platform: apt-get update only warns on a failed index fetch by default; the install then fails far
#           from the cause, with every package "unable to locate" (2026-11-07).
grep -q 'apt-get update .*--error-on=any' "$S/lock-debs.sh" || bad "lock-debs.sh's apt-get update does not fail on a failed fetch"
usage() { s=$1; shift; rc=0; sh "$S/$s" "$@" >/dev/null 2>&1 || rc=$?; [ "$rc" = 2 ] || bad "$s $*: bad usage must exit 2, got $rc"; }
usage apt-sources.sh x; usage fetch-debs.sh x y; usage lock-debs.sh a b; usage stage-apt-debs.sh; usage check-apt-debs.sh

mkdir "$w/bin"
command -v sha256sum >/dev/null 2>&1 || { printf '#!/bin/sh\nexec shasum -a 256 "$@"\n' > "$w/bin/sha256sum"; chmod +x "$w/bin/sha256sum"; }
printf 'good' > "$w/good"; sum="$(cd "$w" && PATH="$w/bin:$PATH" sha256sum good | cut -d' ' -f1)"
cat > "$w/helper" <<HELPER
#!/bin/sh
echo "\$3" >> "$w/tried"
case "\$3" in *"\$(cat "$w/serves")"*) cp "$w/good" "\$4" ;; *archive.ubuntu.com*) printf 'Err:1 %s\\n  404  Not Found\\nE: Failed to fetch %s  404  Not Found [IP: 1.2.3.4 80]\\nE: Download Failed\\n' "\$3" "\$3" >&2; exit 100 ;; *) printf wrong > "\$4" ;; esac
HELPER
chmod +x "$w/helper"
printf 'x=1 pool/main/x/x_1_all.deb %s\n' "$sum" > "$w/debs"
fetch() { PATH="$w/bin:$PATH" FETCH_DEBS_HELPER="$w/helper" FETCH_DEBS_WAIT=0 sh "$S/fetch-debs.sh" 20261104T120000Z "$w/debs" "$w/out" 2>"$w/err"; }
for host in archive.ubuntu.com launchpad.net snapshot.ubuntu.com; do
  rm -rf "$w/out" "$w/tried"; echo "$host" > "$w/serves"
  if fetch; then
    cmp -s "$w/good" "$w/out/x_1_all.deb" || bad "fetch-debs.sh kept a file that is not the one served by $host"
  else bad "fetch-debs.sh did not take the locked .deb from $host when it alone served it: $(cat "$w/err")"; fi
done
grep -q 'launchpad.net/ubuntu/+archive/primary/+files/x_1_all.deb' "$w/tried" || bad "fetch-debs.sh does not ask Launchpad by file name"
[ "$(head -1 "$w/tried")" = 'http://archive.ubuntu.com/ubuntu/pool/main/x/x_1_all.deb' ] || bad "fetch-debs.sh does not try the live pool first"
rm -rf "$w/out" "$w/tried"; echo nowhere > "$w/serves"
if fetch; then bad "fetch-debs.sh accepted a .deb whose sha256 is not the locked one"
else
  grep -q 'no source serves' "$w/err" || bad "fetch-debs.sh failed without naming the unmatched .deb"
  grep -q 'archive.ubuntu.com/.*_all.deb (404  Not Found \[IP: 1.2.3.4 80\])$' "$w/err" || bad "fetch-debs.sh hid apt-helper's reason for a failed fetch: $(cat "$w/err")"
  grep -q 'launchpad.net/.*(its sha256 is not the locked one)$' "$w/err" || bad "fetch-debs.sh did not say a served file had the wrong sha256: $(cat "$w/err")"
  [ "$(wc -l < "$w/tried" | tr -d ' ')" = 9 ] || bad "fetch-debs.sh did not try all three sources in three rounds"
  [ -z "$(ls "$w/out")" ] || bad "fetch-debs.sh left a mismatched file behind"
fi

c="$w/ctx"; mkdir "$c"
sh "$S/stage-apt-debs.sh" "$c"
for f in apt-sources.sh fetch-debs.sh isrg-root-x1.pem digicert-global-root-g2.pem; do
  [ -f "$c/$f" ] || bad "stage-apt-debs.sh did not stage $f"
done
echo 20261104T120000Z > "$c/apt-snapshot"
printf 'base=1\nx=1\n' > "$c/packages.lock"
cp "$w/debs" "$c/packages.debs"
cat > "$c/Dockerfile" <<'DF'
COPY packages.debs apt-snapshot isrg-root-x1.pem digicert-global-root-g2.pem apt-sources.sh fetch-debs.sh /tmp/
RUN sh /tmp/apt-sources.sh "$(cat /tmp/apt-snapshot)" /tmp && \
    sh /tmp/fetch-debs.sh "$(cat /tmp/apt-snapshot)" /tmp/packages.debs /tmp/debs && \
    apt-get install -y /tmp/debs/*.deb
DF
out="$(sh "$S/check-apt-debs.sh" "$c" 2>&1)" || bad "check-apt-debs.sh refused a good context: $out"
[ -z "$out" ] || bad "check-apt-debs.sh is not silent on a good context: $out"
refuses() { # WHAT EXPECTED-TEXT -- after the caller breaks $c
  if out="$(sh "$S/check-apt-debs.sh" "$c" 2>&1)"; then bad "check-apt-debs.sh accepted $1"
  else case "$out" in *"$2"*) ;; *) bad "check-apt-debs.sh refused $1 without saying '$2': $out" ;; esac; fi
}
cp -R "$c" "$w/keep"
echo 'x=2 pool/main/x/x_2_all.deb '"$sum" >> "$c/packages.debs"; refuses "a stale packages.debs" 'packages.lock does not'
rm -rf "$c"; cp -R "$w/keep" "$c"; echo latest > "$c/apt-snapshot"; refuses "a moving snapshot" 'not one snapshot timestamp'
rm -rf "$c"; cp -R "$w/keep" "$c"; echo 'x=1 pool/main/x/x_1_all.deb abc' >> "$c/packages.debs"; refuses "a line without a sha256" 'are not'
rm -rf "$c"; cp -R "$w/keep" "$c"; echo 'RUN apt-get update' >> "$c/Dockerfile"; refuses "an index read" 'reads an index'
rm -rf "$c"; cp -R "$w/keep" "$c"; echo '# old' >> "$c/fetch-debs.sh"; refuses "a stale staged script" 'fetch-debs.sh differs'
rm -rf "$c"; cp -R "$w/keep" "$c"; rm "$c/packages.debs"; refuses "a missing packages.debs" 'no packages.debs'
rm -rf "$c"; cp -R "$w/keep" "$c"; rm "$c"/*.sh "$c"/*.pem
sh "$S/check-apt-debs.sh" "$c" >/dev/null || bad "check-apt-debs.sh requires the staged copies, which are build-time only"

grep -Eq "awk .*\{[0-9]" "$S/check-apt-debs.sh" "$S/lock-debs.sh" && bad "a regex interval in awk matches nothing under mawk, Ubuntu's awk"
[ "$fail" = 0 ] && echo "PASS: apt-debs: locked .debs by hash from any source; contexts checked"
exit "$fail"
