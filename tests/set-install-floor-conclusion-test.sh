#!/bin/sh
# platform: host-agnostic
# spec: scripts/set_install_floor.sh header -- conclusion metadata is opt-in, primary-only, and script bodies survive XML packaging.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d "${TMPDIR:-/tmp}/floor-conclusion.XXXXXX")
trap 'chmod -R u+rwx "$T"; rm -rf "$T"' EXIT
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
SD=$(sh "$ROOT/scripts/fetch_stevedore.sh")
fail() { echo "FAIL: $*" >&2; exit 1; }
mkdir -p "$T/root/usr/local/mavergreen/conclusion" "$T/with spaces"
printf fixture > "$T/root/usr/local/mavergreen/conclusion/file"
for part in main part; do
  id=dev.mavergreen.conclusion; [ "$part" = main ] || id=$id.part-2
  "$SD" component --root "$T/root" --identifier "$id" --version 1.0 --install-location / --mtime "$SOURCE_DATE_EPOCH" --out "$T/$part.pkg"
done
build() { sh "$ROOT/scripts/set_install_floor.sh" --identifier dev.mavergreen.conclusion --title Conclusion --component "$T/main.pkg" --base-version 1.0.9 "$@" >"$T/stdout" 2>"$T/stderr"; }
build --out "$T/default.pkg" || fail 'default package'
"$SD" expand "$T/default.pkg" "$T/default"
cmp "$ROOT/tests/fixtures/installer-conclusion/default.xml" "$T/default/Distribution" || fail 'default Distribution bytes changed'
n=0
for action in none None RequireRestart RecommendRestart RequireLogout; do
  n=$((n + 1))
  build --on-conclusion "$action" --component "$T/part.pkg" --out "$T/static-$n.pkg" || { cat "$T/stderr" >&2; fail "static $action"; }
  "$SD" expand "$T/static-$n.pkg" "$T/static-$n"
  python3 - "$T/static-$n/Distribution" "$action" <<'PY'
import sys, xml.etree.ElementTree as E
r=E.parse(sys.argv[1]).getroot()
refs=[x for x in r.findall('pkg-ref') if x.text and x.text.strip().startswith('#')]
assert len(refs)==3
for x in refs:
    assert x.get('onConclusion') == (sys.argv[2] if x.get('id')=='dev.mavergreen.conclusion' else 'none')
    assert 'onConclusionScript' not in x.attrib
assert r.find('script') is None
PY
done
cat > "$T/with spaces/policy.js" <<'JS'
var marker = "]]>"; // a literal XML delimiter must survive
var quoted = "<>&\"'"; // $HOME `id` and \ stay literal
if (quoted.length < 99 && quoted.indexOf("&") >= 0) { return "RequireRestart"; }
return "None";
JS
build --on-conclusion RequireLogout --on-conclusion-script "$T/with spaces/policy.js" --component "$T/part.pkg" --out "$T/with spaces/dynamic.pkg" || { cat "$T/stderr" >&2; fail 'dynamic package'; }
"$SD" expand "$T/with spaces/dynamic.pkg" "$T/dynamic"
python3 - "$T/dynamic/Distribution" "$T/with spaces/policy.js" <<'PY'
import sys, xml.etree.ElementTree as E
r=E.parse(sys.argv[1]).getroot()
assert r.find('options').get('require-scripts') == 'true'
s=r.findall('script'); assert len(s)==1
body=open(sys.argv[2]).read()
assert s[0].text == '\nfunction mavergreenOnConclusion() {\n'+body+'}\n'
refs=[x for x in r.findall('pkg-ref') if x.text and x.text.strip().startswith('#')]
assert len(refs)==3
for x in refs:
    if x.get('id')=='dev.mavergreen.conclusion':
        assert x.get('onConclusion')=='RequireLogout'
        assert x.get('onConclusionScript')=='mavergreenOnConclusion()'
    else:
        assert x.get('onConclusion')=='none'
        assert 'onConclusionScript' not in x.attrib
assert len(r.findall('.//*[@onConclusionScript]'))==1
PY
printf 'return "None"; // no ending newline' > "$T/no-newline.js"
build --on-conclusion-script "$T/no-newline.js" --out "$T/comment.pkg" || fail 'trailing line comment must not consume wrapper brace'
"$SD" expand "$T/comment.pkg" "$T/comment"
python3 - "$T/comment/Distribution" <<'PY'
import sys, xml.etree.ElementTree as E
assert E.parse(sys.argv[1]).getroot().find('script').text.endswith('// no ending newline\n}\n')
PY
: > "$T/empty.js"
refuse() {
  printf original > "$T/preserve.pkg"
  rc=0; build --out "$T/refused.pkg" "$@" || rc=$?
  [ "$rc" = 2 ] && [ ! -e "$T/refused.pkg" ] || fail "invalid input must refuse without partial output: $* (exit $rc)"
  rc=0; build --out "$T/preserve.pkg" "$@" || rc=$?
  [ "$rc" = 2 ] && [ "$(cat "$T/preserve.pkg")" = original ] || fail 'invalid input replaced existing output'
}
refuse --on-conclusion ''; refuse --on-conclusion restart; refuse --on-conclusion 'RequireRestart" bogus="yes'
refuse --on-conclusion-script ''; refuse --on-conclusion-script "$T/missing.js"
refuse --on-conclusion-script "$T/empty.js"; refuse --on-conclusion-script "$T/with spaces"
printf 'return "None";\n' > "$T/unreadable.js"; chmod 000 "$T/unreadable.js"
if [ ! -r "$T/unreadable.js" ]; then refuse --on-conclusion-script "$T/unreadable.js"; fi
rc=0; build --out "$T/missing-value.pkg" --on-conclusion-script || rc=$?
[ "$rc" = 2 ] && [ ! -e "$T/missing-value.pkg" ] || fail 'missing option argument'
echo 'PASS: set-install-floor conclusion metadata'
