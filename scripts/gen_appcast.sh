#!/bin/sh
# platform: host-agnostic
#   usage: gen_appcast.sh <channel-title> <version> <pkg-url> <min-os> <notes-file> <enclosure-attrs>
#          gen_appcast.sh --render-notes <notes-file>      # emit just the HTML fragment (test seam)
#          Generates the Sparkle feed (<short name>.xml) for ONE release, to stdout. Fails if the notes file is
#          missing or empty: the notes ARE the release's <description>.
#          Release notes (docs/release-notes/vX.Y.Z.md) are rendered from Markdown to a subset of
#          HTML, inlined into the <description> CDATA:
#            `## Heading`            -> <h2>Heading</h2>
#            `### Heading`           -> <h3>Heading</h3>       (the generated upstream/ingredient
#                                                                sections)
#            contiguous `- ` bullets -> <ul><li>...</li></ul>  (continuation lines fold into the
#                                                                item)
#            `[text](scheme:url)`    -> <a href="...">text</a> (upstream-notes.sh links upstream's
#                                                                notes)
#            `**bold**`              -> <strong>bold</strong>
#            `*italic*`              -> <em>italic</em>
#            `---` on its own line   -> <hr>                   (release-notes.sh's footer rule)
#            blank-line-separated prose (incl. the trailing `Requires...`) -> <p>...</p>
#          <enclosure-attrs> is the `sparkle:edSignature="..." length="..."` string that
#          `sign_update -s <key> <pkg>` prints -- passed in, so this script needs no signing key and
#          stays a pure text transform, unit-testable via --render-notes.
# platform: Sparkle 1.x shows the <description> in a WebView, which treats the CDATA as HTML; feeding
#           it raw Markdown collapsed the notes into one line-joined blob.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "The build must
#       also run natively ON 10.9" -- the renderer is deliberately dependency-free (pure awk, no
#       pandoc/cmark) so it runs identically on the 10.9 dev box's BSD/BWK awk and on a modern CI
#       runner.
set -eu

md_to_html() {
  awk '
    function esc(s) {                       # HTML-escape before we inject our own tags
      gsub(/&/, "\\&amp;", s)
      gsub(/</, "\\&lt;",  s)
      gsub(/>/, "\\&gt;",  s)
      return s
    }
    function inline(s,   r, before, m, i) { # links, **bold**, *italic* (BWK awk: no gensub backrefs)
      s = esc(s)
      r = ""
      # spec: tests/gen_appcast.bats "leaves brackets that are not a link alone" -- only a
      #       scheme-qualified target is a link, so prose like "[the docs] (later)" stays prose.
      while (match(s, /\[[^]]+\]\([a-z]+:[^) ]+\)/)) {
        before = substr(s, 1, RSTART - 1)
        m = substr(s, RSTART + 1, RLENGTH - 2)          # text](url
        i = index(m, "](")
        r = r before "<a href=\"" substr(m, i + 2) "\">" substr(m, 1, i - 1) "</a>"
        s = substr(s, RSTART + RLENGTH)
      }
      s = r s
      r = ""
      while (match(s, /\*\*[^*]+\*\*/)) {
        before = substr(s, 1, RSTART - 1)
        m = substr(s, RSTART + 2, RLENGTH - 4)
        r = r before "<strong>" m "</strong>"
        s = substr(s, RSTART + RLENGTH)
      }
      s = r s
      r = ""
      while (match(s, /\*[^*]+\*/)) {
        before = substr(s, 1, RSTART - 1)
        m = substr(s, RSTART + 1, RLENGTH - 2)
        r = r before "<em>" m "</em>"
        s = substr(s, RSTART + RLENGTH)
      }
      return r s
    }
    function flush_li() { if (li != "") { print "<li>" inline(li) "</li>"; li = "" } }
    function close_block() {
      if (mode == "p")  { if (p != "") print "<p>" inline(p) "</p>"; p = "" }
      else if (mode == "ul") { flush_li(); print "</ul>" }
      mode = ""
    }
    { line = $0 }
    line ~ /^[[:space:]]*$/ { close_block(); next }         # blank line closes the current block
    line ~ /^## / {                                         # heading
      close_block()
      print "<h2>" inline(substr(line, 4)) "</h2>"
      next
    }
    line ~ /^### / {
      close_block()
      print "<h3>" inline(substr(line, 5)) "</h3>"
      next
    }
    line ~ /^- / {                                          # bullet item start
      if (mode == "p") close_block()
      if (mode != "ul") { print "<ul>"; mode = "ul" }
      flush_li()
      li = substr(line, 3)
      next
    }
    line ~ /^---[[:space:]]*$/ { close_block(); print "<hr>"; next }   # thematic break (footer rule)
    {                                                       # prose / continuation line
      sub(/^[[:space:]]+/, "", line)
      if (mode == "ul") { li = li " " line }
      else { mode = "p"; p = (p == "" ? line : p " " line) }
    }
    END { close_block() }
  ' "$1"
}

if [ "${1:-}" = "--render-notes" ]; then
  [ $# -eq 2 ] || { echo "usage: gen_appcast.sh --render-notes <notes-file>" >&2; exit 2; }
  [ -f "$2" ] || { echo "release notes not found: $2" >&2; exit 1; }
  [ -s "$2" ] || { echo "release notes empty: $2" >&2; exit 1; }
  md_to_html "$2"
  exit 0
fi

SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)

[ $# -eq 6 ] || { echo "usage: gen_appcast.sh <channel-title> <version> <pkg-url> <min-os> <notes-file> <enclosure-attrs>" >&2; exit 2; }
CHANNEL_TITLE="$1"; VER="$2"; URL="$3"; MINOS="$4"; NOTES_FILE="$5"; ENCLOSURE_ATTRS="$6"

# spec: tests/policy-artifact-appcast-xml-test.sh -- plain-text titles and literal enclosure URLs round-trip through XML.
xml_escape() {
  printf '%s\n' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}
channel_xml=$(xml_escape "$CHANNEL_TITLE")
url_xml=$(xml_escape "$URL")
floor_xml=$(xml_escape "$MINOS")

# spec: tests/sparkle-comparison-key-test.sh -- the updater and appcast share the numeric comparison domain.
BUILD_VER=$(sh "$SELF/sparkle-comparison-key.sh" "$VER") || exit "$?"

[ -f "$NOTES_FILE" ] || { echo "release notes not found: $NOTES_FILE" >&2; exit 1; }
[ -s "$NOTES_FILE" ] || { echo "release notes empty: $NOTES_FILE" >&2; exit 1; }

# platform: Sparkle sorts appcast items by pubDate, which it expects as RFC-822, in UTC.
PUBDATE=$(date -u "+%a, %d %b %Y %H:%M:%S +0000")

cat <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>$channel_xml</title>
    <item>
      <title>Version $VER</title>
      <pubDate>$PUBDATE</pubDate>
      <sparkle:version>$BUILD_VER</sparkle:version>
      <sparkle:shortVersionString>$VER</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$floor_xml</sparkle:minimumSystemVersion>
      <description><![CDATA[
<style>body{font-family:"Helvetica Neue",Helvetica,Arial,sans-serif;font-size:13px;}</style>
$(md_to_html "$NOTES_FILE")
]]></description>
      <enclosure url="$url_xml" type="application/octet-stream" $ENCLOSURE_ATTRS />
    </item>
  </channel>
</rss>
XML
