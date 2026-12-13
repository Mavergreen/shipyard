#!/bin/sh
# platform: host-agnostic -- python3 (standard library) reads the xar, openssl does the cryptography; no
#           pkgutil, no keychain, no host trust store, so a Linux pins bot can vouch for an Apple-signed pkg
#   usage: verify-apple-pkg.sh <pkg> <pinned-signer>
#          Verifies a xar installer as pkgutil --check-signature would, then more: the TOC's checksum matches
#          the one in the heap; the RSA signature over that checksum verifies with the leaf certificate's key;
#          the leaf chains to Apple Root CA through Developer ID Certification Authority, both pinned below by
#          SHA-256; the leaf's subject CN is <pinned-signer>; and every file's archived checksum in the TOC
#          matches its bytes in the heap, so the whole pkg is what the signature vouches for.
#          Exit 0 verified; 1 refused, with one line saying why; 2 unreadable or a usage error.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Apple-signed pkgs verify on Linux"
set -u
APPLE_ROOT_CA_SHA256=b0b1730ecbc7ff4505142c49f1295e6eda6bcaed7e2c68c5be91b5a11001f024
DEVELOPER_ID_CA_SHA256=7afc9d01a62f03a2de9637936d4afe68090d2de18d03f29c88cfb0b1ba63587f

[ $# -eq 2 ] || { echo "usage: verify-apple-pkg.sh <pkg> <pinned-signer>" >&2; exit 2; }
pkg="$1"; signer="$2"
[ -f "$pkg" ] && [ -r "$pkg" ] || { echo "verify-apple-pkg: $pkg: cannot read it" >&2; exit 2; }
[ -n "$signer" ] || { echo "verify-apple-pkg: the pinned signer is empty" >&2; exit 2; }
# platform: 10.9's /usr/bin/openssl is 0.9.8, which has no verify -no_check_time and would refuse a good pkg;
#           take $OPENSSL, else the one on PATH, else the family's, whichever first knows the options used here
capable() { [ -n "$1" ] && "$1" verify -help 2>&1 | grep -q -- -no_check_time && "$1" verify -help 2>&1 | grep -q -- -ignore_critical; }
o=""
for _c in "${OPENSSL:-}" "$(command -v openssl 2>/dev/null)" /usr/local/mavergreen/bin/openssl; do
  if capable "$_c"; then o="$_c"; break; fi
done
[ -n "$o" ] || { echo "verify-apple-pkg: no openssl with verify -no_check_time and -ignore_critical (OpenSSL 1.1 or later); set OPENSSL to one" >&2; exit 2; }
openssl() { "$o" "$@"; }
command -v python3 >/dev/null 2>&1 || { echo "verify-apple-pkg: no python3 on PATH" >&2; exit 2; }
work="$(mktemp -d "${TMPDIR:-/tmp}/verify-apple-pkg.XXXXXX")" || exit 2
trap 'rm -rf "$work"' EXIT
refuse() { echo "verify-apple-pkg: $pkg: $*" >&2; exit 1; }

# platform: never the host's trust store -- the only anchor is the root this script pins, passed by -CAfile
SSL_CERT_FILE=/dev/null SSL_CERT_DIR="$work/no-certs"; export SSL_CERT_FILE SSL_CERT_DIR

_rc=0
python3 -I - "$pkg" "$work" > "$work/py" 2>&1 <<'PY' || _rc=$?
import base64, hashlib, re, struct, sys, zlib
import xml.etree.ElementTree as ET
pkg, work = sys.argv[1], sys.argv[2]
def unreadable(m): print(m); sys.exit(2)
def refuse(m): print(m); sys.exit(1)
f = open(pkg, "rb")
h = f.read(28)
if len(h) < 28 or h[:4] != b"xar!": unreadable("not a xar archive")
hsize, _ver, clen, _ulen, _alg = struct.unpack(">HHQQI", h[4:28])
f.seek(hsize)
ctoc = f.read(clen)
if len(ctoc) != clen: unreadable("its table of contents is truncated")
try: toc = ET.fromstring(zlib.decompress(ctoc))
except Exception: unreadable("its table of contents does not decompress and parse")
heap = hsize + clen
algs = {"sha1": hashlib.sha1, "sha256": hashlib.sha256, "sha512": hashlib.sha512, "md5": hashlib.md5}
def heapbytes(off, size):
    f.seek(heap + off); d = f.read(size)
    if len(d) != size: unreadable("its heap is truncated")
    return d
t = toc.find("toc")
if t is None: unreadable("it has no toc element")
ck = t.find("checksum")
if ck is None or ck.get("style") not in ("sha1", "sha256"): refuse("its table of contents carries no sha1 or sha256 checksum")
sig = t.find("signature")
if sig is None or sig.get("style") != "RSA": refuse("it is not signed (no RSA signature in its table of contents)")
try:
    coff, csize = int(ck.findtext("offset")), int(ck.findtext("size"))
    soff, ssize = int(sig.findtext("offset")), int(sig.findtext("size"))
except (TypeError, ValueError): unreadable("its checksum or signature has no offset and size")
want = algs[ck.get("style")](ctoc).digest()
if heapbytes(coff, csize) != want: refuse("its table of contents does not match the checksum in its heap")
open(work + "/checksum", "wb").write(want)
open(work + "/style", "w").write(ck.get("style"))
open(work + "/signature", "wb").write(heapbytes(soff, ssize))
certs = [c.text for c in sig.iter("{http://www.w3.org/2000/09/xmldsig#}X509Certificate")]
if not certs: refuse("its signature carries no certificates")
for n, c in enumerate(certs):
    try: open("%s/cert%d.der" % (work, n), "wb").write(base64.b64decode(re.sub(r"\s", "", c or ""), validate=True))
    except Exception: unreadable("certificate %d of its signature is not base64" % n)
for fe in t.iter("file"):
    d = fe.find("data")
    if d is None: continue
    a = d.find("archived-checksum")
    name = fe.findtext("name") or "?"
    if a is None or a.get("style") not in algs: refuse("file %s carries no archived checksum" % name)
    try: off, length = int(d.findtext("offset")), int(d.findtext("length"))
    except (TypeError, ValueError): unreadable("file %s has no offset and length" % name)
    hsh = algs[a.get("style")](); f.seek(heap + off); left = length
    while left:
        b = f.read(min(left, 1 << 20))
        if not b: unreadable("its heap is truncated in file %s" % name)
        hsh.update(b); left -= len(b)
    if hsh.hexdigest() != (a.text or "").strip().lower(): refuse("file %s does not match its archived checksum" % name)
print(len(certs))
PY
case "$_rc" in
  0) : ;;
  1) refuse "$(tail -n 1 "$work/py")" ;;
  *) echo "verify-apple-pkg: $pkg: $(tail -n 1 "$work/py")" >&2; exit 2 ;;
esac
n="$(tail -n 1 "$work/py")"

root="" inter=""
i=0
while [ "$i" -lt "$n" ]; do
  openssl x509 -inform DER -in "$work/cert$i.der" -out "$work/cert$i.pem" 2>/dev/null \
    || { echo "verify-apple-pkg: $pkg: certificate $i of its signature does not parse" >&2; exit 2; }
  fp="$(openssl x509 -in "$work/cert$i.pem" -noout -fingerprint -sha256 | sed 's/.*=//; s/://g' | tr 'A-F' 'a-f')"
  [ "$fp" != "$APPLE_ROOT_CA_SHA256" ] || root="$work/cert$i.pem"
  [ "$fp" != "$DEVELOPER_ID_CA_SHA256" ] || inter="$work/cert$i.pem"
  i=$((i + 1))
done
[ -n "$inter" ] || refuse "its signature does not carry the pinned Developer ID Certification Authority"
[ -n "$root" ] || refuse "its signature does not carry the pinned Apple Root CA"

# platform: the leaf may be past its validity: pkgutil accepts an installer signed while its certificate was
#           valid, so time is not checked here either; the chain and the pinned certificates are
# platform: a Developer ID Installer leaf marks itself with Apple's critical extension 1.2.840.113635.100.6.1.14,
#           which OpenSSL does not know and so refuses; -ignore_critical lets the chain verify, and the two
#           checks after it handle that marker and the installer-signing key usage by name instead
openssl verify -no_check_time -ignore_critical -CAfile "$root" -untrusted "$inter" "$work/cert0.pem" > "$work/verify" 2>&1 \
  || refuse "its signing certificate does not chain to Apple Root CA through Developer ID Certification Authority"
openssl x509 -in "$work/cert0.pem" -noout -text > "$work/leaf.txt" 2>/dev/null \
  || { echo "verify-apple-pkg: $pkg: its signing certificate does not print" >&2; exit 2; }
grep -q '1\.2\.840\.113635\.100\.6\.1\.14: *critical' "$work/leaf.txt" \
  || refuse "its signing certificate is not a Developer ID Installer certificate (no critical 1.2.840.113635.100.6.1.14)"
awk '/Extended Key Usage/ { getline; print }' "$work/leaf.txt" | grep -q '1\.2\.840\.113635\.100\.4\.13' \
  || refuse "its signing certificate is not for installer packages (no key usage 1.2.840.113635.100.4.13)"

cn="$(openssl x509 -in "$work/cert0.pem" -noout -subject -nameopt multiline,utf8 | sed -n 's/^ *commonName *= *//p')"
[ "$cn" = "$signer" ] || refuse "it is signed by '$cn', not the pinned '$signer'"

openssl x509 -in "$work/cert0.pem" -noout -pubkey > "$work/pub.pem" 2>/dev/null \
  || { echo "verify-apple-pkg: $pkg: its signing certificate has no public key" >&2; exit 2; }
openssl pkeyutl -verifyrecover -pubin -inkey "$work/pub.pem" -in "$work/signature" -out "$work/recovered" 2>/dev/null \
  || refuse "its signature does not verify with its signing certificate's key"
case "$(cat "$work/style")" in
  sha1) prefix=3021300906052b0e03021a05000414 ;;
  *) prefix=3031300d060960864801650304020105000420 ;;
esac
[ "$(od -An -v -tx1 "$work/recovered" | tr -d ' \n')" = "$prefix$(od -An -v -tx1 "$work/checksum" | tr -d ' \n')" ] \
  || refuse "its signature does not cover its table of contents' checksum"
echo "verify-apple-pkg: $pkg: signed by $signer, chained to Apple Root CA; its table of contents and every file match"
