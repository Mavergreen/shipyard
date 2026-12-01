#!/bin/sh
# platform: host-agnostic
#   usage: set_install_floor.sh --identifier ID --title T --component COMP.pkg [--component PART.pkg]...
#            --out OUT.pkg
#            [--resources DIR] [--welcome FILE] [--license FILE] [--conclusion FILE]
#            [--on-conclusion ACTION] [--on-conclusion-script FILE]
#            [--require-scripts] [--host-arch x86_64] [--min-os 10.9.5] [--base-version V]
#          FILE for --welcome, --license and --conclusion names a file inside --resources.
#          --on-conclusion sets only the primary component: none (legacy default), None,
#          RequireRestart, RecommendRestart or RequireLogout. --on-conclusion-script reads a
#          nonempty readable regular file of JavaScript function BODY, embeds it in
#          mavergreenOnConclusion(), and enables require-scripts. That function must return an
#          Apple conclusion string (canonical None, RequireRestart, RecommendRestart or RequireLogout).
#          Apple documents GUI evaluation instead of the static action; static is not an error
#          fallback. The body must catch errors and return its own conservative value when needed.
#          Native 10.9 installer -query RestartAction reads only static metadata, not this callback.
#          A missing/empty/unreadable body is a usage error before any output. The body is escaped
#          as XML text (including literal ]]>), preserving the decoded JavaScript.
#          Without these options the Distribution is unchanged; base/part actions stay none.
#          Wraps a flat component pkg into a distributable product archive that enforces a hard OS
#          install floor (default MAVERICKS_MIN_OS, the single source of truth for "the Mavericks
#          install floor" across the family) via a Distribution -- a bare component
#          cannot express an OS floor. Generates distribution.xml from flags, runs
#          stevedore product, then self-checks that the floor made it into the output pkg. Every archive
#          also carries dev.mavergreen.base (built via build-base-component.sh, --base-version picks
#          its version; default: the base's own default) and lists it FIRST in the choices-outline,
#          so its postinstall -- which installs or upgrades /usr/local/bin/mavergreen -- runs before
#          the product's postinstall runs the helper. The base component is built into a private
#          temp directory, not the caller's --component directory, so a caller that globs that
#          directory afterward never sees it.
#          --component repeats: the first is the product's own component; each further one is a part,
#          listed after it in the order given, whose identifier must be <first's identifier>.part-N
#          with N = 2, 3, ... and which must carry no scripts.
# spec: tests/shipyard-package-pkg-test.sh -- package-pkg.sh's own integration coverage exercises
#       --host-arch end to end (both architectures must reach the Distribution).
# spec: tests/set-install-floor-base-test.sh -- the base component must be first in the
#       choices-outline: Installer runs the components' postinstalls in Distribution order, after
#       every payload has landed, so only a base listed first has installed or upgraded the helper
#       by the time the product's postinstall runs it.
set -eu

MIN_OS="${MAVERICKS_MIN_OS:-10.9.5}"
ID=""; TITLE=""; COMPONENT=""; PARTS=""; OUT=""; RES=""; WELCOME=""; LICENSE=""; CONCLUSION=""
REQSCRIPTS="false"; HOSTARCH=""; BASEVER=""
ON_CONCLUSION="none"; ON_CONCLUSION_SCRIPT=""; HAS_CONCLUSION_SCRIPT=false

while [ $# -gt 0 ]; do
  case "$1" in
    --identifier|--title|--component|--out|--resources|--welcome|--license|--conclusion|--host-arch|--min-os|--base-version|--on-conclusion|--on-conclusion-script)
      [ $# -ge 2 ] || { echo "productbuild_floor: $1 needs a value" >&2; exit 2; } ;;
  esac
  case "$1" in
    --identifier) ID="$2"; shift 2;;
    --title) TITLE="$2"; shift 2;;
    --component) if [ -z "$COMPONENT" ]; then COMPONENT="$2"; else PARTS="$PARTS$2
"; fi; shift 2;;
    --out) OUT="$2"; shift 2;;
    --resources) RES="$2"; shift 2;;
    --welcome) WELCOME="$2"; shift 2;;
    --license) LICENSE="$2"; shift 2;;
    --conclusion) CONCLUSION="$2"; shift 2;;
    --on-conclusion) ON_CONCLUSION="$2"; shift 2;;
    --on-conclusion-script) ON_CONCLUSION_SCRIPT="$2"; HAS_CONCLUSION_SCRIPT=true; shift 2;;
    --require-scripts) REQSCRIPTS="true"; shift;;
    --host-arch) HOSTARCH="$2"; shift 2;;
    --min-os) MIN_OS="$2"; shift 2;;
    --base-version) BASEVER="$2"; shift 2;;
    *) echo "productbuild_floor: unknown arg: $1" >&2; exit 2;;
  esac
done
case "$ON_CONCLUSION" in
  none|None|RequireRestart|RecommendRestart|RequireLogout) ;;
  *) echo "productbuild_floor: invalid --on-conclusion action: $ON_CONCLUSION" >&2; exit 2;;
esac
if [ "$HAS_CONCLUSION_SCRIPT" = true ]; then
  [ -f "$ON_CONCLUSION_SCRIPT" ] && [ -r "$ON_CONCLUSION_SCRIPT" ] && [ -s "$ON_CONCLUSION_SCRIPT" ] \
    || { echo "productbuild_floor: --on-conclusion-script needs a nonempty readable regular file: $ON_CONCLUSION_SCRIPT" >&2; exit 2; }
  REQSCRIPTS=true
fi
[ -n "$ID" ] && [ -n "$TITLE" ] && [ -n "$COMPONENT" ] && [ -n "$OUT" ] \
  || { echo "productbuild_floor: need --identifier --title --component --out" >&2; exit 2; }
[ "$ID" != dev.mavergreen.base ] \
  || { echo "productbuild_floor: --identifier may not be dev.mavergreen.base -- the base component is added automatically" >&2; exit 2; }
[ -z "$CONCLUSION" ] || [ -n "$RES" ] \
  || { echo "productbuild_floor: --conclusion needs --resources, the directory holding the file" >&2; exit 2; }
case "$WELCOME" in
  */*|*'"'*|*'&'*|*'<'*) echo "productbuild_floor: --welcome must be a plain file name, no / \" & or < -- it is interpolated into the Distribution XML" >&2; exit 2;;
esac
case "$LICENSE" in
  */*|*'"'*|*'&'*|*'<'*) echo "productbuild_floor: --license must be a plain file name, no / \" & or < -- it is interpolated into the Distribution XML" >&2; exit 2;;
esac
case "$CONCLUSION" in
  */*|*'"'*|*'&'*|*'<'*) echo "productbuild_floor: --conclusion must be a plain file name, no / \" & or < -- it is interpolated into the Distribution XML" >&2; exit 2;;
esac
[ -z "$RES" ] || [ -z "$WELCOME" ] || [ -f "$RES/$WELCOME" ] \
  || { echo "productbuild_floor: --welcome file not found: $RES/$WELCOME" >&2; exit 2; }
[ -z "$RES" ] || [ -z "$LICENSE" ] || [ -f "$RES/$LICENSE" ] \
  || { echo "productbuild_floor: --license file not found: $RES/$LICENSE" >&2; exit 2; }
[ -z "$CONCLUSION" ] || [ -f "$RES/$CONCLUSION" ] \
  || { echo "productbuild_floor: --conclusion file not found: $RES/$CONCLUSION" >&2; exit 2; }
[ -f "$COMPONENT" ] || { echo "productbuild_floor: no component pkg: $COMPONENT" >&2; exit 1; }

COMP_BASE=$(basename "$COMPONENT")
[ "$COMP_BASE" != mavergreen-base.pkg ] || { echo "productbuild_floor: the product component may not be named mavergreen-base.pkg" >&2; exit 2; }
PART_LINES=""; PART_REFS=""
if [ -n "$PARTS" ]; then
  _facts() { sh "$(dirname "$0")/pkg_read.sh" facts "$1" || { echo "productbuild_floor: cannot read $1" >&2; exit 1; }; }
  _ids() { sed -n 's/^component \([^ ]*\) version .*/\1/p'; }
  _f="$(_facts "$COMPONENT")"
  MAINID="$(printf '%s\n' "$_f" | _ids)"
  case "$MAINID" in
    ''|*' '*|*'
'*) echo "productbuild_floor: $COMPONENT must hold exactly one component" >&2; exit 2;;
  esac
  _seen="$COMP_BASE"; _n=1
  _oifs=$IFS; IFS='
'
  set -f
  for _p in $PARTS; do
    _n=$((_n + 1)); _want="$MAINID.part-$_n"
    [ -f "$_p" ] || { echo "productbuild_floor: no component pkg: $_p" >&2; exit 1; }
    _pb=$(basename "$_p")
    case "$_pb" in
      mavergreen-base.pkg|*'"'*|*'&'*|*'<'*) echo "productbuild_floor: part $_p may not be named mavergreen-base.pkg or hold \" & or <" >&2; exit 2;;
    esac
    for _s in $_seen; do
      [ "$_s" != "$_pb" ] || { echo "productbuild_floor: two components share the file name $_pb" >&2; exit 2; }
    done
    _seen="$_seen
$_pb"
    _f="$(_facts "$_p")"
    _pid="$(printf '%s\n' "$_f" | _ids)"
    [ "$_pid" = "$_want" ] \
      || { echo "productbuild_floor: component $_p has identifier ${_pid:-none}, expected $_want" >&2; exit 2; }
    ! printf '%s\n' "$_f" | grep -q "^component $_pid script " \
      || { echo "productbuild_floor: part $_p ($_pid) carries scripts; only the first component may" >&2; exit 2; }
    PART_LINES="$PART_LINES$_pid $_pb
"
  done
  set +f; IFS=$_oifs
fi
BASEDIR=$(mktemp -d "${TMPDIR:-/tmp}/mavergreen-base.XXXXXX")
DIST="$BASEDIR/distribution.xml"
trap 'rm -rf "$BASEDIR"' EXIT
EPOCH="$(sh "$(dirname "$0")/source-date-epoch.sh")"
STEVEDORE="$(sh "$(dirname "$0")/fetch_stevedore.sh")"

BASE="$BASEDIR/mavergreen-base.pkg"
if [ -n "$BASEVER" ]; then
  sh "$(dirname "$0")/build-base-component.sh" --version "$BASEVER" --out "$BASE" >&2
else
  sh "$(dirname "$0")/build-base-component.sh" --out "$BASE" >&2
fi

_opts="customize=\"never\" require-scripts=\"$REQSCRIPTS\""
[ -n "$HOSTARCH" ] && _opts="$_opts hostArchitectures=\"$HOSTARCH\""

{
  echo '<?xml version="1.0" encoding="utf-8"?>'
  echo '<installer-gui-script minSpecVersion="1">'
  echo "    <title>$TITLE</title>"
  [ -n "$WELCOME" ] && echo "    <welcome file=\"$(basename "$WELCOME")\" mime-type=\"text/html\"/>"
  [ -n "$LICENSE" ] && echo "    <license file=\"$(basename "$LICENSE")\"/>"
  [ -n "$CONCLUSION" ] && echo "    <conclusion file=\"$(basename "$CONCLUSION")\" mime-type=\"text/html\"/>"
  echo "    <allowed-os-versions><os-version min=\"$MIN_OS\"/></allowed-os-versions>"
  echo "    <options $_opts/>"
  echo '    <choices-outline>'
  echo '        <line choice="default">'
  echo '            <line choice="dev.mavergreen.base"/>'
  echo "            <line choice=\"$ID\"/>"
  printf '%s' "$PART_LINES" | while read -r _pid _pb; do echo "            <line choice=\"$_pid\"/>"; done
  echo '        </line>'
  echo '    </choices-outline>'
  echo '    <choice id="default"/>'
  echo '    <choice id="dev.mavergreen.base" visible="false"><pkg-ref id="dev.mavergreen.base"/></choice>'
  echo "    <choice id=\"$ID\" visible=\"false\"><pkg-ref id=\"$ID\"/></choice>"
  printf '%s' "$PART_LINES" | while read -r _pid _pb; do echo "    <choice id=\"$_pid\" visible=\"false\"><pkg-ref id=\"$_pid\"/></choice>"; done
  if [ "$HAS_CONCLUSION_SCRIPT" = true ]; then
    printf '    <script>\nfunction mavergreenOnConclusion() {\n'
    # platform: pinned stevedore rejects CDATA; Apple permits escaped script text. awk prints a final
    #           newline even for an unterminated input line, so // cannot consume the wrapper brace.
    LC_ALL=C awk '{ gsub(/&/, "\\&amp;"); gsub(/</, "\\&lt;"); gsub(/>/, "\\&gt;"); print }' < "$ON_CONCLUSION_SCRIPT" || exit 1
    printf '}\n</script>\n'
  fi
  echo '    <pkg-ref id="dev.mavergreen.base" version="0" onConclusion="none">mavergreen-base.pkg</pkg-ref>'
  _on_script=""
  [ "$HAS_CONCLUSION_SCRIPT" = false ] || _on_script=' onConclusionScript="mavergreenOnConclusion()"'
  echo "    <pkg-ref id=\"$ID\" version=\"0\" onConclusion=\"$ON_CONCLUSION\"$_on_script>$COMP_BASE</pkg-ref>"
  printf '%s' "$PART_LINES" | while read -r _pid _pb; do echo "    <pkg-ref id=\"$_pid\" version=\"0\" onConclusion=\"none\">$_pb</pkg-ref>"; done
  echo '</installer-gui-script>'
} > "$DIST"

set -- product --distribution "$DIST" --package "$BASE" --package "$COMPONENT"
_oifs=$IFS; IFS='
'
set -f
for _p in $PARTS; do set -- "$@" --package "$_p"; done
set +f; IFS=$_oifs
set -- "$@" --mtime "$EPOCH"
[ -z "$RES" ] || set -- "$@" --resources "$RES"
"$STEVEDORE" "$@" --out "$OUT" >&2

X=$(mktemp -d "${TMPDIR:-/tmp}/pkgfloor.XXXXXX")
"$STEVEDORE" expand "$OUT" "$X/x" >&2
got=$(grep -o 'os-version min="[0-9.]*"' "$X/x/Distribution" || true)
first="$(sed -n 's/.*<line choice="\([^"]*\)".*/\1/p' "$X/x/Distribution" | grep -v '^default$' | head -1)"
concl="$(grep -c '<conclusion file=' "$X/x/Distribution" || true)"
rm -rf "$X"
[ "$got" = "os-version min=\"$MIN_OS\"" ] \
  || { echo "productbuild_floor: FLOOR MISSING/WRONG in $OUT (got: ${got:-none}, want $MIN_OS)" >&2; exit 1; }
[ "$first" = dev.mavergreen.base ] \
  || { echo "productbuild_floor: dev.mavergreen.base is not first in $OUT" >&2; exit 1; }
[ -z "$CONCLUSION" ] || [ "$concl" -ge 1 ] \
  || { echo "productbuild_floor: the conclusion pane did not make it into $OUT" >&2; exit 1; }
echo "productbuild_floor: $OUT built, install floor $MIN_OS enforced"
