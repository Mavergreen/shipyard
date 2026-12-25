#!/bin/sh
# platform: host-agnostic
#   usage: artifact-facts.sh dist "$VER" | check-artifact-conformance.sh
#          Reads a fact stream on stdin (see artifact-facts.sh), one record per line:
#            expected      <version>                              the version this release claims to be
#            pkg           <file> <version> <floor> <identifier>  one per shipped .pkg
#            component     <file> <identifier>                    one per component, in Distribution order
#            installs      <file> <path>                          one per installed file or link (%20-encoded)
#            bundle        <file> <path> <CFBundleIdentifier>     one per top-level bundle
#            launchd       <file> <path> <Label>                  one per launchd job
#            manifest      <file> <product> <identifier> <dir>    one per usr/local/mavergreen/<dir>/mavergreen.plist
#            manifest-outside <file> <path>                       one per entry of that manifest's outside (%20-encoded)
#            manifest-generated <file> <path>                     one per entry of that manifest's generated (%20-encoded)
#            manifest-requires-on-host <file> <arch> <spec> <repo|none>  one per entry of that manifest's requires-on-host; repo is what scripts/product-names registers the spec's product to
#            manifest-slim-host <file> <glob>                     one per entry of that manifest's slim-host (%20-encoded)
#            manifest-fat-host <file> yes|no                      whether that product's bin/ or libexec/ holds a fat Mach-O
#            registered    <product> <identifier|none> <repo|none>     what scripts/product-names registers the product to
#            derived       <product> <bundle-id> <label> <app> <feed>  the updater identity product-name.sh derives for it
#            manifest-line <file> <line|none>                     that manifest's line
#            manifest-appcast <file> <url|none>                   that manifest's appcast
#            sparkle       <file> <path> <SUFeedURL>              one per top-level bundle carrying a Sparkle feed
#            repository    <owner/name>                           $GITHUB_REPOSITORY, when set
#            appcast       <file> <version> <enclosure> <length> <minos>  one per Sparkle feed
#            asset         <file> <bytes>                         one per file that will be published
#            standalone    <file> ok|fail [<finding>]             one per <short>-<version>-macos-<arch>.tar.gz, judged by check-standalone-archive.sh (%20-encoded)
#            standalone-text-unused <glob>                        a standalone-text deviation no archive used
#            standalone-install-name-unused <glob>                a standalone-install-name deviation no archive used
#            standalone-flow <file> archive-first|pkg-first       one per standalone archive: whether its repo declares packaging/<short>.standalone-bundled
#            macho         <artifact> <path> <arch> <filetype> <minos> <sdk> <sha256>  one per shipped Mach-O slice
#            cxxabi-defines <artifact> <path> <arch> <symbol> <visible|hidden>  one per C++ runtime symbol a slice defines beyond Recaulk's back-fills
#            cxxabi-loads  <artifact> <path> <arch> <load-path>   one per libc++abi a slice loads other than /usr/lib's or libcxx22's (%20-encoded)
#            libcxx-image <artifact> <path> <arch> <filetype> <install name|-> <guard|no-guard> <std exports> <symtab|no-symtab>  one per C++ slice
#            libcxx-load  <artifact> <path> <arch> <load-path>   one per dylib a C++ slice loads (%20-encoded)
#            bundled       <short> <bundled-short> <path> yes|no <repo|none>  one per line of packaging/<short>.standalone-bundled: yes when <short> requires it (%20-encoded)
#            linkage       <file> ok|fail|buildpath [<path> <finding>]  one per pkg, or per finding of check-pkg-linkage.sh (%20-encoded)
#            linkage-upstream-unused <path>                      a macho-upstream-path deviation no pkg used
#            pure-go       <artifact> <path> <arch> <cgo> <linker> <loads> <platform> <minos> <codesig>
#                                                                 one per arm64 slice an arm64-pure-go deviation covers (macho-pure-go.py)
#            go-trimpath   <artifact> <path> <arch> yes|no|unreadable  one per slice of every Go binary: does its build info record -trimpath=true
#            host-archive  <file> <short> <version|-> <os> <arch> <ext> <repo|none>  one per host archive (scripts/lib/host-archive.sh); repo is what scripts/product-names registers short to
#            host-root     <file> ok|empty|stray <path>  whether every entry is opt/mavergreen/<short>, beneath it or a parent of it: empty when none is beneath it, else the first that is not (%20-encoded)
#            host-elf      <file> <path> <class> <osabi> <type> <machine>  one per ELF file a host archive carries, its header's EI_CLASS, EI_OSABI, e_type and e_machine (%20-encoded)
#            host-interp   <file> <path> <interpreter>            one per program a host archive carries with a PT_INTERP (%20-encoded)
#            host-note     <file> <path> <owner> <type>           one per note in a program's PT_NOTE segments (%20-encoded path)
#            host-near-miss <file>                                one per asset named like a host archive that is not one (scripts/lib/host-archive.sh)
#            notes-render  <notes-file> <sha256>                  digest of gen_appcast.sh --render-notes
#            appcast-notes <appcast-file> [<sha256>]               digest of the appcast's <description> CDATA
#            kext          <file> <path> <id> boot|library        one per kext a "/" payload carries (%20-encoded)
#            kext-exception <file> <id>                           one per id stage_product.sh --boot-kext lists
#            excludelist-script <file> <script>                   a pre/postinstall touching AppleKextExcludeList itself
#            deviation     <check> <reason...>                    a declared, reasoned departure
#            versioning    <short|*> <scheme>                     one per INGREDIENTS.md ## Versioning entry (versioning.sh)
#            abort         <reason...>                            the producer gave up here, and why
#            end-of-facts                                         the producer ran to completion (LAST line)
#          Facts rather than files: the agreement logic is testable without fabricating real .pkg
#          files, and extraction is exercised for real at package time.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact
#       conformance (checked at package time)" -- what this checks and why, on all three axes
#       (itself / neighbours / siblings), lives there.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/sdk-pins.sh"
. "$SELF/deviation-reason.sh"
. "$SELF/lib/standalone-tree.sh"
. "$SELF/lib/vercmp.sh"
. "$SELF/lib/host-archive.sh"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/conformance.XXXXXX")"; trap 'rm -rf "$tmp"' EXIT  # template: 10.9 BSD mktemp requires one
facts="$tmp/facts"; cat > "$facts"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact
#       conformance", "A truncated fact stream fails" -- every check below is a "stay quiet with no
#       records" check, so a truncated stream would pass them all; the producer's exit status is
#       discarded by the pipe (no pipefail), so a sentinel is the only structural fix. Checked here,
#       not via fail(), and abort checked first and separately: neither may be excused by a
#       deviation, or the switch-off would excuse the very check that notices switch-offs.
why="$(sed -n 's/^abort \(..*\)$/\1/p' "$facts" | head -1)"
if [ -n "$why" ]; then
  echo "conformance: artifact-facts.sh aborted: $why" >&2
  echo "conformance: the fact stream cannot be trusted; nothing was checked" >&2
  exit 2
fi

if ! grep -q '^end-of-facts$' "$facts"; then
  echo "conformance: the fact stream is incomplete -- artifact-facts.sh did not run to completion (no end-of-facts record); nothing was checked" >&2
  exit 2
fi

grep '^deviation ' "$facts" > "$tmp/devs" || true
# spec: scripts/deviation-reason.sh -- the ONE matcher, shared with assert_binary_compatible.sh.
deviation_reason() { shipyard_deviation_reason "$tmp/devs" "$@"; }  # $1 = check, $2 = subject (optional)
# spec: SKILL.md "Standalone archive" -- a standalone archive is the pkg's tree, so an entry of one is
#       also the path the pkg installs it at (scripts/lib/standalone-tree.sh), and a deviation declared in
#       pkg terms excuses it.
entry_deviation_reason() {  # $1 = check, $2 = the artifact, $3 = the path inside it
  _edr="$(deviation_reason "$1" "$3")"
  if [ -z "$_edr" ] && _edp="$(shipyard_standalone_entry_pkg_path "$2" "$3")"; then _edr="$(deviation_reason "$1" "$_edp")"; fi
  printf '%s' "$_edr"
}

status=0
fail() {  # $1 = check name, $2 = message, $3 = the artifact it concerns (optional), $4 = the archive or pkg holding $3 (optional)
  # spec: SKILL.md "Artifact conformance" -- a deviation excuses only its OWN check, only for the
  #       artifacts it names, and only with a reason (swift-toolchain's swift.org .pkg is the scoping
  #       example there).
  _c="$1"; _msg="$2"; _file="${3:-}"
  if [ -n "${4:-}" ]; then reason="$(entry_deviation_reason "$_c" "$4" "$_file")"; else reason="$(deviation_reason "$_c" "$_file")"; fi
  if [ -n "$reason" ]; then
    echo "conformance: ${_c}: DECLARED DEVIATION${_file:+ (${_file})} -- $reason"
    return 0
  fi
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Conformance
  #       deviations" -- excusing requires a REASON; a bare "deviation <check>" with none must still
  #       fail here, the same way its sibling above (the completion sentinel) refuses to let any
  #       deviation excuse it -- a switch-off with no reason attached is indistinguishable from a
  #       check nobody wrote.
  if grep -q "^deviation ${_c}\$" "$facts"; then
    echo "conformance: ${_c}: deviation declared with no reason -- state why, or fix the artifact" >&2
    status=1; return 0
  fi
  echo "conformance: ${_c}: ${_msg}" >&2
  status=1
}

expected="$(sed -n 's/^expected \(..*\)$/\1/p' "$facts" | head -1)"
[ -n "$expected" ] || { echo "conformance: no expected version in the fact stream" >&2; exit 2; }

# spec: SKILL.md "Artifact conformance" axis table -- SIBLINGS: the version has the shape of the
#       scheme INGREDIENTS.md's ## Versioning declares for each product the release ships, else of
#       any declared scheme when no manifest names a declared product; <upstream>-mavericks.N with none.
awk '$1 == "versioning" { print $2, $3 }' "$facts" > "$tmp/versioning"
if [ ! -s "$tmp/versioning" ]; then
  case "$expected" in
    *-mavericks.[0-9]*) : ;;
    *) fail scheme "version '$expected' is not <upstream>-mavericks.N" ;;
  esac
else
  awk 'NR == FNR { if ($1 == "manifest") shipped[$3] = 1; next }
       $1 == "*" || ($1 in shipped) { print $2 }' "$facts" "$tmp/versioning" | sort -u > "$tmp/schemes"
  all=no
  if [ ! -s "$tmp/schemes" ]; then awk '{ print $2 }' "$tmp/versioning" | sort -u > "$tmp/schemes"; all=yes; fi
  fits() {
    _shape="$(sh "$SELF/versioning.sh" --shape "$1")" || return 1
    printf '%s\n%s\n' "$expected" "v$expected" | grep -Eq -- "$_shape"
  }
  fit=""; misfit=""
  while read -r _sch; do
    if fits "$_sch"; then fit="$fit $_sch"; else misfit="$misfit $_sch"; fi
  done < "$tmp/schemes"
  if [ "$all" = yes ]; then
    [ -n "$fit" ] || fail scheme "version '$expected' fits none of the schemes INGREDIENTS.md declares:$misfit"
  else
    [ -z "$misfit" ] || fail scheme "version '$expected' does not fit the scheme INGREDIENTS.md declares for what it ships:$misfit"
  fi
fi

# spec: SKILL.md "Artifact conformance" axis table -- ITSELF/NEIGHBOURS: every .pkg agrees with the
#       tag, floor and identifier scheme.
while read -r kind file ver floor ident; do
  [ "$kind" = pkg ] || continue
  [ "$ver" = "$expected" ] \
    || fail version "$file says version $ver, the release is $expected" "$file"
  # platform: a product archive (Distribution) declares an install floor; a component package
  #           (PackageInfo) cannot -- floors are a productbuild concept -- so its minimum lives in the
  #           appcast instead. golang's cross product targets 10.9 but runs on 11.0+, so demanding
  #           10.9.5 of it would be wrong.
  if [ "$floor" = none ]; then
    grep -q "^appcast .* $file [0-9][0-9]* [0-9]" "$facts" \
      || fail floor "$file declares no install floor, and no appcast declares a minimum system version for it" "$file"
  else
    [ "$floor" = 10.9.5 ] \
      || fail floor "$file declares an install floor of $floor, not 10.9.5" "$file"
  fi
  case "$ident" in
    dev.mavergreen.*) : ;;
    *) fail identifier "$file has identifier '$ident', outside dev.mavergreen.*" "$file" ;;
  esac
done < "$facts"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Install layout and
#       identity" -- SIBLINGS: what a pkg installs carries the family's identity. A deviation for these
#       is scoped to the bundle identifier or Label it excuses, not to the pkg that ships it.
dec() { printf '%s' "$1" | sed -e 's/%20/ /g' -e 's/%25/%/g'; }
while read -r kind file path id; do
  [ "$kind" = bundle ] || continue
  case "$id" in
    dev.mavergreen.*) : ;;
    *) fail bundle-id "$file installs $(dec "$path") as '$id', outside dev.mavergreen.*" "$id" ;;
  esac
done < "$facts"
while read -r kind file path label; do
  [ "$kind" = launchd ] || continue
  p="$(dec "$path")"; base="${p##*/}"; base="${base%.plist}"
  case "$label" in
    dev.mavergreen.*) : ;;
    *) fail launchd-label "$file installs $p with Label '$label', outside dev.mavergreen.*" "$label" ;;
  esac
  [ "$base" = "$label" ] \
    || fail launchd-label "$file installs $p with Label '$label' -- a job's plist is named <Label>.plist, or launchctl and every uninstaller look for the wrong file" "$label"
done < "$facts"

# spec: tests/artifact-conformance-test.sh -- a pkg that installs a product carries exactly one
#       manifest, naming a product registered to one of its components; it installs only into
#       that product's tree and what the manifest lists as outside (else uninstall leaves files
#       behind); and its first component is dev.mavergreen.base, whose postinstall installs or
#       upgrades the helper before the product's postinstall runs it. Coverage mirrors
#       scripts/mavergreen.sh uninstall, which removes an outside entry only as an exact file or
#       link, or as a directory whose name ends in one of the bundle extensions render-manifest.sh
#       collapses to, and refuses the shapes outside_shape_ok rejects.
grep '^manifest ' "$facts" > "$tmp/manifests" || true
grep '^component ' "$facts" > "$tmp/components" || true
: > "$tmp/prod-of"
for pk in $(sed -n 's/^pkg \([^ ][^ ]*\) .*/\1/p' "$facts" | sort -u); do
  n="$(awk -v p="$pk" '$2 == p' "$tmp/manifests" | wc -l | tr -d ' ')"
  product_files="$(awk -v p="$pk" '$1 == "installs" && $2 == p && index($3, "usr/local/mavergreen/.base/") != 1' "$facts" | wc -l | tr -d ' ')"
  if [ "$product_files" -gt 0 ] && [ "$n" -ne 1 ]; then
    fail manifest "$pk installs $product_files files but carries $n usr/local/mavergreen/<product>/mavergreen.plist manifests; it must carry exactly one, or nothing can find, update or uninstall what it installed" "$pk"
    continue
  fi
  [ "$n" -eq 1 ] || continue
  read -r _ _ mprod mid mdir <<EOF
$(awk -v p="$pk" '$2 == p' "$tmp/manifests")
EOF
  [ "$mprod" = "$mdir" ] \
    || fail manifest "$pk's manifest names product '$mprod' but sits in usr/local/mavergreen/$(dec "$mdir")" "$pk"
  reg="$(awk -v m="$mprod" '$1 == "registered" && $2 == m { print $3; exit }' "$facts")"
  [ "$reg" = "$mid" ] \
    || fail manifest "$pk's product '$mprod' is not registered to $mid in shipyard's scripts/product-names (registered: ${reg:-none})" "$pk"
  awk -v p="$pk" -v i="$mid" '$2 == p && $3 == i { f = 1 } END { exit !f }' "$tmp/components" \
    || fail manifest "$pk's manifest names identifier $mid, which is not one of its components" "$pk"
  first="$(awk -v p="$pk" '$2 == p { print $3; exit }' "$tmp/components")"
  [ "$first" = dev.mavergreen.base ] \
    || fail base "$pk installs a product but its first component is '${first:-none}', not dev.mavergreen.base -- its postinstall would run the helper before the base had installed or upgraded it" "$pk"
  printf '%s %s\n' "$pk" "$mdir" >> "$tmp/prod-of"
  awk -v p="$pk" -v pr="$mdir" '
    NR == FNR {
      if ($1 != "manifest-outside" || $2 != p) next
      if ($3 == "" || $3 ~ /^\// || $3 ~ /\/$/ || index($3, "//") || index("/" $3 "/", "/./") || index("/" $3 "/", "/../") \
          || $3 == "usr/local/mavergreen" || index($3, "usr/local/mavergreen/") == 1) print "badshape " $3
      else o[$3] = 1
      next
    }
    $1 == "installs" && $2 == p && index($3, "usr/local/mavergreen/" pr "/") != 1 && index($3, "usr/local/mavergreen/.base/") != 1 {
      hit = ""
      if ($3 in o) hit = $3
      else {
        n = split($3, c, "/"); s = c[1]
        for (i = 1; i < n && hit == ""; i++) {
          if ((s in o) && c[i] ~ /\.(app|kext|prefPane|plugin|bundle|framework|jdk)$/) hit = s
          s = s "/" c[i + 1]
        }
      }
      if (hit == "") print "unlisted " $3; else used[hit] = 1
    }
    END { for (k in o) if (!(k in used)) print "unused " k }' "$facts" "$facts" | sort > "$tmp/outside-$pk"
  unlisted=0
  while read -r why op; do
    case "$why" in
      unlisted) unlisted=$((unlisted + 1)); [ "$unlisted" -le 20 ] || continue
        fail manifest "$pk installs $(dec "$op") outside its tree, and its manifest's outside list does not name it -- uninstall would leave it behind" "$pk" ;;
      unused) fail manifest "$pk's manifest lists $(dec "$op") in outside, but the pkg installs nothing it would remove -- uninstall deletes an entry only as that exact file or link, or as a whole .app, .kext, .prefPane, .plugin, .bundle, .framework or .jdk directory" "$pk" ;;
      badshape) fail manifest "$pk's manifest lists outside entry '$(dec "$op")' in a shape the helper refuses to uninstall -- empty, absolute, ending in /, an empty, . or .. segment, or under usr/local/mavergreen" "$pk" ;;
    esac
  done < "$tmp/outside-$pk"
  [ "$unlisted" -le 20 ] \
    || fail manifest "$pk installs $((unlisted - 20)) more files outside its tree that its manifest's outside list does not name" "$pk"
  awk -v p="$pk" '$1 == "manifest-generated" && $2 == p { print $3 }' "$facts" > "$tmp/generated-$pk"
  while IFS= read -r gp; do
    case "$gp" in
      ''|/*|*/|*//*|usr/local/mavergreen|usr/local/mavergreen/*) gbad=1 ;;
      *) case "/$gp/" in *"/./"*|*"/../"*) gbad=1 ;; *) gbad=0 ;; esac ;;
    esac
    [ "$gbad" -eq 0 ] \
      || fail manifest "$pk's manifest lists generated entry '$(dec "$gp")' in a shape the helper refuses to uninstall -- empty, absolute, ending in /, an empty, . or .. segment, or under usr/local/mavergreen" "$pk"
  done < "$tmp/generated-$pk"
done

# spec: tests/artifact-conformance-test.sh -- a requires-on-host entry names x86_64 or arm64 and a product
#       shipyard registers, and never the manifest's own product.
grep '^manifest-requires-on-host ' "$facts" > "$tmp/reqhost" || true
while read -r _ rf ra rs rr; do
  case "$ra" in
    x86_64|arm64) : ;;
    *) fail requires-on-host "$rf requires ${rs%%>=*} on $ra, which is not x86_64 or arm64" "$rf"; continue ;;
  esac
  [ "$rr" != none ] \
    || { fail requires-on-host "$rf requires ${rs%%>=*} on $ra, which is not in shipyard's scripts/product-names" "$rf"; continue; }
  [ "$(awk -v p="$rf" '$2 == p { print $3; exit }' "$tmp/manifests")" != "${rs%%>=*}" ] \
    || fail requires-on-host "$rf requires ${rs%%>=*} on $ra, which is its own product" "$rf"
done < "$tmp/reqhost"

# spec: tests/artifact-conformance-test.sh -- slimming touches only slim-host files, so a product whose
#       bin/ or libexec/ holds fat Mach-O host executables declares where its host payload is.
grep '^manifest-fat-host ' "$facts" > "$tmp/fathost" || true
while read -r _ ff fh; do
  [ "$fh" = yes ] || continue
  awk -v f="$ff" '$1 == "manifest-slim-host" && $2 == f { k = 1 } END { exit !k }' "$facts" \
    || fail slim-host "$ff has fat host executables under bin/ or libexec/ but declares no --slim-host; declare the paths that hold its host programs and the libraries they load" "$ff"
done < "$tmp/fathost"

# spec: tests/artifact-conformance-test.sh -- line identity: an updater's app, bundle id, label and
#       feed are the derived record's, a lined product's line is its version and its repo's suffix,
#       and a release is built in the repo the registry assigns each of its products.
repository="$(sed -n 's/^repository \([^ ][^ ]*\)$/\1/p' "$facts" | head -1)"
up="${expected%%-mavericks.*}"; up="${up#v}"
c1="${up%%.*}"; c12=""
case "$up" in *.*) _r="${up#*.}"; c12="$c1${_r%%.*}" ;; esac
while read -r pk P; do
  repo="$(awk -v m="$P" '$1 == "registered" && $2 == m { print $4; exit }' "$facts")"
  [ -n "$repo" ] && [ "$repo" != none ] || continue
  want_id=""; want_label=""; want_app=""; want_feed=""
  read -r _ _ want_id want_label want_app want_feed <<EOF
$(awk -v m="$P" '$1 == "derived" && $2 == m { print; exit }' "$facts")
EOF
  if [ -n "$want_label" ]; then
    awk -v p="$pk" '$1 == "sparkle" && $2 == p { print $3, $4 }' "$facts" > "$tmp/sparkle-$pk"
    while read -r spath sfeed; do
      [ "$spath" = "$want_app" ] \
        || fail updater "$pk installs a Sparkle updater at $(dec "$spath"); $P's is $(dec "$want_app"), from scripts/product-names" "$pk"
      sid="$(awk -v p="$pk" -v b="$spath" '$1 == "bundle" && $2 == p && $3 == b { print $4; exit }' "$facts")"
      [ "$sid" = "$want_id" ] \
        || fail updater "$pk's updater $(dec "$spath") is '${sid:-none}'; $P's is $want_id -- build it with mavericks_add_updater_app(PRODUCT $P)" "$pk"
      [ "$sfeed" = "$want_feed" ] \
        || fail feed "$pk's updater polls $sfeed; $P's feed is $want_feed" "$pk"
    done < "$tmp/sparkle-$pk"
    if [ -s "$tmp/sparkle-$pk" ]; then
      awk -v p="$pk" -v l="$want_label" '$1 == "launchd" && $2 == p && $4 == l { f = 1 } END { exit !f }' "$facts" \
        || fail updater "$pk ships $P's updater but no LaunchAgent labelled $want_label -- nothing would run its daily check" "$pk"
      grep -q "^appcast $P\.xml " "$facts" \
        || fail feed "$pk ships $P's updater, but the dist carries no $P.xml -- /latest/download/$P.xml would 404 for every installed $P" "$pk"
      want_ma="$want_feed"
    else
      want_ma=none
    fi
    ma="$(awk -v p="$pk" '$1 == "manifest-appcast" && $2 == p { print $3; exit }' "$facts")"
    [ -z "$ma" ] || [ "$ma" = "$want_ma" ] \
      || fail feed "$pk's manifest names the feed '$ma'; it should name '$want_ma' (a product with no updater names none)" "$pk"
    awk -v p="$pk" '$1 == "launchd" && $2 == p && index($4, "updatecheck") { print $4 }' "$facts" > "$tmp/uc-$pk"
    while read -r ul; do
      [ "$ul" = "$want_label" ] || fail updater "$pk installs the update-check job $ul; $P's is $want_label" "$pk"
    done < "$tmp/uc-$pk"
  fi
  ml="$(awk -v p="$pk" '$1 == "manifest-line" && $2 == p { print $3; exit }' "$facts")"
  case "$ml" in ''|none|cross) lv="" ;; *-cross) lv="${ml%-cross}" ;; *) lv="$ml" ;; esac
  case "$repo" in
    *-*) case "${repo##*-}" in
           ''|*[!0-9]*) : ;;
           *) [ -n "$lv" ] || fail line "$pk ships $P from the line repo $repo, so its manifest must declare line ${repo##*-} (or ${repo##*-}-cross); it declares '${ml:-none}'" "$pk" ;;
         esac ;;
  esac
  if [ -n "$lv" ]; then
    case "$repo" in
      *-"$lv") : ;;
      *) fail line "$pk is line $ml, so its repo is <product>-$lv, but scripts/product-names puts $P in $repo" "$pk" ;;
    esac
    [ "$lv" = "$c1" ] || [ "$lv" = "$c12" ] \
      || fail line "$pk is line $ml, but version $expected is line $c1${c12:+ or $c12}" "$pk"
  fi
  if [ -n "$repository" ]; then
    [ "${repository#*/}" = "$repo" ] \
      || fail repository "$pk ships $P, which scripts/product-names assigns to $repo, but this release is built in $repository" "$pk"
  fi
done < "$tmp/prod-of"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Standalone archive"
while read -r kind file verdict why; do
  if [ "$kind" = standalone-text-unused ]; then
    echo "conformance: standalone-text: INGREDIENTS.md's standalone-text:$file excuses nothing in any standalone archive of this release -- drop it" >&2; status=1; continue
  fi
  if [ "$kind" = standalone-install-name-unused ]; then
    echo "conformance: standalone-install-name: INGREDIENTS.md's standalone-install-name:$file excuses nothing in any standalone archive of this release -- drop it" >&2; status=1; continue
  fi
  if [ "$kind" = standalone-flow ]; then
    [ "$verdict" != pkg-first ] || echo "conformance: standalone: $file: pkg-first, with no packaging/<short>.standalone-bundled; convert to archive-first (derive_pkg_tree.sh) at the next release"
    continue
  fi
  [ "$kind" = standalone ] || continue
  [ "$verdict" = ok ] || { echo "conformance: standalone: $file: $(dec "${why:-check-standalone-archive.sh refused it}")" >&2; status=1; }
done < "$facts"
awk '!seen[$2]++' "$tmp/prod-of" > "$tmp/sa-products"
while read -r pk P; do
  repo="$(awk -v m="$P" '$1 == "registered" && $2 == m { print $4; exit }' "$facts")"
  [ -n "$repo" ] && [ "$repo" != none ] || continue
  have=""
  for v in "$expected" "${expected#v}"; do
    for a in universal x86_64 arm64; do
      n="$P-$v-macos-$a.tar.gz"
      case " $have " in *" $n "*) continue ;; esac
      if awk -v n="$n" '$1 == "asset" && $2 == n { f = 1 } END { exit !f }' "$facts"; then have="${have:+$have }$n"; fi
    done
  done
  if [ -n "$have" ]; then
    if [ -n "$(deviation_reason no-standalone "$P")" ]; then
      echo "conformance: standalone: $P: INGREDIENTS.md declares no-standalone for $P, but the release carries $have -- drop the declaration or the archive" >&2
      status=1
    fi
    for n in $have; do
      awk -v n="$n" '$1 == "standalone" && $2 == n { f = 1 } END { exit !f }' "$facts" \
        || { echo "conformance: standalone: $n: artifact-facts.sh did not judge it with check-standalone-archive.sh" >&2; status=1; }
    done
  elif [ -f "$SELF/conventions-grandfathered" ] && grep -qxF "standalone $repo $P" "$SELF/conventions-grandfathered"; then
    echo "::warning::conformance: standalone: $P: $pk ships $P, and the release carries no $P-${expected#v}-macos-<arch>.tar.gz (grandfathered: standalone $repo $P)"
  else
    fail no-standalone "$P: $pk ships $P, and the release carries no $P-${expected#v}-macos-<universal|x86_64|arm64>.tar.gz beside it -- publish one with stage_standalone.sh, or declare '- no-standalone:$P: <reason>' under INGREDIENTS.md's ## Conformance deviations where a standalone form is meaningless" "$P"
  fi
done < "$tmp/sa-products"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Install layout and
#       identity" -- where a family product may put files by default. Anything else is a declared
#       deviation scoped to the PATH (glob; `*` spans "/" and spaces), so excusing a kext's
#       directory cannot quietly excuse a stray file elsewhere in the same pkg. Reported once per
#       reason and capped, since one wrong directory can hold thousands of files.
installs_seen=0
last_file=""; prod=""; has_base=no
: > "$tmp/ip-dev"; : > "$tmp/ip-fail"
while read -r kind file path; do
  [ "$kind" = installs ] || continue
  installs_seen=$((installs_seen + 1))
  if [ "$file" != "$last_file" ]; then
    last_file="$file"
    prod="$(awk -v f="$file" '$1 == f { print $2; exit }' "$tmp/prod-of")"
    has_base=no
    awk -v f="$file" '$2 == f && $3 == "dev.mavergreen.base" { g = 1 } END { exit !g }' "$tmp/components" && has_base=yes
  fi
  if [ -n "$prod" ]; then case "$path" in "usr/local/mavergreen/$prod/"*) continue ;; esac; fi
  case "$path" in
    usr/local/mavergreen/.base/*) [ "$has_base" = no ] || continue ;;
    Applications/*|"Library/Application%20Support/Mavergreen/"*) continue ;;
    Library/LaunchAgents/dev.mavergreen.*.plist|Library/LaunchDaemons/dev.mavergreen.*.plist) continue ;;
  esac
  p="$(dec "$path")"
  r="$(deviation_reason install-path "$p")"
  if [ -n "$r" ]; then printf '%s\n' "$r" >> "$tmp/ip-dev"
  else printf '%s: %s\n' "$file" "$p" >> "$tmp/ip-fail"; fi
done < "$facts"
sort "$tmp/ip-dev" | uniq -c | while read -r n r; do
  echo "conformance: install-path: DECLARED DEVIATION ($n files) -- $r"
done
nfail="$(wc -l < "$tmp/ip-fail" | tr -d ' ')"
if [ "$nfail" -gt 0 ]; then
  head -20 "$tmp/ip-fail" | while IFS= read -r l; do
    echo "conformance: install-path: $l -- outside usr/local/mavergreen/<its product>, usr/local/mavergreen/.base (with the base component), Applications, Library/Application Support/Mavergreen and dev.mavergreen.* launchd jobs" >&2
  done
  [ "$nfail" -le 20 ] || echo "conformance: install-path: ... and $((nfail - 20)) more" >&2
  status=1
fi
echo "conformance: install-path: checked $installs_seen installed files"

# spec: SKILL.md "Artifact conformance" axis table -- ITSELF: the appcast describes this release, and
#       its enclosure names a published asset at its real length.
while read -r kind file ver enclosure length minos; do
  [ "$kind" = appcast ] || continue
  [ "$ver" = "$expected" ] \
    || fail version "$file advertises version $ver, the release is $expected" "$file"
  actual="$(sed -n "s/^asset $enclosure \(..*\)$/\1/p" "$facts" | head -1)"
  if [ -z "$actual" ]; then
    fail enclosure "$file points at '$enclosure', which is not among the published assets" "$file"
  elif [ "$actual" != "$length" ]; then
    fail length "$file says '$enclosure' is $length bytes; it is $actual" "$file"
  fi
done < "$facts"

# platform: an enclosure URL carries the release tag.
while read -r kind file url; do
  [ "$kind" = enclosure-url ] || continue
  # platform: a self-upstream product's tag carries a leading v (magic-trackpad2's v0.5.5), while
  #           $expected is the bare version, so both spellings name THIS release.
  case "$url" in
    */download/"$expected"/*|*/download/v"$expected"/*) : ;;
    *) fail enclosure-url "$file points outside this release: $url -- Sparkle would silently serve users a different build than the one just published, and every other check here still passes because both artifacts are individually fine" "$file" ;;
  esac
done < "$facts"

while read -r kind af _ enc _; do
  [ "$kind" = appcast ] || continue
  ep="$(awk -v f="$enc" '$1 == f { print $2; exit }' "$tmp/prod-of")"
  [ -n "$ep" ] || continue
  [ "$af" = "$ep.xml" ] \
    || fail feed "$af describes $enc, which ships $ep; its feed is $ep.xml, the file $ep's updater polls" "$af"
done < "$facts"

# spec: SKILL.md "Release notes", "Three enforcement layers" -- this is the conformance layer: does
#       the Sparkle appcast's <description> agree with the GitHub Release body, which neither the gate
#       nor the publisher can see (both run before the appcast exists). Edge cases (a notes file
#       staged under a name this check doesn't recognize, an appcast with no matching render) are
#       covered in tests/artifact-conformance-test.sh.
render="$(sed -n 's/^notes-render [^ ]* \(..*\)$/\1/p' "$facts" | head -1)"
appcast_notes="$(grep '^appcast-notes ' "$facts" || true)"
if [ -n "$render" ]; then
  compared=0
  while read -r _ file digest; do
    [ -n "$file" ] || continue
    compared=$((compared + 1))
    if [ -z "$digest" ]; then
      fail notes "$file carries no <description>; that is what a 10.9 user reads in the update dialog" "$file"
    elif [ "$digest" != "$render" ]; then
      fail notes "$file's <description> is not the release body; Sparkle users and the Release page would read different notes" "$file"
    fi
  done <<EOF
$appcast_notes
EOF
  if [ "$compared" -gt 0 ]; then
    echo "conformance: notes: compared $compared appcast description(s) against the rendered release body"
  else
    echo "conformance: notes: no appcast in this release (nothing to compare)"
  fi
elif [ -n "$appcast_notes" ]; then
  while read -r _ file _digest; do
    [ -n "$file" ] || continue
    fail notes "$file carries a description, but no notes-render fact exists to compare it against -- the notes file may be staged under a name this check does not recognize" "$file"
  done <<EOF
$appcast_notes
EOF
else
  echo "conformance: notes: no notes file staged (nothing to compare)"
fi

# spec: SKILL.md "Artifact conformance", "Record what a variant was built FROM" -- NEIGHBOURS:
#       variants of one release must agree about their ingredients; the artifacts themselves cannot
#       answer this (golang's native .pkg carries the CA bundle/shim, its cross .pkg legitimately does
#       not), so each variant records what it used and this compares the records.
bi_files="$(sed -n 's/^build-info \([^ ][^ ]*\) .*/\1/p' "$facts" | sort -u | wc -l | tr -d ' ')"
if [ "$bi_files" -gt 0 ]; then
  echo "conformance: ingredients: compared $bi_files build records"
else
  echo "conformance: ingredients: no build records in this release (nothing to compare)"
fi

per_variant=" variant arch prefix pkg identifier "
for key in $(sed -n 's/^build-info [^ ][^ ]* \([^ ][^ ]*\) .*/\1/p' "$facts" | sort -u); do
  case "$per_variant" in *" $key "*) continue ;; esac
  vals="$(sed -n "s/^build-info [^ ][^ ]* $key \(..*\)$/\1/p" "$facts" | sort -u)"
  [ "$(printf '%s\n' "$vals" | wc -l | tr -d ' ')" -le 1 ] && continue
  files="$(sed -n "s/^build-info \([^ ][^ ]*\) $key .*/\1/p" "$facts" | tr '\n' ' ')"
  fail ingredients "variants disagree about $key: $(printf '%s' "$vals" | tr '\n' '/') (from $files)"
done

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- every shipped
#       Mach-O slice records its arch's pinned minos and SDK, unless its bytes are a pinned third-party
#       binary or a declared sdk-pin:<glob> deviation names its path.
while read -r kind file path arch ft mn sd sha; do
  [ "$kind" = macho ] || continue
  shipyard_sdk_exempt_sha256 "$sha" && continue
  why="$(shipyard_sdk_rule "$arch" "$ft" "$mn" "$sd")" \
    || fail sdk-pin "$file installs $(dec "$path") ($arch): $why" "$(dec "$path")" "$file"
done < "$facts"

# spec: Mavergreen/fleet modern-smoke --
#       a pkg ships x86_64 unless INGREDIENTS.md declares '- arm64:<glob>: <reason>' for the install
#       path; a Sparkle updater's slices are exempt, and where the registry derives the product's
#       updater, only that bundle's. A repo grandfathered as modern-smoke is warned.
arm_gf=no
[ -n "$repository" ] && [ -f "$SELF/conventions-grandfathered" ] \
  && grep -qxF "modern-smoke ${repository#*/} release.yml:modern-smoke" "$SELF/conventions-grandfathered" && arm_gf=yes
awk '$1 == "pkg" { pkg[$2] = 1 }
     $1 == "manifest" { prod[$2] = $3 }
     $1 == "derived" { app[$2] = $5 }
     $1 == "sparkle" { spk[$2 "\t" $3] = 1 }
     $1 == "macho" && $4 ~ /^arm64e?$/ { arm[$2 "\t" $3] = 1 }
     END {
       for (k in spk) {
         split(k, u, "\t"); p = prod[u[1]]
         if (p != "" && (p in app) && app[p] != u[2]) continue
         upd[u[1] "\t" u[2] "/"] = 1
       }
       for (a in arm) {
         split(a, m, "\t"); if (!(m[1] in pkg)) continue
         exempt = 0
         for (k in upd) { split(k, u, "\t"); if (u[1] == m[1] && index(m[2], u[2]) == 1) exempt = 1 }
         if (!exempt) print m[1], m[2]
       } }' "$facts" | sort -u > "$tmp/arm64"
arm_declared=0; arm_undeclared=0
while read -r file path; do
  if [ -n "$(deviation_reason arm64 "$(dec "$path")")$(deviation_reason arm64-pure-go "$(dec "$path")")" ]; then arm_declared=$((arm_declared + 1)); continue; fi
  arm_undeclared=$((arm_undeclared + 1))
  [ "$arm_undeclared" -le 20 ] || continue
  msg="arm64: $file installs $(dec "$path") with an arm64 slice, and no '- arm64:<glob>: <reason>' under INGREDIENTS.md's ## Conformance deviations matches that install path"
  if [ "$arm_gf" = yes ]; then
    echo "::warning::conformance: $msg (grandfathered: modern-smoke ${repository#*/})"
  else
    echo "conformance: $msg" >&2; status=1
  fi
done < "$tmp/arm64"
if [ "$arm_undeclared" -gt 20 ]; then
  if [ "$arm_gf" = yes ]; then echo "::warning::conformance: arm64: and $((arm_undeclared - 20)) more undeclared arm64 files"
  else echo "conformance: arm64: and $((arm_undeclared - 20)) more undeclared arm64 files" >&2; fi
fi
[ "$arm_declared" -eq 0 ] && [ "$arm_undeclared" -eq 0 ] \
  || echo "conformance: arm64: $arm_declared declared, $arm_undeclared undeclared non-updater arm64 files in pkgs"

# spec: Mavergreen/fleet modern-smoke --
#       a pkg's arm64 slice that '- arm64-pure-go:<glob>: <reason>' covers runs no modern-smoke, so it is
#       proven here: Go without cgo, Go's own linker, only the libraries Go's runtime loads, a macOS
#       LC_BUILD_VERSION at the arm64 floor, an x86_64 slice beside it, and every page of an ad-hoc
#       signature. Reported directly, never through fail(): the declaration's own name would excuse it.
pg_n=0
pg_fail() {  # $1 = finding
  echo "conformance: arm64-pure-go: $file installs $p ($arch): $1 -- drop the arm64-pure-go declaration and run modern-smoke (see the conventions skill, check 37)" >&2
  status=1; pg_ok=no
}
pg_floor="$(shipyard_sdk_floor arm64)"
awk '$1 == "pkg" { pkg[$2] = 1 }
     $1 == "macho" && $4 ~ /^arm64e?$/ { arm[$2 " " $3 " " $4] = $2 }
     END { for (k in arm) if (arm[k] in pkg) print k }' "$facts" | sort -u > "$tmp/pure-go"
while read -r file path arch; do
  p="$(dec "$path")"
  [ -n "$(deviation_reason arm64-pure-go "$p")" ] || continue
  pg_ok=yes
  pf="$(awk -v f="$file" -v q="$path" -v a="$arch" '$1 == "pure-go" && $2 == f && $3 == q && $4 == a { print $5, $6, $7, $8, $9, $10; exit }' "$facts")"
  if [ -z "$pf" ]; then pg_fail "no pure-go facts -- artifact-facts.sh did not read it"; continue; fi
  set -f; set -- $pf; set +f
  case "$1" in
    0) ;;
    not-go) pg_fail "carries no Go build info, so nothing shows it is Go" ;;
    unreadable) pg_fail "its Go build info cannot be read" ;;
    *) pg_fail "built with cgo (CGO_ENABLED=$1)" ;;
  esac
  [ "$2" = internal ] || pg_fail "linked by an external linker, not Go's own"
  if [ "$3" != - ]; then
    for l in $(printf '%s' "$3" | tr ',' ' '); do
      case "$(dec "$l")" in
        /usr/lib/libSystem.B.dylib|/usr/lib/libresolv.9.dylib) ;;
        /System/Library/Frameworks/CoreFoundation.framework/Versions/A/CoreFoundation) ;;
        /System/Library/Frameworks/Security.framework/Versions/A/Security) ;;
        *) pg_fail "loads $(dec "$l"), beyond what Go's runtime loads (libSystem, libresolv, CoreFoundation, Security)" ;;
      esac
    done
  fi
  if [ "$4" = none ]; then
    pg_fail "records no LC_BUILD_VERSION"
  elif [ "$4" != 1 ]; then
    pg_fail "LC_BUILD_VERSION platform $4, not macOS (1)"
  else
    pg_c="$(mavergreen_vercmp "$5" "$pg_floor")" || pg_c=x
    case "$pg_c" in
      0) ;;
      1) [ -n "$(entry_deviation_reason sdk-pin "$file" "$p")" ] || pg_fail "minos $5, not the arm64 floor $pg_floor (an sdk-pin deviation lets it stand, as for any slice)" ;;
      -1) pg_fail "minos $5, below the arm64 floor $pg_floor" ;;
      *) pg_fail "minos $5 is not a version" ;;
    esac
  fi
  awk -v f="$file" -v q="$path" '$1 == "macho" && $2 == f && $3 == q && $4 == "x86_64" { x = 1 } END { exit !x }' "$facts" \
    || pg_fail "has no x86_64 slice beside it"
  [ "$6" = ok ] || pg_fail "ad-hoc code signature: $6"
  [ "$pg_ok" = no ] || pg_n=$((pg_n + 1))
done < "$tmp/pure-go"
[ "$pg_n" -eq 0 ] || echo "conformance: arm64-pure-go: proved $pg_n arm64 slices statically"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact conformance" -- every
#       Go binary in a pkg or archive, any arch, records -trimpath=true: without it Go stamps CGO_* flags
#       and host paths into the binary, so the 10.9 box and Linux build different bytes. A
#       '- go-trimpath:<glob>: <reason>' excuses the paths it names.
awk '$1 == "go-trimpath" && $5 != "yes" { k = $2 " " $3; if (!(k in w) || $5 == "unreadable") w[k] = $5 }
     END { for (k in w) print k, w[k] }' "$facts" | sort > "$tmp/go-trimpath"
while read -r file path why; do
  p="$(dec "$path")"
  if [ "$why" = unreadable ]; then
    fail go-trimpath "$p in $file is a Go binary whose build info cannot be read, so nothing shows it was built with -trimpath -- build with go build -trimpath (or GOFLAGS=-trimpath), or declare '- go-trimpath:$p: <reason>; exit: <how it goes away>' under INGREDIENTS.md's ## Conformance deviations" "$p" "$file"
  else
    fail go-trimpath "$p in $file is a Go binary built without -trimpath; Go stamps CGO_* flags and host paths into it, so builds differ by host -- build with go build -trimpath (or GOFLAGS=-trimpath), or declare '- go-trimpath:$p: <reason>; exit: <how it goes away>' under INGREDIENTS.md's ## Conformance deviations" "$p" "$file"
  fi
done < "$tmp/go-trimpath"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact conformance" -- one C++
#       runtime per process; '- cxxabi:<glob>: <reason>' excuses a path, and a path grandfathered as cxxabi
#       for this repo is warned.
awk 'function add(list, v) { return index(" " list " ", " " v " ") ? list : (list == "" ? v : list " " v) }
     $1 == "cxxabi-defines" || $1 == "cxxabi-loads" {
       k = $2 " " $3; if (!(k in seen)) { o[++m] = k; seen[k] = 1; da[k] = ""; la[k] = ""; n[k] = 0; s[k] = ""; l[k] = "" }
       if ($1 == "cxxabi-loads") { la[k] = add(la[k], $4); l[k] = add(l[k], $5); next }
       da[k] = add(da[k], $4)
       sym = $5 ($6 == "hidden" ? "(hidden)" : "")
       if ((k SUBSEP sym) in d) next
       d[k, sym] = 1; if (++n[k] <= 5) s[k] = s[k] " " sym
     }
     END { for (i = 1; i <= m; i++) { k = o[i]
             f = (da[k] == "" ? "-" : da[k]); g = (la[k] == "" ? "-" : la[k]); h = (l[k] == "" ? "-" : l[k])
             gsub(/ /, ",", f); gsub(/ /, ",", g); gsub(/ /, ",", h)
             print k, f, g, n[k], h s[k] } }' "$facts" > "$tmp/cxxabi"
cxx_report() {  # $1 = message; a grandfathered path ($gf) warns, anything else goes through fail()
  if [ -n "$gf" ]; then echo "::warning::conformance: cxxabi: $1 (grandfathered: $gf)"; else fail cxxabi "$1" "$p" "$file"; fi
}
# spec: tests/artifact-conformance-test.sh "bundled cxxabi" -- a copy an archive-first product bundles from
#       a declared require (packaging/<short>.standalone-bundled) is that product's file, not this one's: it
#       is excused only where the bundled product is grandfathered for the same file at its own install
#       path. The excuse is by path: byte identity rests on the pinned-sha256 fetch of the bundled product,
#       not on this check (revisit when a product builds its bundled copy instead of fetching it). A copy
#       whose product is not a declared require, or not excused for that file, still fails.
awk '$1 == "bundled" { print $2, $3, $4, $5, $6 }' "$facts" > "$tmp/bundled"
cxx_bundled() {  # $file, $p; sets gf when a bundled line excuses it, cxx_why when one covers it but cannot
  cxx_why=""
  [ -s "$tmp/bundled" ] || return 0
  _cq="$(shipyard_standalone_entry_pkg_path "$file" "$p" 2>/dev/null)" || _cq="$p"
  while read -r _co _cs _cp _cr _cg; do
    _cp="$(dec "$_cp")"
    case "$_cq" in "usr/local/mavergreen/$_co/$_cp"/?*) ;; *) continue ;; esac
    _cw="usr/local/mavergreen/$_cs/${_cq#"usr/local/mavergreen/$_co/$_cp"/}"
    if [ "$_cr" != yes ]; then
      cxx_why=" -- it is under $_cp, which the archive bundles from $_cs, but $_cs is not a declared require"
    elif [ "$_cg" != none ] && [ -f "$SELF/conventions-grandfathered" ] \
        && grep -qxF "cxxabi ${_cg#*/} $(printf '%s' "$_cw" | sed 's/ /%20/g')" "$SELF/conventions-grandfathered"; then
      gf="cxxabi ${_cg#*/} $_cw, bundled from $_cs"; return 0
    else
      cxx_why=" -- it is under $_cp, which the archive bundles from $_cs, but $_cs is not itself excused for $_cw"
    fi
    return 0
  done < "$tmp/bundled"
}
cxx_fail=0
while read -r file path darches larches n loads syms; do
  p="$(dec "$path")"
  gf=""; cxx_why=""
  if [ -z "$(entry_deviation_reason cxxabi "$file" "$p")" ]; then
    [ -n "$repository" ] && [ -f "$SELF/conventions-grandfathered" ] \
      && for _gp in "$path" $(shipyard_standalone_entry_pkg_path "$file" "$p" 2>/dev/null | sed 's/ /%20/g'); do
           grep -qxF "cxxabi ${repository#*/} $_gp" "$SELF/conventions-grandfathered" && { gf="cxxabi ${repository#*/} $_gp"; break; }
         done
    [ -n "$gf" ] || cxx_bundled
    if [ -z "$gf" ]; then cxx_fail=$((cxx_fail + 1)); [ "$cxx_fail" -le 20 ] || { status=1; continue; }; fi
  fi
  how="${cxx_why#" -- "}${cxx_why:+; }link the family's runtime (libcxx22), or declare '- cxxabi:$p: <reason>; exit: <how it goes away>' under INGREDIENTS.md's ## Conformance deviations"
  if [ "$n" -gt 0 ]; then
    more=""; [ "$n" -le 5 ] || more=" and $((n - 5)) more"
    cxx_report "$file installs $p ($darches), which defines C++ runtime machinery beyond Recaulk's back-fills: $syms$more -- one process gets one C++ runtime, hidden or not; $how"
  fi
  if [ "$loads" != - ]; then
    cxx_report "$file installs $p ($larches), which loads $(dec "$(printf '%s' "$loads" | sed 's/,/, /g')") -- a process may load only /usr/lib/libc++abi.dylib or libcxx22's libc++abi.1.dylib; $how"
  fi
done < "$tmp/cxxabi"
[ "$cxx_fail" -le 20 ] || echo "conformance: cxxabi: and $((cxx_fail - 20)) more files with a second C++ runtime" >&2
nmacho="$(grep -c '^macho ' "$facts" || :)"
[ "$nmacho" -eq 0 ] || echo "conformance: cxxabi: checked $nmacho Mach-O slices"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "One libc++ per C++-ABI boundary" -- per artifact
#       and arch: two images that each carry their own copy of libc++ (macho-libcxx.sh's guard), one linking the other, fail (A); a
#       dylib or bundle that is not a libc++ and carries its own libc++ under an exported std:: API fails (B); a C++
#       image with no local symbol, so no readable guard, fails as cannot-measure where a copy could cross a
#       boundary (coordinator ruling 2026-12-23): a dylib or bundle, or an image that links a C++ image of its own
#       artifact, or any library that resolves to none of its images and is not the OS's (/usr/lib/, /System/); one
#       linking only OS libraries passes. A load that more than one of the artifact's images could be (by
#       install name or basename) is cannot-measure too (R) when the answer could matter: the loader and one of those images
#       each carry a copy. Otherwise it counts as a boundary for the no-local-symbol case. A grandfather line names the one kind it excuses: "B:<path>", or
#       "A-stateless:<path>", an A only between two images whose copies are new.cpp's stateless pieces
#       alone (macho-libcxx.sh's "stateless"), so it re-fires when either grows; never R or cannot-measure.
#       A slice in which macho-libcxx.sh finds no hidden function start ("no-hidden-code", QUEUE 369) is a possible copy
#       (coordinator ruling 2026-12-25): it takes part in A as one, an A that is never the grandfathered A-stateless
#       kind; B and R, which need a copy read, never name it; and where cannot-measure would fail it, S fails it
#       instead, so the finding narrows and never becomes a pass. Revisit if the family stops counting stateless
#       copies as findings, or if either limit of the proof is closed: under lld, input code with no symbol placed
#       after other code has no start of its own (a libc++.a member built with strip -x or ld -r -x, unverified), and
#       LTO can leave libc++ state, such as __new_handler, with no function start at all.
#       A host archive's ELF programs are judged the same way (elf-libcxx.sh, QUEUE 380): a load is a DT_NEEDED soname,
#       resolved to an image by soname or basename, and the C library's own sonames are the OS's.
awk 'function base(x) { sub(/.*\//, "", x); return x }
     function dir(x) { if (x !~ /\//) return ""; sub(/\/[^\/]*$/, "", x); return x }
     function norm(x,   n, i, o, parts) { n = split(x, parts, "/"); o = ""
       for (i = 1; i <= n; i++) { if (parts[i] == "" || parts[i] == ".") continue
         if (parts[i] == "..") { sub(/\/?[^\/]*$/, "", o); continue } o = (o == "" ? parts[i] : o "/" parts[i]) }
       return o }
     $1 == "libcxx-image" { k = $2 SUBSEP $4; img[k, $3] = 1; ft[k, $3] = $5; id[k, $3] = $6; g[k, $3] = ($7 == "guard" || $7 == "stateless"); sl[k, $3] = ($7 == "stateless")
       ns[k, $3] = $8; st[k, $3] = ($9 == "symtab"); nh[k, $3] = ($9 == "no-hidden-code"); paths[k] = paths[k] SUBSEP $3; arts[k] = 1; n++; next }
     $1 == "libcxx-load" { k = $2 SUBSEP $4; ld[k, $3] = ld[k, $3] SUBSEP $5; next }
     function resolve(k, p, l,   m, i, q, cand, hits, nh) {
       m = split(substr(paths[k], 2), cand, SUBSEP); amb = ""
       if (l ~ /^\//) q = norm(l)
       else if (l ~ /^@(loader|executable)_path\//) { q = l; sub(/^@[a-z_]*\//, "", q); q = norm(dir(p) "/" q) }
       else q = ""
       if (q != "" && ((k, q) in img)) return q
       hits = ""; nh = 0; for (i = 1; i <= m; i++) if (id[k, cand[i]] == l) { hits = cand[i]; nh++; amb = amb SUBSEP cand[i] }
       if (nh > 1) return "?"
       if (nh == 1) return hits
       amb = ""
       if (q != "") return ""
       hits = ""; nh = 0; for (i = 1; i <= m; i++) if (base(cand[i]) == base(l)) { hits = cand[i]; nh++; amb = amb SUBSEP cand[i] }
       return (nh > 1) ? "?" : hits }
     # spec: scripts/elf-libcxx.sh "DT_NEEDED" -- an ELF program names a library by soname, with no path: the C
     #       library, its loader, the pieces glibc and the BSDs split it into, and the distribution'"'"'s own libstdc++ are
     #       the OS'"'"'s, as /usr/lib/ is a Mac'"'"'s (cctools'"'"' stripped ld, ObjectDump and unwinddump NEED libstdc++.so.6 alone)
     function oselfso(l) { return l !~ /\// && (l ~ /^(libc|libm|libpthread|libdl|librt|libutil|libresolv|libanl|libthr|libexecinfo|libgcc_s|libstdc\+\+|libcxxrt)\.so(\.[0-9]+)*$/ || l ~ /^libc\.musl-[a-z0-9_]+\.so\.[0-9]+$/ || l ~ /^ld-(linux|elf|musl)[-a-z0-9_.]*\.so(\.[0-9]+)*$/) }
     function anyg(k,   m, i, cand) { m = split(substr(amb, 2), cand, SUBSEP)
       for (i = 1; i <= m; i++) if (g[k, cand[i]]) return 1
       return 0 }
     END {
       print "count", n + 0
       for (k in arts) { split(k, ka, SUBSEP); a = ka[1]; arch = ka[2]
         m = split(substr(paths[k], 2), P, SUBSEP)
         for (i = 1; i <= m; i++) { p = P[i]; out = 0
           nl = split(substr(ld[k, p], 2), L, SUBSEP)
           for (j = 1; j <= nl; j++) { l = L[j]; q = resolve(k, p, l)
             if (q == "?") { out = 1; if (g[k, p] && !nh[k, p] && anyg(k)) print "R", a, arch, p, l; continue }
             if (q != "" && q != p && g[k, p] && g[k, q]) { aa[k, p] = 1
               print "A", a, arch, p, q, ((nh[k, p] || nh[k, q]) ? "possible" : (sl[k, p] && sl[k, q]) ? "stateless" : "") }
             if (q != "" && q != p) out = 1
             else if (q == "" && !oselfso(l) && (l !~ /^\// || ("/" norm(l)) !~ /^\/(usr\/lib|System)\//)) out = 1 }
           lib = (ft[k, p] == "DYLIB" || ft[k, p] == "BUNDLE")
           if (lib && g[k, p] && !nh[k, p] && ns[k, p] > 0 && base(id[k, p] == "-" ? p : id[k, p]) !~ /^libc\+\+(abi)?([.0-9]*dylib|\.so(\.[0-9]+)*)$/) print "B", a, arch, p, ns[k, p]
           if (!st[k, p] && (lib || out)) { if (!nh[k, p]) print "M", a, arch, p; else if (!aa[k, p]) print "S", a, arch, p } } } }' "$facts" | LC_ALL=C sort > "$tmp/libcxx"
lcx_n="$(awk '$1 == "count" { print $2 }' "$tmp/libcxx")"
lcx_how="link every image that passes std objects to another on libcxx22's libc++.1.dylib (by its full path, with -nostdlib++ and an @loader_path rpath), or declare"
while read -r kind file arch path other extra; do
  [ "$kind" = count ] && continue
  p="$(dec "$path")"
  gf=""
  gk=""; [ "$kind" != B ] || gk=B; [ "$kind" != A ] || [ "$extra" != stateless ] || gk=A-stateless
  if [ -n "$gk" ] && [ -z "$(entry_deviation_reason libcxx-boundary "$file" "$p")" ] && [ -n "$repository" ] && [ -f "$SELF/conventions-grandfathered" ]; then
    for _gp in "$path" $(shipyard_standalone_entry_pkg_path "$file" "$p" 2>/dev/null | sed 's/ /%20/g'); do
      grep -qxF "libcxx-boundary ${repository#*/} $gk:$_gp" "$SELF/conventions-grandfathered" && { gf="libcxx-boundary ${repository#*/} $gk:$_gp"; break; }
    done
  fi
  dev="'- libcxx-boundary:$p: <reason>; exit: <how it goes away>' under INGREDIENTS.md's ## Conformance deviations"
  how="$lcx_how"
  # spec: scripts/elf-libcxx.sh "QUEUE 380" -- the ELF fix only for an ELF program: a host archive's Mach-O is 10.9 payload
  if grep -q "^host-elf $file $path " "$facts"; then
    how="link every program and library that passes std objects to another on one shared libc++.so.1 (and libc++abi.so.1), each NEEDing it, or declare"
  fi
  case "$kind" in
    A) if [ "$extra" = possible ]; then
         msg="$file installs $p ($arch) and $(dec "$other") may each carry a copy of libc++, and the first links the second: one of them has no local symbols, and no hidden function start was found in it, which rules out much but not every way a copy can hide, so whether it carries one cannot be read -- $how $dev"
       else msg="$file installs $p ($arch) and $(dec "$other") each carry their own copy of libc++$([ "$extra" != stateless ] || echo " (only new.cpp's stateless std::__throw_bad_alloc() and std::nothrow)"), and the first links the second: each keeps its own std::error_code categories, locales and type info, so std objects passed between them compare wrong -- $how $dev"; fi ;;
    B) msg="$file installs $p ($arch), which exports $other std:: symbol$([ "$other" -eq 1 ] || echo s) yet carries its own libc++: every C++ caller of that API gets a second copy of libc++'s state -- $how $dev" ;;
    R) msg="$file installs $p ($arch), which loads $(dec "$other"), and more than one of its images has that name, so which one it links, and so whether the two carry two libc++, cannot be read and it never passes -- give each image a distinct install name, or declare $dev" ;;
    S) msg="$file installs $p ($arch), which is C++ with no local symbols, and no hidden function start was found in it, which rules out much but not every way a copy can hide, so whether it carries its own libc++ cannot be read and it never passes -- keep its local symbols (strip -S at most, never strip or -x), or declare $dev" ;;
    M) msg="$file installs $p ($arch), which is C++ with no local symbols, so whether it carries its own libc++ cannot be read and it never passes -- keep its local symbols (strip -S at most, never strip or -x), or declare $dev" ;;
  esac
  if [ -n "$gf" ]; then echo "::warning::conformance: libcxx-boundary: $msg (grandfathered: $gf)"; else fail libcxx-boundary "$msg" "$p" "$file"; fi
done < "$tmp/libcxx"
[ "${lcx_n:-0}" -eq 0 ] || echo "conformance: libcxx-boundary: checked $lcx_n C++ slices"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Standalone archive" -- a pkg's
#       Mach-O loads and rpaths resolve (check-pkg-linkage.sh); a path grandfathered as macho-linkage for this
#       repo is warned, and a build-machine path never is.
lk_fail=0
while read -r kind file verdict path why; do
  if [ "$kind" = linkage-upstream-unused ]; then
    echo "conformance: macho-linkage: INGREDIENTS.md's macho-upstream-path:$file is reached by no load or rpath of any pkg of this release -- drop it" >&2; status=1; continue
  fi
  [ "$kind" = linkage ] || continue
  case "$verdict" in
    fail)
      msg="$file installs /$(dec "$path"), $(dec "$why")"
      if [ -n "$repository" ] && [ -f "$SELF/conventions-grandfathered" ] && grep -qxF "macho-linkage ${repository#*/} $path" "$SELF/conventions-grandfathered"; then
        echo "::warning::conformance: macho-linkage: $msg (grandfathered: macho-linkage ${repository#*/} $path)"
      else
        status=1; lk_fail=$((lk_fail + 1))
        [ "$lk_fail" -gt 20 ] || echo "conformance: macho-linkage: $msg -- every load and rpath resolves in the payload, a declared require or the system" >&2
      fi ;;
    buildpath)
      status=1; lk_fail=$((lk_fail + 1))
      [ "$lk_fail" -gt 20 ] || echo "conformance: macho-linkage: $file installs /$(dec "$path"), $(dec "$why") -- a build-machine path is never grandfathered; build with the path out of the binary" >&2 ;;
  esac
done < "$facts"
[ "$lk_fail" -le 20 ] || echo "conformance: macho-linkage: and $((lk_fail - 20)) more findings" >&2

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Kexts that load at boot" -- a
#       kext in Library/Extensions that loads other than as a dependency is listed through
#       stage_product.sh --boot-kext or declared '- kext-sig-exception:<id>: <reason>'; the facility lists
#       only kexts the pkg ships; and no script edits Apple's exclude list itself, which no deviation excuses.
while read -r kind file path id how; do
  [ "$kind" = kext ] && [ "$how" = boot ] || continue
  case "$path" in Library/Extensions/*.kext) ;; *) continue ;; esac
  case "${path#Library/Extensions/}" in */*) continue ;; esac
  awk -v p="$file" -v i="$id" '$1 == "kext-exception" && $2 == p && $3 == i { f = 1 } END { exit !f }' "$facts" \
    || fail kext-sig-exception "$file installs $(dec "$path") ($id), which 10.9's kextd refuses unsigned unless its id is in OSKextSigExceptionList -- stage it with stage_product.sh --boot-kext $id, or declare '- kext-sig-exception:$id: <reason>' under INGREDIENTS.md's ## Conformance deviations" "$id"
done < "$facts"
while read -r kind file id; do
  [ "$kind" = kext-exception ] || continue
  awk -v p="$file" -v i="$id" '$1 == "kext" && $2 == p && $4 == i { f = 1 } END { exit !f }' "$facts" \
    || fail kext-sig-exception "$file lists $id in OSKextSigExceptionList but installs no kext with that CFBundleIdentifier -- the list carries exactly the kexts a product ships" "$id"
done < "$facts"
while read -r kind file script; do
  [ "$kind" = excludelist-script ] || continue
  echo "conformance: kext-exclude-list: $file's $script edits AppleKextExcludeList other than through stage_product.sh --boot-kext -- every other key of Apple's file is left alone, so declare the kext's id with --boot-kext and drop the hand-written edit" >&2
  status=1
done < "$facts"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- a host archive is
#       named <short>-<version>-<os>-<arch>.tar.gz for a registered short of this repo, its entries lie under
#       opt/mavergreen/<short>/, and its programs (ELF executables and shared objects under bin/ or libexec/,
#       and any .so) are ELFCLASS64 for that os and arch, by machine, interpreter and notes. A freebsd,
#       netbsd, openbsd or linux-riscv64 archive's findings fail, since none was released before they were
#       checked; every other archive's warn (warning-first, and grandfathered ones say so).
while read -r kind file short ver os arch ext reg; do
  [ "$kind" = host-archive ] || continue
  gf=""
  [ -z "$repository" ] || [ ! -f "$SELF/conventions-grandfathered" ] \
    || ! grep -qxF "host-archive ${repository#*/} $short-$os-$arch" "$SELF/conventions-grandfathered" \
    || gf="host-archive ${repository#*/} $short-$os-$arch"
  case "$os-$arch" in freebsd-*|netbsd-*|openbsd-*|linux-riscv64) strict=yes; [ -z "$gf" ] || strict="" ;; *) strict="" ;; esac
  # platform: one awk joins each program's host-elf, host-interp and host-note facts into one line:
  #       path class osabi type machine interpreter notes, notes as OWNER/TYPE comma-separated.
  awk -v f="$file" '
    $2 != f { next }
    $1 == "host-elf" { if (!($3 in seen)) { seen[$3] = 1; ord[++n] = $3 } h[$3] = $4 " " $5 " " $6 " " $7 }
    $1 == "host-interp" { it[$3] = $4 }
    $1 == "host-note" { nt[$3] = (nt[$3] == "" ? "" : nt[$3] ",") $4 "/" $5 }
    END { for (i = 1; i <= n; i++) { q = ord[i]; print q, h[q], (q in it ? it[q] : "-"), (nt[q] == "" ? "-" : nt[q]) } }' "$facts" > "$tmp/progs"
  {
    shipyard_host_archive_findings "$short" "$ver" "$os" "$arch" "$ext" "$expected" "$reg" "${repository#*/}"
    while read -r k f r p; do
      [ "$k" = host-root ] && [ "$f" = "$file" ] || continue
      case "$r" in
        stray) echo "$p is outside opt/mavergreen/$short/, where a host archive's entries belong; install-products.sh installs $short's pkg instead" ;;
        empty) echo "it carries nothing under opt/mavergreen/$short/, where a host archive's entries belong; install-products.sh installs $short's pkg instead" ;;
      esac
    done < "$facts"
    n=0; bad=0
    while read -r p cls abi typ mch interp notes; do
      shipyard_host_archive_program "$p" "$typ" || continue
      n=$((n + 1))
      m="$(shipyard_host_archive_program_finding "$os" "$arch" "$p" "$cls" "$abi" "$mch" "$(dec "$interp")" "$notes")"
      [ -n "$m" ] || continue
      bad=$((bad + 1)); [ "$bad" -gt 5 ] || printf '%s\n' "$m"
    done < "$tmp/progs"
    if shipyard_host_archive_machine "$arch" >/dev/null && [ -n "$(shipyard_host_archive_osabis "$os")" ]; then
      [ "$n" -gt 0 ] || echo "it carries no $os-$arch program: no ELF executable or shared object under bin/ or libexec/, nor a .so"
      [ "$bad" -le 5 ] || echo "and $((bad - 5)) more such files"
    fi
  } > "$tmp/hfind"
  while IFS= read -r m; do
    if [ -n "$strict" ]; then fail host-archive "$file: $(dec "$m")" "$file"
    else echo "::warning::conformance: host-archive: $file: $(dec "$m")${gf:+ (grandfathered: $gf)}"; fi
  done < "$tmp/hfind"
  # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- an archive no
  #       on-host row can run (no guest row in guest-images.pin) fails, unless "- on-host:<os>-<arch>: <reason>"
  #       is declared, the same deviation that excuses fleet's on-host-acceptance.
  if shipyard_host_archive_machine "$arch" >/dev/null && [ -n "$(shipyard_host_archive_osabis "$os")" ] \
    && ! shipyard_host_archive_runner "$os" "$arch" "$SELF/guest-images.pin"; then
    fail on-host "$file: no on-host runner exists for $os-$arch: scripts/guest-images.pin has no guest row for it, so nothing can unpack and run it before it publishes; declare '- on-host:$os-$arch: <reason>' under INGREDIENTS.md's ## Conformance deviations, or add the row to shipyard's guest action" "$os-$arch"
  fi
done < "$facts"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- a name that looks
#       like a host archive's but does not parse warns: it names no OS-ARCH reliably, so nothing about it is
#       judged. "- host-archive-name:<asset glob>: <reason>" declares an upstream-named asset.
while read -r kind file; do
  [ "$kind" = host-near-miss ] || continue
  reason="$(deviation_reason host-archive-name "$file")"
  if [ -n "$reason" ]; then echo "conformance: host-archive-name: DECLARED DEVIATION ($file) -- $reason"
  else echo "::warning::conformance: host-archive-name: $file looks like a host archive but is not named <short>-<version>-<os>-<arch>.tar.gz (os linux, freebsd, netbsd or openbsd; arch x86_64, arm64 or riscv64), so it is not checked as one; rename it, or declare '- host-archive-name:$file: <reason>'"; fi
done < "$facts"

[ "$status" -eq 0 ] && echo "conformance: ok — $expected"
exit "$status"
