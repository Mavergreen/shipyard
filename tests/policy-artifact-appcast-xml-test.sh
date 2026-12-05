#!/bin/sh
# platform: host-agnostic
# spec: scripts/artifact-facts.sh -- measure only fields belonging to the single real release enclosure.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/artifact-appcast-xml.XXXXXX");trap 'rm -rf "$w"' EXIT
mkdir "$w/dist" "$w/product"
fail() { printf 'FAIL: artifact appcast XML: %s\n' "$*" >&2;exit 1; }
facts() { sh "$here/scripts/artifact-facts.sh" "$w/dist" 1.0-mavericks.1 "$w/product" > "$w/facts" 2> "$w/err"; }
cat > "$w/dist/appcast.xml" <<'XML'
<rss xmlns:version="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <item><description><![CDATA[Unrelated RSS item]]></description></item>
    <item>
      <!-- <enclosure url="https://example.invalid/other.pkg" length="12"/> -->
      <version:shortVersionString>1.0-mavericks.1</version:shortVersionString>
      <version:minimumSystemVersion>10.9.5</version:minimumSystemVersion>
      <description><![CDATA[
<style>body{color:red}</style>
<p>Release notes.</p>
]]></description>
      <enclosure length="4096"
        url="https://example.invalid/1.0-mavericks.1/pkg&amp;name.pkg"/>
    </item>
  </channel>
</rss>
XML
facts || fail "cannot measure well-formed release feed: $(cat "$w/err")"
grep -qxF 'appcast appcast.xml 1.0-mavericks.1 pkg&name.pkg 4096 10.9.5' "$w/facts" || fail "wrong release fields: $(cat "$w/facts")"
digest=$(printf '<p>Release notes.</p>\n' | shasum -a 256 | cut -d' ' -f1)
grep -qxF "appcast-notes appcast.xml $digest" "$w/facts" || fail 'notes came from an unrelated RSS item'
cp "$w/dist/appcast.xml" "$w/source.xml"
for invalid in duplicate-enclosure duplicate-url; do
  case "$invalid" in
    duplicate-enclosure) awk '
      /^[[:space:]]*<enclosure length=/ {print "<enclosure url=\"https://example.invalid/p.pkg\" length=\"4096\"/>"}
      {print}
    ' "$w/source.xml" > "$w/dist/appcast.xml";;
    duplicate-url) sed 's/<enclosure length=/<enclosure url="https:\/\/example.invalid\/p.pkg" length=/' \
      "$w/source.xml" > "$w/dist/appcast.xml";;
  esac
  facts && fail "$invalid supplied release evidence"
  grep -q 'appcast' "$w/err" || fail "$invalid gave no useful diagnostic: $(cat "$w/err")"
  ! grep -qx 'end-of-facts' "$w/facts" || fail "$invalid completed a distribution fact stream"
done

printf 'expected 1.0-mavericks.1\nasset payloadXpkg 4096\nappcast appcast.xml 1.0-mavericks.1 payload.pkg 4096 10.9.5\nend-of-facts\n' > "$w/asset-facts"
sh "$here/scripts/check-artifact-conformance.sh" < "$w/asset-facts" > "$w/out" 2> "$w/err" &&
 fail 'regex lookalike satisfied the enclosure asset name'
grep -q 'not among the published assets' "$w/err" || fail "unrelated asset gave the wrong failure: $(cat "$w/err")"

printf 'Release notes.\n' > "$w/notes"
sh "$here/scripts/gen_appcast.sh" 'Research & Tools <beta>' 1.0-mavericks.1 \
 'https://example.invalid/1.0-mavericks.1/pkg&name.pkg' 10.9.5 "$w/notes" 'length="4096"' > "$w/dist/appcast.xml"
facts || fail "the generator produced XML the shared reader cannot measure: $(cat "$w/err")"
grep -qxF 'enclosure-url appcast.xml https://example.invalid/1.0-mavericks.1/pkg&name.pkg' "$w/facts" ||
 fail 'the generator did not preserve the actual enclosure URL'

# spec: scripts/check-artifact-conformance.sh -- a source-bound release enclosure cannot come from a different repository or host.
release_enclosure() {
  want=$1;url=$2;status=0
  {
    printf 'expected 1.0-mavericks.1\nrepository Mavergreen/Example\n'
    printf 'asset sample.pkg 4096\nappcast appcast.xml 1.0-mavericks.1 sample.pkg 4096 10.9.5\n'
    printf 'enclosure-url appcast.xml %s\nend-of-facts\n' "$url"
  } > "$w/release-facts"
  sh "$here/scripts/check-artifact-conformance.sh" < "$w/release-facts" > "$w/out" 2> "$w/err" || status=$?
  [ "$status" = "$want" ] || fail "$url returned $status: $(cat "$w/err")"
  [ "$want" = 0 ] || grep -q 'enclosure-url' "$w/err" || fail "the enclosure origin failure was hidden: $(cat "$w/err")"
}
release_enclosure 1 'https://github.com/Mavergreen/Elsewhere/releases/download/1.0-mavericks.1/sample.pkg'
release_enclosure 1 'https://archive.invalid/Mavergreen/Example/releases/download/1.0-mavericks.1/sample.pkg'
release_enclosure 1 'https://github.com/Mavergreen/Example/releases/download/1.0-mavericks.1/hidden/sample.pkg'
release_enclosure 1 'https://github.com/Mavergreen/Example/releases/download/1.0-mavericks.1/hidden%2Fsample.pkg'
release_enclosure 1 'https://github.com/Mavergreen/Example/releases/download/1.0-mavericks.1/%2e%2e'
release_enclosure 0 'https://github.com/mavergreen/example/releases/download/1.0-mavericks.1/sample.pkg'
release_enclosure 0 'https://github.com/Mavergreen/Example/releases/download/v1.0-mavericks.1/sample.pkg'
. "$here/scripts/lib/release-enclosure.sh"
if printf '%s\n' 'https://github.com/Mavergreen/Example/releases/download/01/sample.pkg' |
  shipyard_release_enclosure_url Mavergreen/Example 1 1;then
 fail 'numeric-looking release tags must compare as exact text'
fi
printf 'PASS: policy-artifact-appcast-xml\n'
