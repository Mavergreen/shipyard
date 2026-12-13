#!/bin/sh
# platform: host-agnostic
#   usage: verify-apple-pkg-test.sh
#          verify-apple-pkg.sh on xar pkgs this test builds and signs with its own root, intermediate and
#          leaf, run as a copy whose pins name this test's root and intermediate: a good pkg verifies; a
#          changed table of contents, another signer, a self-signed leaf, an unpinned intermediate, a
#          signature by another key and a changed file are refused; a non-xar, a missing file and a bad
#          usage are unreadable. Exit 0 clean, 1 on failure.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Apple-signed pkgs verify on Linux"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/verify-apple-pkg-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
bad=0
fail() { echo "FAIL: verify-apple-pkg: $*"; bad=1; }
SIGNER="Developer ID Installer: Test Maker (ABCDE12345)"
# platform: the same openssl the script would take (10.9's /usr/bin one is 0.9.8 and cannot make these certificates)
o=""
for _c in "${OPENSSL:-}" "$(command -v openssl 2>/dev/null)" /usr/local/mavergreen/bin/openssl; do
  if [ -n "$_c" ] && "$_c" verify -help 2>&1 | grep -q -- -no_check_time && "$_c" verify -help 2>&1 | grep -q -- -ignore_critical; then o="$_c"; break; fi
done
[ -n "$o" ] || { echo "FAIL: verify-apple-pkg: no openssl with verify -no_check_time and -ignore_critical; set OPENSSL"; exit 1; }
OPENSSL="$o"; export OPENSSL
openssl() { "$o" "$@"; }

cat > "$w/ca.cnf" <<'EOF'
[req]
distinguished_name = dn
[dn]
[ca]
basicConstraints = critical,CA:true
keyUsage = critical,keyCertSign,cRLSign
[leaf]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,1.2.840.113635.100.4.13
1.2.840.113635.100.6.1.14 = critical,DER:05:00
[plainleaf]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
EOF
key() { openssl genrsa -out "$w/$1.key" 2048 2>/dev/null; }
selfsigned() {   # $1 = name, $2 = subject
  key "$1"
  openssl req -new -x509 -key "$w/$1.key" -subj "$2" -days 3650 -config "$w/ca.cnf" -extensions ca -out "$w/$1.pem" 2>/dev/null
}
issued() {   # $1 = name, $2 = subject, $3 = issuer, $4 = extensions
  key "$1"
  openssl req -new -key "$w/$1.key" -subj "$2" -config "$w/ca.cnf" -out "$w/$1.csr" 2>/dev/null
  openssl x509 -req -in "$w/$1.csr" -CA "$w/$3.pem" -CAkey "$w/$3.key" -CAcreateserial -days 3650 \
    -extfile "$w/ca.cnf" -extensions "$4" -out "$w/$1.pem" 2>/dev/null
}
selfsigned root "/C=US/O=Test Apple/OU=Test Certification Authority/CN=Test Root CA"
issued inter "/C=US/O=Test Apple/OU=Test Certification Authority/CN=Developer ID Certification Authority" root ca
issued leaf "/C=US/O=Test Maker/OU=ABCDE12345/CN=$SIGNER" inter leaf
issued other "/C=US/O=Other/OU=ZZZZZ99999/CN=Developer ID Installer: Other (ZZZZZ99999)" inter leaf
issued plain "/C=US/O=Test Maker/OU=ABCDE12345/CN=$SIGNER" inter plainleaf
selfsigned selfleaf "/C=US/O=Test Maker/OU=ABCDE12345/CN=$SIGNER"
selfsigned rogueroot "/C=US/O=Test Apple/OU=Test Certification Authority/CN=Test Root CA"
issued roguei "/C=US/O=Test Apple/OU=Test Certification Authority/CN=Developer ID Certification Authority" rogueroot ca
issued rogueleaf "/C=US/O=Test Maker/OU=ABCDE12345/CN=$SIGNER" roguei leaf
fp() { openssl x509 -in "$w/$1.pem" -noout -fingerprint -sha256 | sed 's/.*=//; s/://g' | tr 'A-F' 'a-f'; }
sed -e "s/^APPLE_ROOT_CA_SHA256=.*/APPLE_ROOT_CA_SHA256=$(fp root)/" \
    -e "s/^DEVELOPER_ID_CA_SHA256=.*/DEVELOPER_ID_CA_SHA256=$(fp inter)/" "$here/../scripts/verify-apple-pkg.sh" > "$w/v.sh"
grep -q "$(fp root)" "$w/v.sh" && grep -q "$(fp inter)" "$w/v.sh" || { echo "FAIL: verify-apple-pkg: could not pin the test's anchors"; exit 1; }

mk() {   # $1 = out, $2 = signing key, $3 = certs (comma-separated names), $4 = tamper: none, toc, file
  python3 -I - "$w" "$@" <<'PY'
import base64, hashlib, os, struct, subprocess, sys, zlib
w, out, signkey, certs, tamper = sys.argv[1:6]
files = [("Distribution", b"<installer-gui-script/>\n"), ("Payload", b"payload bytes " * 300)]
def der(n):
    return subprocess.run([os.environ["OPENSSL"], "x509", "-in", "%s/%s.pem" % (w, n), "-outform", "DER"], check=True, capture_output=True).stdout
x509 = "".join("<X509Certificate>%s</X509Certificate>" % base64.b64encode(der(n)).decode() for n in certs.split(","))
off = 20 + 256; fx = ""; heap = b""
for i, (name, data) in enumerate(files):
    fx += ('<file id="%d"><name>%s</name><type>file</type><data><offset>%d</offset><length>%d</length><size>%d</size>'
           '<encoding style="application/octet-stream"/><archived-checksum style="sha1">%s</archived-checksum>'
           '<extracted-checksum style="sha1">%s</extracted-checksum></data></file>'
           % (i + 1, name, off, len(data), len(data), hashlib.sha1(data).hexdigest(), hashlib.sha1(data).hexdigest()))
    off += len(data); heap += data
def toc(extra):
    return ('<?xml version="1.0" encoding="UTF-8"?><xar><toc><checksum style="sha1"><offset>0</offset><size>20</size></checksum>'
            '<signature style="RSA"><offset>20</offset><size>256</size><KeyInfo xmlns="http://www.w3.org/2000/09/xmldsig#">'
            '<X509Data>%s</X509Data></KeyInfo></signature>%s%s</toc></xar>' % (x509, fx, extra)).encode()
ctoc = zlib.compress(toc(""))
ck = hashlib.sha1(ctoc).digest()
open(w + "/ctoc", "wb").write(ctoc)
sig = subprocess.run([os.environ["OPENSSL"], "dgst", "-sha1", "-sign", "%s/%s.key" % (w, signkey), w + "/ctoc"], check=True, capture_output=True).stdout
if tamper == "toc": ctoc = zlib.compress(toc("<file id=\"9\"><name>Injected</name></file>"))
if tamper == "file": heap = heap[:-1] + b"X"
hdr = struct.pack(">4sHHQQI", b"xar!", 28, 1, len(ctoc), 0, 1)
open(out, "wb").write(hdr + ctoc + ck + sig + heap)
PY
}
v() {   # $1 = exit code wanted, $2 = text the message must contain, $3 = what it proves, $4 = pkg, $5 = signer
  _rc=0; sh "$w/v.sh" "$4" "$5" > "$w/out" 2>&1 || _rc=$?
  [ "$_rc" = "$1" ] || fail "$3: want exit $1, got $_rc: $(cat "$w/out")"
  grep -qF -- "$2" "$w/out" || fail "$3: the message lacks '$2': $(cat "$w/out")"
  [ "$(wc -l < "$w/out" | tr -d ' ')" = 1 ] || fail "$3: say it in one line: $(cat "$w/out")"
}

mk "$w/good.pkg" leaf leaf,inter,root none
v 0 "signed by $SIGNER" "a pkg the pinned chain signed verifies" "$w/good.pkg" "$SIGNER"
v 1 "it is signed by '$SIGNER', not the pinned 'Developer ID Installer: Swift Open Source (V9AUD2URP3)'" \
  "another signer is refused" "$w/good.pkg" "Developer ID Installer: Swift Open Source (V9AUD2URP3)"
mk "$w/toc.pkg" leaf leaf,inter,root toc
v 1 "does not match the checksum in its heap" "a changed table of contents is refused" "$w/toc.pkg" "$SIGNER"
mk "$w/file.pkg" leaf leaf,inter,root file
v 1 "file Payload does not match its archived checksum" "a changed file is refused" "$w/file.pkg" "$SIGNER"
mk "$w/self.pkg" selfleaf selfleaf none
v 1 "does not carry the pinned Developer ID Certification Authority" "a self-signed leaf is refused" "$w/self.pkg" "$SIGNER"
mk "$w/rogue.pkg" rogueleaf rogueleaf,roguei,root none
v 1 "does not carry the pinned Developer ID Certification Authority" "an intermediate of the same name but not the pinned one is refused" "$w/rogue.pkg" "$SIGNER"
mk "$w/smuggled.pkg" rogueleaf rogueleaf,inter,root none
v 1 "does not chain to Apple Root CA through Developer ID Certification Authority" "a leaf the pinned intermediate did not issue is refused, though the pinned certificates ride along" "$w/smuggled.pkg" "$SIGNER"
mk "$w/plain.pkg" plain plain,inter,root none
v 1 "is not a Developer ID Installer certificate" "a leaf the pinned intermediate issued without Apple's installer marker is refused" "$w/plain.pkg" "$SIGNER"
mk "$w/otherkey.pkg" other leaf,inter,root none
v 1 "its signature does not" "a signature by another key is refused" "$w/otherkey.pkg" "$SIGNER"
printf 'not a xar\n' > "$w/text.pkg"
v 2 "not a xar archive" "a file that is no xar is unreadable" "$w/text.pkg" "$SIGNER"
v 2 "cannot read it" "a missing pkg is unreadable" "$w/missing.pkg" "$SIGNER"
_rc=0; sh "$w/v.sh" "$w/good.pkg" > "$w/out" 2>&1 || _rc=$?
[ "$_rc" = 2 ] || fail "a missing signer argument is a usage error: exit $_rc"
SSL_CERT_FILE="$w/root.pem" v 1 "does not carry the pinned" "the host's trust store adds nothing" "$w/self.pkg" "$SIGNER"
[ "$bad" -eq 0 ] || exit 1
echo "PASS: verify-apple-pkg"
