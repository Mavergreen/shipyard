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
#            updater-agent-mode <file> <path> pass|fail <why>     registered LaunchAgent executable and background arguments
#            shipyard-updater-adaptive <file> pass|fail <why>     one registered updater and both native slices
#            multipart-package-layout <file> pass|fail|not-applicable <why>    installed parts and component ownership
#            required-symbol-purpose <file> pass|fail <why>     packaged go and gofmt call the bundled Recaulk definition
#            manifest-origin <file> <installed-path> <component-id> <install-location> <kind>
#            manifest-origins-complete                            the native producer checked every package for manifest origins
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
#            standalone-derivation <archive> pass|fail <pkg> <why>   exact one-to-one paired archive and installed product comparison
#            bundled-requires <archive> pass|fail <pkg> <why>   packaged dependency list and paths pruned from the paired archive
#            archive-primary <archive> pass|fail <pkg> <why>   selected release recipe and paired archive-derived package
#            macho         <artifact> <path> <arch> <filetype> <minos> <sdk> <sha256>  one per shipped Mach-O slice
#            cxxabi-defines <artifact> <path> <arch> <symbol> <visible|hidden>  one per C++ runtime symbol a slice defines beyond Recaulk's back-fills
#            cxxabi-loads  <artifact> <path> <arch> <load-path>   one per libc++abi a slice loads other than /usr/lib's or libcxx22's (%20-encoded)
#            pure-go       <artifact> <path> <arch> <cgo> <linker> <loads> <platform> <minos> <codesig>
#                                                                 one per arm64 slice an arm64-pure-go deviation covers (macho-pure-go.py)
#            go-trimpath   <artifact> <path> <arch> yes|no|unreadable  one per slice of every Go binary: does its build info record -trimpath=true
#            go-trimpath-scan <artifact> <path> <result-count>  completed scan for a measured Mach-O path
#            go-trimpath-scans-complete                        the native producer measured Go build info for every Mach-O path
#            notes-floor   <notes-file> <version>                 install-floor assertion in the final notes footer
#            notes-render  <notes-file> <sha256>                  digest of gen_appcast.sh --render-notes
#            appcast-notes <appcast-file> [<sha256>]               digest of the appcast's <description> CDATA
#            kext          <file> <path> <id> boot|library        one per kext a "/" payload carries (%20-encoded)
#            kext-exception <file> <id>                           one per id stage_product.sh --boot-kext lists
#            kext-script <file> <script>                          a package pre/postinstall checked for hand-written kext edits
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
before_request=;before_inventory=;identity_output=
case "$#:${1:-}" in
 0:);;
 2:--identity-observations)
  [ -n "$2" ] && [ ! -e "$2" ] && [ ! -L "$2" ] || exit 2
  identity_output=$2;;
 4:--before-sign-request)
  [ "$3" = --inventory ] && [ -n "$2" ] && [ -n "$4" ] || exit 2
  before_request=$2;before_inventory=$4;;
 *)echo 'usage: check-artifact-conformance.sh [--before-sign-request FILE --inventory FILE | --identity-observations FILE]' >&2;exit 2;;
esac
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/sdk-pins.sh"
. "$SELF/deviation-reason.sh"
. "$SELF/lib/standalone-tree.sh"
. "$SELF/lib/artifact-measurement-rules.sh"
. "$SELF/lib/release-enclosure.sh"
. "$SELF/lib/appcast-notes.sh"
. "$SELF/lib/vercmp.sh"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/conformance.XXXXXX")"; trap 'rm -rf "$tmp"' EXIT  # template: 10.9 BSD mktemp requires one
facts="$tmp/facts"; cat > "$facts"
if [ -n "$before_request" ];then
 [ -f "$before_request" ] && [ ! -L "$before_request" ] || exit 2
 [ -f "$before_inventory" ] && [ ! -L "$before_inventory" ] || exit 2
 cp "$before_request" "$tmp/before-request";cp "$before_inventory" "$tmp/before-inventory"
 for phase_file in before-request before-inventory;do
  tr -d '\000' < "$tmp/$phase_file" > "$tmp/before-no-nul"
  cmp -s "$tmp/$phase_file" "$tmp/before-no-nul" || exit 2
 done
fi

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

if ! LC_ALL=C awk '
  $0=="end-of-facts" {markers++; last=NR}
  END {exit !(markers==1 && last==NR)}
' "$facts"; then
  echo "conformance: the fact stream is incomplete -- expected one terminal end-of-facts record; nothing was checked" >&2
  exit 2
fi

grep '^deviation ' "$facts" > "$tmp/devs" || true
if [ -n "$identity_output" ];then
  LC_ALL=C awk '
    $2~/^(identifier|bundle-id|launchd-label|base|repository|manifest|manifest-outside-complete|feed|line|floor|install-path|go-trimpath|standalone-text|standalone-install-name|standalone-exception|variant-inputs-agree)(:|$)/ {
      scope=$2;sub(/^[^:]*:?/,"",scope)
      if(scope!~/[[:alnum:]]/ || NF<3)bad=1
    }
    END {exit bad ? 2 : 0}
  ' "$tmp/devs" || { echo 'conformance: identity deviations require a subject scope and reason' >&2;exit 2; }
fi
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
if [ -n "$identity_output" ];then : > "$tmp/identity-findings";fi
identity_finding() {
  [ -n "$identity_output" ] || return 0
  [ "$1" != kext-sig-exception ] || set -- kext-exception-exact "$2" "${3:-1}"
  case " $artifact_measurement_rules " in
    *" $1 "*)printf '%s\t%s\t%s\n' "$1" "$2" "${3:-1}" >> "$tmp/identity-findings" || exit 2;;
  esac
}
fail() {  # $1 = check name, $2 = message, $3 = the artifact it concerns (optional), $4 = the archive or pkg holding $3 (optional)
  # spec: SKILL.md "Artifact conformance" -- a deviation excuses only its OWN check, only for the
  #       artifacts it names, and only with a reason (swift-toolchain's swift.org .pkg is the scoping
  #       example there).
  _c="$1"; _msg="$2"; _file="${3:-}"
  _observed="$_c"; _companion=
  case "$_c" in
    floor) _observed=compat-floor;;
    package-install-floor) _c=floor; _companion=compat-floor;;
    no-standalone) _observed=standalone-required;;
  esac
  if [ -n "${4:-}" ]; then reason="$(entry_deviation_reason "$_c" "$4" "$_file")"; else reason="$(deviation_reason "$_c" "$_file")"; fi
  if [ "$_c" = manifest-outside-complete ] && [ -z "$reason" ];then
    reason="$(deviation_reason manifest "$_file")"
  fi
  if [ -n "$reason" ]; then
    identity_finding exception-scoped measured
    identity_finding "$_observed" exempt-with-record
    [ -z "$_companion" ] || identity_finding "$_companion" exempt-with-record
    echo "conformance: ${_c}: DECLARED DEVIATION${_file:+ (${_file})} -- $reason"
    return 0
  fi
  identity_finding "$_observed" fail
  [ -z "$_companion" ] || identity_finding "$_companion" fail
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
# spec: tests/policy-conformance-before-sign-test.sh -- source-declared deferred feeds are explicit partial agreement; full release checks never receive this input implicitly.
if [ -n "$before_request" ];then
 [ -f "$SELF/policy/release-phase-read.awk" ] && [ ! -L "$SELF/policy/release-phase-read.awk" ] || exit 2
 [ -f "$SELF/policy/artifact-fact-coverage.awk" ] && [ ! -L "$SELF/policy/artifact-fact-coverage.awk" ] || exit 2
 shasum -a 256 < "$tmp/before-request" > "$tmp/before-hash";read -r request_sha rest < "$tmp/before-hash"
 awk -v expected_phase=before-sign -v expected_version="$expected" -v phase_sha256="$request_sha" -f "$SELF/policy/release-phase-read.awk" "$tmp/before-request" "$tmp/before-inventory" > "$tmp/deferred-feeds" || exit 2
 awk -F '\t' -f "$SELF/policy/artifact-fact-coverage.awk" "$tmp/before-inventory" FS=' ' "$facts" || { echo 'conformance: before-sign facts do not cover every measured selected subject' >&2;exit 2; }
fi
[ -n "$expected" ] || { echo "conformance: no expected version in the fact stream" >&2; exit 2; }

# spec: SKILL.md "Artifact conformance" axis table -- SIBLINGS: the version has the shape of the
#       scheme INGREDIENTS.md's ## Versioning declares for each product the release ships, else of
#       any declared scheme when no manifest names a declared product; <upstream>-mavericks.N with none.
awk '$1 == "versioning" { print $2, $3 }' "$facts" > "$tmp/versioning"
if [ ! -s "$tmp/versioning" ]; then
  port_shape_status=0
  sh "$SELF/versioning.sh" --validate port "$expected" || port_shape_status=$?
  case "$port_shape_status" in
    0) ;;
    1) fail scheme "version '$expected' is not <upstream>-mavericks.N" ;;
    *) echo "conformance: could not validate the default port version scheme" >&2; exit 2 ;;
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
  identity_finding compat-floor measured
  [ "$floor" = none ] || identity_finding package-install-floor measured
  case "$floor" in
    none)
      awk -v file="$file" '
        $1=="appcast" && $4==file {
          found++
          if(NF!=6 || $6!~/^[0-9]+[.][0-9]+([.][0-9]+)?$/)invalid++
        }
        END{exit !(found && !invalid)}
      ' "$facts" || fail floor "$file declares no installer floor, and no valid appcast minimum system version for it was found" "$file"
      ;;
    missing|invalid)
      case "$floor" in
        missing) echo "conformance: floor: $file contains a Distribution without an installer floor" >&2;;
        invalid) echo "conformance: floor: $file contains a Distribution without one valid installer floor" >&2;;
      esac
      identity_finding package-install-floor fail
      identity_finding compat-floor fail
      status=1 ;;
    10.9.5) ;;
    *) fail package-install-floor "$file declares an install floor of $floor, not 10.9.5" "$file" ;;
  esac
  case "$ident" in
    dev.mavergreen.?*) : ;;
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
    dev.mavergreen.?*) : ;;
    *) fail bundle-id "$file installs $(dec "$path") as '$id', outside dev.mavergreen.*" "$id" ;;
  esac
done < "$facts"
while read -r kind file path label; do
  [ "$kind" = launchd ] || continue
  p="$(dec "$path")"; base="${p##*/}"; base="${base%.plist}"
  case "$label" in
    dev.mavergreen.?*) : ;;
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
# spec: tests/policy-manifest-placement-test.sh -- use measured origins in ordinary conformance while retaining legacy streams without origin facts.
if [ -n "$identity_output" ] || LC_ALL=C grep -Eq '^(manifest-origin|manifest-origins-complete)([[:space:]]|$)' "$facts";then
  LC_ALL=C awk '
    $1=="manifest-origins-complete" {if(NF!=1 || ++complete>1)bad=1}
    $1=="installs" && $3~/^usr\/local\/mavergreen\/[^\/]+\/mavergreen[.]plist$/ {installed[$2 SUBSEP $3]=1}
    $1=="manifest" {records[$2 SUBSEP "usr/local/mavergreen/" $5 "/mavergreen.plist"]=1}
    $1=="manifest-origin" {
      key=$2 SUBSEP $3
      if(NF!=6 || $3!~/^usr\/local\/mavergreen\/[^\/]+\/mavergreen[.]plist$/ ||
         $5!~/^\// || $6!~/^(file|dir|symlink)$/ || key in origin)bad=1
      origin[key]=$6
    }
    END {
      for(key in installed)if(!(key in origin) || origin[key]=="dir")bad=1
      for(key in records)if(origin[key]!="file")bad=1
      for(key in origin) {
        if(origin[key]=="file" && !(key in records))bad=1
        if(origin[key]!="dir" && !(key in installed))bad=1
      }
      exit bad ? 2 : 0
    }
  ' "$facts" || { echo 'conformance: complete installed manifest origin facts are required' >&2;exit 2; }
  while read -r kind pk path component location member_type;do
    [ "$kind" = manifest-origin ] || continue
    [ "$member_type" = file ] ||
      fail manifest "$pk installs $(dec "$path") as $member_type; the manifest must be a regular file" "$pk"
    [ "$location" = / ] ||
      fail manifest "$pk's manifest comes from component $component at $(dec "$location"); its component must install at /" "$pk"
  done < "$facts"
fi
: > "$tmp/prod-of"
# spec: tests/policy-artifact-preset-source-test.sh -- association with a Porthole preset is an installed pkg fact, independent of workflow presence.
while read -r kind package path verdict finding;do
  [ "$kind" = preset-icon-source ] || continue
  identity_finding preset-icon-current measured
  case "$verdict" in
    pass);;
    fail)
      identity_finding preset-icon-current fail
      printf 'conformance: preset-icon-current: %s %s needs its shared preset icon workflow and matching provider sources (%s)\n' \
        "$package" "$(dec "$path")" "$(dec "$finding")" >&2
      status=1;;
    *) exit 2;;
  esac
done < "$facts"
for pk in $(sed -n 's/^pkg \([^ ][^ ]*\) .*/\1/p' "$facts" | sort -u); do
  n="$(awk -v p="$pk" '$2 == p' "$tmp/manifests" | wc -l | tr -d ' ')"
  if [ "$n" -gt 0 ];then
    first="$(awk -v p="$pk" '$2 == p { print $3; exit }' "$tmp/components")"
    [ "$first" = dev.mavergreen.base ] \
      || fail base "$pk installs a product but its first component is '${first:-none}', not dev.mavergreen.base -- its postinstall would run the helper before the base had installed or upgraded it" "$pk"
  fi
  product_files="$(awk -v p="$pk" '$1 == "installs" && $2 == p && index($3, "usr/local/mavergreen/.base/") != 1' "$facts" | wc -l | tr -d ' ')"
  if [ "$product_files" -gt 0 ] && [ "$n" -ne 1 ]; then
    fail manifest "$pk installs $product_files files but carries $n usr/local/mavergreen/<product>/mavergreen.plist manifests; it must carry exactly one, or nothing can find, update or uninstall what it installed" "$pk"
    if [ -n "$identity_output" ];then
      fail manifest-outside-complete "$pk has no unique manifest whose outside list can be verified" "$pk"
    fi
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
  printf '%s %s\n' "$pk" "$mdir" >> "$tmp/prod-of"
  if [ -n "$identity_output" ];then
    # spec: tests/policy-manifest-placement-test.sh -- the registered component must own its manifest even when a later part shares its install tree.
    manifest_owner="$(LC_ALL=C awk -v pkg="$pk" -v path="usr/local/mavergreen/$mdir/mavergreen.plist" '
      $1=="manifest-origin" && $2==pkg && $3==path {print $4;exit}
    ' "$facts")" || exit 2
    [ "$manifest_owner" = "$mid" ] || fail manifest "$pk's manifest is owned by $manifest_owner, expected $mid" "$pk"
    LC_ALL=C awk -v pkg="$pk" '
      $2==pkg && $1=="installs" {print $3}
    ' "$facts" > "$tmp/outside-installed" || exit 2
    LC_ALL=C awk -v product_prefix="usr/local/mavergreen/$mdir/" -v exclude_base=1 \
      -f "$SELF/lib/manifest-outside.awk" "$tmp/outside-installed" > "$tmp/outside-canonical" || exit 2
    LC_ALL=C sort -u "$tmp/outside-canonical" > "$tmp/outside-expected" || exit 2
    LC_ALL=C awk -v pkg="$pk" '$2==pkg && $1=="manifest-outside" {print $3}' "$facts" > "$tmp/outside-observed" || exit 2
    LC_ALL=C sort "$tmp/outside-observed" > "$tmp/outside-actual" || exit 2
    cmp -s "$tmp/outside-expected" "$tmp/outside-actual" ||
      fail manifest-outside-complete "$pk's manifest outside list differs from installed paths collapsed to their outermost bundles" "$pk"
  fi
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

# spec: tests/policy-artifact-sdk-identity-test.sh -- the packaged SDK directory independently identifies its product and receipt.
awk '
  $1=="manifest" && ($3~/^sdk[0-9]/ || $4~/^dev[.]mavergreen[.]longboat[.]sdk[0-9]/) {
    product[$2]=$3; manifest_id[$2]=$4; directory[$2]=$5
  }
  $1=="pkg" {receipt[$2]=$5}
  $1=="installs" {
    depth=split($3, fields, "/")
    if(depth>=7 && fields[1]=="usr" && fields[2]=="local" && fields[3]=="mavergreen" &&
       fields[4]~/^sdk[0-9]/ && fields[5]=="SDKs" && fields[6]~/^MacOSX.*[.]sdk$/)
      sdk[$2,fields[4],fields[6]]=1
  }
  END {
    for(subject in sdk) {
      split(subject, keys, SUBSEP)
      file=keys[1]; tree=keys[2]; name=keys[3]
      if((file in product) && tree==directory[file]) {
        count[file]++
        sub(/^MacOSX/, "", name); sub(/[.]sdk$/, "", name)
        version[file]=name
      }
    }
    for(file in product)
      print file, product[file], manifest_id[file], (receipt[file]!="" ? receipt[file] : "none"), count[file]+0, version[file]
  }
' "$facts" > "$tmp/sdk-products" || exit 2
while read -r package product manifest_id receipt sdk_count sdk_version;do
  identity_finding sdk-short-derived measured
  if [ "$sdk_count" != 1 ];then
    fail sdk-short-derived "$package installs $sdk_count distinct SDK directories in $product; expected one" "$package"
    continue
  fi
  if ! derived_short="$(shipyard_sdk_short "$sdk_version")";then
    fail sdk-short-derived "$package has an SDK directory with an invalid version '$sdk_version'" "$package"
    continue
  fi
  case "$sdk_version:$product" in
    10.9:sdk109|11.3:sdk113) derived_short=$product ;;
  esac
  expected_id=dev.mavergreen.longboat.$derived_short
  [ "$product" = "$derived_short" ] && [ "$manifest_id" = "$expected_id" ] && [ "$receipt" = "$expected_id" ] ||
    fail sdk-short-derived "$package installs SDK $sdk_version as $product ($manifest_id, receipt $receipt); expected $derived_short with identifier $expected_id" "$package"
done < "$tmp/sdk-products"

# spec: tests/artifact-conformance-test.sh -- a requires-on-host entry names x86_64 or arm64 and a product
#       shipyard registers, and never the manifest's own product.
grep '^manifest-requires-on-host ' "$facts" > "$tmp/reqhost" || true
while read -r _ rf ra rs rr; do
  identity_finding requires-on-host measured
  case "$ra" in
    x86_64|arm64) : ;;
    *) fail requires-on-host "$rf requires ${rs%%>=*} on $ra, which is not x86_64 or arm64" "$rf"; continue ;;
  esac
  [ "$rr" != none ] \
    || { fail requires-on-host "$rf requires ${rs%%>=*} on $ra, which is not in shipyard's scripts/product-names" "$rf"; continue; }
  [ "$(awk -v p="$rf" '$2 == p { print $3; exit }' "$tmp/manifests")" != "${rs%%>=*}" ] \
    || fail requires-on-host "$rf requires ${rs%%>=*} on $ra, which is its own product" "$rf"
  case "$rs" in
    *'>='*)
      minimum="$(dec "${rs#*>=}")"
      numeric "$(comparison_key "$minimum")" ||
        fail requires-on-host "$rf requires ${rs%%>=*} on $ra with '$minimum', which is not an orderable version" "$rf"
      ;;
  esac
done < "$tmp/reqhost"

# spec: tests/artifact-conformance-test.sh -- slimming touches only slim-host files, so a product whose
#       bin/ or libexec/ holds fat Mach-O host executables declares where its host payload is.
grep '^manifest-slim-host ' "$facts" > "$tmp/slim-globs" || true
while read -r _ package encoded_glob;do
  identity_finding slim-host measured
  glob="$(dec "$encoded_glob")"
  sh "$SELF/render-manifest.sh" --validate-slim-host "$glob" || fail slim-host "$package has invalid slim-host glob '$glob'" "$package"
done < "$tmp/slim-globs"
grep '^manifest-fat-host ' "$facts" > "$tmp/fathost" || true
while read -r _ ff fh; do
  [ "$fh" = yes ] || continue
  awk -v f="$ff" '$2 == f {k=1} END{exit !k}' "$tmp/slim-globs" && continue
  identity_finding slim-host measured
  fail slim-host "$ff has fat host executables under bin/ or libexec/ but declares no --slim-host; declare the paths that hold its host programs and the libraries they load" "$ff"
done < "$tmp/fathost"

if [ -n "$identity_output" ];then
  # spec: tests/policy-artifact-feed-test.sh -- manifest identity requires complete scalar readback.
  LC_ALL=C awk '
    $1=="manifest" {manifests[$2]++}
    $1=="manifest-appcast" {if(NF!=3)bad=1;appcasts[$2]++}
    $1=="manifest-line" {if(NF!=3)bad=1;lines[$2]++}
    END {
      for(pkg in manifests)if(appcasts[pkg]!=manifests[pkg] || lines[pkg]!=manifests[pkg])bad=1
      for(pkg in lines)if(!(pkg in manifests))bad=1
      for(pkg in appcasts)if(!(pkg in manifests))bad=1
      exit bad ? 2 : 0
    }
  ' "$facts" || { echo 'conformance: complete manifest appcast and line observations are required' >&2;exit 2; }
fi

# spec: tests/policy-artifact-adaptive-updater-test.sh -- one Shipyard package must serve both native hosts.
shipyard_packages=0
while read -r kind package verdict finding;do
  [ "$kind" = shipyard-updater-adaptive ] || continue
  shipyard_packages=$((shipyard_packages + 1))
  identity_finding updater measured
  identity_finding single-adaptive-artifact measured
  case "$verdict" in
    pass);;
    fail)
      identity_finding updater fail
      identity_finding single-adaptive-artifact fail
      printf 'conformance: single-adaptive-artifact: %s: %s\n' "$package" "$(dec "$finding")" >&2
      status=1;;
    *) exit 2;;
  esac
done < "$facts"
if [ "$shipyard_packages" -gt 1 ]; then
  identity_finding single-adaptive-artifact fail
  printf 'conformance: single-adaptive-artifact: expected one Shipyard product package; found %s\n' "$shipyard_packages" >&2
  status=1
fi

# spec: tests/set-install-floor-base-test.sh -- a declared multipart package must retain static part order and ownership.
while read -r kind package verdict finding;do
  [ "$kind" = multipart-package-layout ] || continue
  case "$verdict" in
    not-applicable);;
    pass) identity_finding large-package-components measured;;
    fail)
      identity_finding large-package-components measured
      identity_finding large-package-components fail
      printf 'conformance: large-package-components: %s: %s\n' "$package" "$(dec "$finding")" >&2
      status=1;;
    *) exit 2;;
  esac
done < "$facts"

# spec: tests/policy-required-symbol-purpose-test.sh -- the native Go toolchain requires a measured caller and provider in the selected installed payload.
while read -r kind package verdict finding;do
  [ "$kind" = required-symbol-purpose ] || continue
  identity_finding required-symbol-purpose measured
  case "$verdict" in
    pass);;
    fail)
      identity_finding required-symbol-purpose fail
      printf 'conformance: required-symbol-purpose: %s: %s\n' "$package" "$(dec "$finding")" >&2
      status=1;;
    *)exit 2;;
  esac
done < "$facts"

# spec: tests/policy-artifact-updater-agent-test.sh -- a scheduled invocation is a measured updater identity obligation.
while read -r kind package agent verdict finding;do
  [ "$kind" = updater-agent-mode ] || continue
  identity_finding updater measured
  [ "$verdict" != fail ] || fail updater "$package installs an invalid scheduled updater at $(dec "$agent"): $(dec "$finding")" "$package"
done < "$facts"

# spec: tests/artifact-conformance-test.sh -- line identity: an updater's app, bundle id, label and
#       feed are the derived record's, a lined product's line is its version and its repo's suffix,
#       and a release is built in the repo the registry assigns each of its products.
repository="$(sed -n 's/^repository \([^ ][^ ]*\)$/\1/p' "$facts" | head -1)"
# spec: tests/policy-artifact-line-test.sh -- line components come from upstream, before either packaging suffix.
up="${expected%%-mavericks.*}"; up="${up%%-mavergreen.*}"; up="${up#v}"
c1="${up%%.*}"; c1="${c1%%[!0-9]*}"; c12=""
: > "$tmp/feed-packages"
case "$up" in
  *.*)
    _r="${up#*.}"; _r="${_r%%.*}"; _r="${_r%%[!0-9]*}"
    [ -z "$_r" ] || c12="$c1$_r";;
esac
while read -r pk P; do
  repo="$(awk -v m="$P" '$1 == "registered" && $2 == m { print $4; exit }' "$facts")"
  [ -n "$repo" ] && [ "$repo" != none ] || continue
  want_id=""; want_label=""; want_app=""; want_feed=""
  read -r _ _ want_id want_label want_app want_feed <<EOF
$(awk -v m="$P" '$1 == "derived" && $2 == m { print; exit }' "$facts")
EOF
  if [ -n "$want_label" ]; then
    if [ -n "$identity_output" ] &&
      awk -v p="$pk" -v app="$want_app" '
        $2==p && $3==app && $1=="bundle" {bundle=1}
        $2==p && $3==app && $1=="sparkle" {polls=1}
        END{exit !(bundle && !polls)}
      ' "$facts";then
      fail feed "$pk installs $P's updater without its SUFeedURL $want_feed" "$pk"
    fi
    awk -v p="$pk" '$1 == "sparkle" && $2 == p { print $3, $4 }' "$facts" > "$tmp/sparkle-$pk"
    while read -r spath sfeed; do
      identity_finding updater measured
      [ "$spath" = "$want_app" ] \
        || fail updater "$pk installs a Sparkle updater at $(dec "$spath"); $P's is $(dec "$want_app"), from scripts/product-names" "$pk"
      sid="$(awk -v p="$pk" -v b="$spath" '$1 == "bundle" && $2 == p && $3 == b { print $4; exit }' "$facts")"
      [ "$sid" = "$want_id" ] \
        || fail updater "$pk's updater $(dec "$spath") is '${sid:-none}'; $P's is $want_id -- build it with mavericks_add_updater_app(PRODUCT $P)" "$pk"
      [ "$sfeed" = "$want_feed" ] \
        || fail feed "$pk's updater polls $sfeed; $P's feed is $want_feed" "$pk"
    done < "$tmp/sparkle-$pk"
    if [ -s "$tmp/sparkle-$pk" ]; then
      awk -v p="$pk" -v l="$want_label" -v path="Library/LaunchAgents/$want_label.plist" '
        $1=="launchd" && $2==p && $3==path && $4==l {n++}
        END{exit n!=1}
      ' "$facts" ||
        fail updater "$pk ships $P's updater but no unique LaunchAgent labelled $want_label at Library/LaunchAgents/$want_label.plist" "$pk"
      if ! grep -q "^appcast $P\.xml " "$facts";then
        if [ -n "$before_request" ] && awk -F '\t' -v path="$P.xml" '$1=="feed" && $2==path {found=1} END{exit !found}' "$tmp/deferred-feeds";then
          printf 'conformance: feed: before-sign deferred production of %s\n' "$P.xml"
        else
          fail feed "$pk ships $P's updater, but the dist carries no $P.xml -- /latest/download/$P.xml would 404 for every installed $P" "$pk"
        fi
      fi
      want_ma="$want_feed"
    else
      want_ma=none
    fi
    if [ -n "$identity_output" ] && [ "$want_ma" != none ];then
      printf '%s\n' "$pk" >> "$tmp/feed-packages" || exit 2
    fi
    ma="$(awk -v p="$pk" '$1 == "manifest-appcast" && $2 == p { print $3; exit }' "$facts")"
    [ -z "$ma" ] || [ "$ma" = "$want_ma" ] \
      || fail feed "$pk's manifest names the feed '$ma'; it should name '$want_ma' (a product with no updater names none)" "$pk"
    awk -v p="$pk" '$1 == "launchd" && $2 == p && index($4, "updatecheck") { print $3, $4 }' "$facts" > "$tmp/uc-$pk"
    while read -r job_path ul; do
      identity_finding updater measured
      [ "$ul" = "$want_label" ] && [ "$job_path" = "Library/LaunchAgents/$want_label.plist" ] ||
        fail updater "$pk installs the update-check job $ul at $(dec "$job_path"); $P's is $want_label under Library/LaunchAgents" "$pk"
    done < "$tmp/uc-$pk"
  fi
  ml="$(awk -v p="$pk" '$1 == "manifest-line" && $2 == p { print $3; exit }' "$facts")"
  case "$ml" in
    ''|none|cross) lv="";;
    *-cross)
      lv="${ml%-cross}"
      retirement_status=0
      grep -qxF "$P" "$SELF/retiring-cross-names" || retirement_status=$?
      case "$retirement_status" in
        0);;
        1)fail line "$pk uses transitional line $ml, but $P is absent from the retiring cross products" "$pk";;
        *)exit 2;;
      esac;;
    *) lv="$ml";;
  esac
  case "$repo" in
    *-*) case "${repo##*-}" in
           ''|*[!0-9]*) : ;;
           *)
             [ -n "$lv" ] || identity_finding line measured
             [ -n "$lv" ] || fail line "$pk ships $P from the line repo $repo, so its manifest must declare line ${repo##*-} (or ${repo##*-}-cross); it declares '${ml:-none}'" "$pk" ;;
         esac ;;
  esac
  if [ -n "$lv" ]; then
    identity_finding line measured
    case "$repo" in
      *-"$lv") : ;;
      *) fail line "$pk is line $ml, so its repo is <product>-$lv, but scripts/product-names puts $P in $repo" "$pk" ;;
    esac
    [ "$lv" = "$c1" ] || [ "$lv" = "$c12" ] \
      || fail line "$pk is line $ml, but version $expected is line $c1${c12:+ or $c12}" "$pk"
  fi
done < "$tmp/prod-of"
if [ -n "$repository" ];then
  while read -r kind pk product rest;do
    [ "$kind" = manifest ] || continue
    repo="$(awk -v product="$product" '$1=="registered" && $2==product {print $4;exit}' "$facts")"
    [ "${repository#*/}" = "$repo" ] \
      || fail repository "$pk ships $product, which scripts/product-names assigns to ${repo:-none}, but this release is built in $repository" "$pk"
  done < "$tmp/manifests"
fi

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Standalone archive"
while read -r kind file verdict why install_name requirements; do
  if [ "$kind" = standalone-relocation ];then
    case "$verdict" in
      pass|fail|exempt-with-record) identity_finding standalone-relocatable measured;;
      not-applicable);;
      *) exit 2;;
    esac
    case "$verdict" in
      fail) identity_finding standalone-relocatable fail; status=1;;
      exempt-with-record) identity_finding standalone-relocatable exempt-with-record;;
    esac
    continue
  fi
  if [ "$kind" = standalone-text-unused ]; then
    identity_finding standalone-text fail
    echo "conformance: standalone-text: INGREDIENTS.md's standalone-text:$file excuses nothing in any standalone archive of this release -- drop it" >&2; status=1; continue
  fi
  if [ "$kind" = standalone-install-name-unused ]; then
    identity_finding standalone-install-name fail
    echo "conformance: standalone-install-name: INGREDIENTS.md's standalone-install-name:$file excuses nothing in any standalone archive of this release -- drop it" >&2; status=1; continue
  fi
  if [ "$kind" = standalone-flow ]; then
    [ "$verdict" != pkg-first ] || echo "conformance: standalone: $file: pkg-first, with no packaging/<short>.standalone-bundled; convert to archive-first (derive_pkg_tree.sh) at the next release"
    continue
  fi
  if [ "$kind" = standalone-derivation ];then
    if [ "$verdict" = fail ];then
      printf 'conformance: archive-primary: %s from %s (%s)\n' "$why" "$file" "$(dec "$install_name")" >&2
      status=1
    fi
    continue
  fi
  if [ "$kind" = bundled-requires ] || [ "$kind" = archive-primary ];then
    identity_finding "$kind" measured
    case "$verdict" in
      pass) ;;
      fail)
        identity_finding "$kind" fail
        printf 'conformance: %s: %s from %s (%s)\n' "$kind" "$why" "$file" "$(dec "$install_name")" >&2
        status=1;;
      *) exit 2;;
    esac
    continue
  fi
  if [ "$kind" = standalone-checks ];then
    [ "$verdict" != fail ] || identity_finding standalone-shape fail
    case "$why" in fail|exempt-with-record) identity_finding standalone-text "$why";; esac
    case "$install_name" in fail|exempt-with-record) identity_finding standalone-install-name "$install_name";; esac
    case "$requirements" in fail|exempt-with-record) identity_finding standalone-requires "$requirements";; esac
    continue
  fi
  [ "$kind" = standalone ] || continue
  if [ "$verdict" != ok ];then
    echo "conformance: standalone: $file: $(dec "${why:-check-standalone-archive.sh refused it}")" >&2
    status=1
  fi
done < "$facts"
# spec: tests/policy-standalone-exception-test.sh -- an archive can conflict with an exception even without a matching package.
while read -r kind archive _;do
  [ "$kind" = asset ] || continue
  archive_top=$(shipyard_standalone_top "$archive") || continue
  archive_product=${archive_top#* }
  [ -n "$(deviation_reason no-standalone "$archive_product")" ] || continue
  identity_finding standalone-exception measured
  identity_finding standalone-exception fail
  echo "conformance: standalone: $archive_product: INGREDIENTS.md declares no-standalone for $archive_product, but the release carries $archive -- drop the declaration or the archive" >&2
  status=1
done < "$facts"
awk '!seen[$2]++' "$tmp/prod-of" > "$tmp/sa-products"
# spec: tests/artifact-conformance-standalone-test.sh -- a release demonstrates adoption with an observed matching archive and retires its old exception.
while read -r pk P; do
  repo="$(awk -v m="$P" '$1 == "registered" && $2 == m { print $4; exit }' "$facts")"
  [ -n "$repo" ] && [ "$repo" != none ] || continue
  identity_finding standalone-required measured
  have=""
  for v in "$expected" "${expected#v}"; do
    for a in universal x86_64 arm64; do
      n="$P-$v-macos-$a.tar.gz"
      case " $have " in *" $n "*) continue ;; esac
      if awk -v n="$n" '$1 == "asset" && $2 == n { f = 1 } END { exit !f }' "$facts"; then have="${have:+$have }$n"; fi
    done
  done
  reason="$(deviation_reason no-standalone "$P")"
  grandfathered=no
  if [ -f "$SELF/conventions-grandfathered" ];then
    grandfather_status=0
    grep -qxF "standalone $repo $P" "$SELF/conventions-grandfathered" || grandfather_status=$?
    case "$grandfather_status" in 0) grandfathered=yes;; 1);; *) exit 2;; esac
  fi
  if [ -n "$have" ]; then
    for n in $have; do
      archive_verdict=$(awk -v n="$n" '$1 == "standalone" && $2 == n { print $3; exit }' "$facts") || exit 2
      case "$archive_verdict" in
        ok) ;;
        fail) identity_finding standalone-required fail ;;
        *) echo "conformance: standalone: $n: artifact-facts.sh did not judge it with check-standalone-archive.sh" >&2
           identity_finding standalone-required fail; status=1 ;;
      esac
    done
    if [ "$grandfathered" = yes ];then
      echo "conformance: standalone: $P publishes $have; remove its standalone $repo $P grandfathered line" >&2
      identity_finding standalone-required fail
      status=1
    fi
  elif [ -n "$reason" ];then
    identity_finding standalone-required exempt-with-record
    identity_finding standalone-exception measured
    identity_finding standalone-exception exempt-with-record
    printf 'conformance: no-standalone: DECLARED DEVIATION (%s) -- %s\n' "$P" "$reason"
  elif [ "$grandfathered" = yes ]; then
    identity_finding standalone-required exempt-with-record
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
    Library/LaunchAgents/dev.mavergreen.?*.plist|Library/LaunchDaemons/dev.mavergreen.?*.plist)
      case "${path#Library/}" in */*/*) :;; *) continue;; esac;;
  esac
  p="$(dec "$path")"
  r="$(deviation_reason install-path "$p")"
  if [ -n "$r" ]; then printf '%s\n' "$r" >> "$tmp/ip-dev"
  else printf '%s: %s\n' "$file" "$p" >> "$tmp/ip-fail"; fi
done < "$facts"
sort "$tmp/ip-dev" | uniq -c | while read -r n r; do
  echo "conformance: install-path: DECLARED DEVIATION ($n files) -- $r"
done
nexempt="$(wc -l < "$tmp/ip-dev" | tr -d ' ')"
[ "$nexempt" -eq 0 ] || identity_finding install-path exempt-with-record "$nexempt"
nfail="$(wc -l < "$tmp/ip-fail" | tr -d ' ')"
if [ "$nfail" -gt 0 ]; then
  identity_finding install-path fail "$nfail"
  head -20 "$tmp/ip-fail" | while IFS= read -r l; do
    echo "conformance: install-path: $l -- outside usr/local/mavergreen/<its product>, usr/local/mavergreen/.base (with the base component), Applications, Library/Application Support/Mavergreen and dev.mavergreen.* launchd jobs" >&2
  done
  [ "$nfail" -le 20 ] || echo "conformance: install-path: ... and $((nfail - 20)) more" >&2
  status=1
fi
echo "conformance: install-path: checked $installs_seen installed files"

# spec: tests/artifact-conformance-test.sh -- the final feed of a paired Clang or Go
#       Distribution advertises its own package minimum, independently of the shared notes.
: > "$tmp/paired-toolchain-floors"
if [ -z "$before_request" ];then
  LC_ALL=C awk -v version="$expected" '
    function valid(v) {return v~/^[0-9]+[.][0-9]+([.][0-9]+)?$/}
    $1=="pkg" && $3==version && $5~/^dev[.]mavergreen[.](clang[.]clang[0-9]+|golang[.]go[0-9]+)(-cross)?$/ {
      count[$5]++; file[$5]=$2; floor[$5]=$4
    }
    END {
      for(id in count) {
        if(id!~/-cross$/)continue
        native=id; sub(/-cross$/, "", native)
        if(!(native in count) || count[id]!=1 || count[native]!=1)continue
        if(valid(floor[id]) && valid(floor[native])) {
          print file[id], floor[id]
          print file[native], floor[native]
        }
      }
    }
  ' "$facts" > "$tmp/paired-toolchain-floors" || exit 2
fi

# spec: SKILL.md "Artifact conformance" axis table -- ITSELF: the appcast describes this release, and
#       its enclosure names a published asset at its real length.
while read -r kind file ver enclosure length minos; do
  [ "$kind" = appcast ] || continue
  [ "$ver" = "$expected" ] \
    || fail version "$file advertises version $ver, the release is $expected" "$file"
  actual="$(awk -v enclosure="$enclosure" '$1=="asset" && $2==enclosure {print $3;exit}' "$facts")" || exit 2
  if [ -z "$actual" ]; then
    fail enclosure "$file points at '$enclosure', which is not among the published assets" "$file"
  elif [ "$actual" != "$length" ]; then
    fail length "$file says '$enclosure' is $length bytes; it is $actual" "$file"
  fi
  if [ -s "$tmp/paired-toolchain-floors" ];then
    package_minimum="$(awk -v enclosure="$enclosure" '$1==enclosure {print $2;exit}' "$tmp/paired-toolchain-floors")" || exit 2
    if [ -n "$package_minimum" ] && { ! numeric "$minos" || [ "$(ver_cmp "$minos" "$package_minimum")" != 0 ]; };then
      fail floor "$file advertises install floor ${minos:--}, but $enclosure declares $package_minimum" "$file"
    fi
  fi
done < "$facts"

# platform: an enclosure URL carries the release tag.
while read -r kind file url; do
  [ "$kind" = enclosure-url ] || continue
  # spec: tests/policy-artifact-appcast-xml-test.sh -- with repository evidence the enclosure names that repository's release asset.
  if [ -n "$repository" ];then
    if ! printf '%s\n' "$url" | shipyard_release_enclosure_url "$repository" "$expected";then
      fail enclosure-url "$file points outside this repository's release ($repository, $expected): $url" "$file"
    fi
    continue
  fi
  # platform: a self-upstream product's tag carries a leading v (magic-trackpad2's v0.5.5), while
  #           $expected is the bare version, so both spellings name THIS release.
  case "$url" in
    */download/"$expected"/*|*/download/v"$expected"/*) : ;;
    *) fail enclosure-url "$file points outside this release: $url -- Sparkle would silently serve users a different build than the one just published, and every other check here still passes because both artifacts are individually fine" "$file" ;;
  esac
done < "$facts"

if [ -n "$identity_output" ];then
  while read -r kind asset _; do
    [ "$kind" = asset ] || continue
    case "$asset" in
      appcast*.xml) fail feed "$asset is a retired feed name; publish a feed under its updater's derived name" "$asset";;
    esac
  done < "$facts"
fi

while read -r kind af _ enc _; do
  [ "$kind" = appcast ] || continue
  ep="$(awk -v f="$enc" '$1 == f { print $2; exit }' "$tmp/prod-of")"
  if [ -n "$identity_output" ] && ! grep -qxF "$enc" "$tmp/feed-packages";then
    fail feed "$af describes $enc, which installs no updater with a derived feed" "$af"
    continue
  fi
  [ -n "$ep" ] || continue
  [ "$af" = "$ep.xml" ] \
    || fail feed "$af describes $enc, which ships $ep; its feed is $ep.xml, the file $ep's updater polls" "$af"
done < "$facts"

# spec: SKILL.md "Release notes", "Three enforcement layers" -- this is the conformance layer: does
#       the Sparkle appcast's <description> agree with the GitHub Release body, which neither the gate
#       nor the publisher can see (both run before the appcast exists). Edge cases (a notes file
#       staged under a name this check doesn't recognize, an appcast with no matching render) are
#       covered in tests/artifact-conformance-test.sh.
# spec: tests/policy-artifact-before-sign-test.sh -- a matching appcast can still repeat an invented archive listing.
awk '
  $1=="notes-standalone" {notes[$2]=$3}
  $1=="standalone-notes-view" {archives++; if($3!="unreadable") sections[$3]=1}
  END {
    for(file in notes) {
      section=notes[file]
      if(!archives && section=="none")continue
      printf "%s\t%s\n", file, (section in sections) ? "pass" : "fail"
    }
  }
' "$facts" > "$tmp/standalone-notes" || exit 2
while IFS="$(printf '\t')" read -r note verdict;do
  identity_finding standalone-notes measured
  if [ "$verdict" = fail ];then
    identity_finding standalone-notes fail
    printf 'conformance: standalone-notes: %s does not describe a shipped standalone archive exactly\n' "$note" >&2
    status=1
  fi
done < "$tmp/standalone-notes"
# spec: tests/artifact-conformance-standalone-test.sh -- the release body must name the declared requirements of the exact archive it describes.
awk '
  $1=="standalone-requires-view" {required[$2]=$3}
  $1=="notes-standalone-requires" {archive[$2]=$3; mentioned[$2]=$4}
  END {
    for(file in archive) {
      asset=archive[file]
      if(asset in required && required[asset]!="unreadable" && mentioned[file]!=required[asset])printf "%s\t%s\n", file, asset
    }
  }
' "$facts" > "$tmp/standalone-requires-notes" || exit 2
while IFS="$(printf '\t')" read -r note archive;do
  identity_finding standalone-requires fail
  printf 'conformance: standalone-requires: %s must name the packaged requirements for %s\n' "$note" "$archive" >&2
  status=1
done < "$tmp/standalone-requires-notes"
# spec: tests/artifact-conformance-test.sh -- compare the final body to its owning package floor independently of appcast versions.
if [ -z "$before_request" ]; then
  notes_floor_rc=0
  sh "$SELF/policy/rules/notes-install-floor.sh" "$facts" "$expected" > "$tmp/notes-floor" || notes_floor_rc=$?
  case "$notes_floor_rc" in
    0) ;;
    1) while IFS= read -r why; do fail notes-floor "$why" RELEASE_NOTES.md; done < "$tmp/notes-floor" ;;
    *) echo 'conformance: the release notes install-floor proof could not be measured' >&2; exit 2 ;;
  esac
fi
shipyard_appcast_notes_check "$facts" fail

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

variant_count=0
if [ -n "$identity_output$before_request" ];then
  LC_ALL=C awk -v version="$expected" -f "$SELF/lib/artifact-variant-records.awk" "$facts" > "$tmp/variant-records" || exit 2
  while read -r variant_status detail;do
    case "$variant_status" in
      measured)variant_count=$detail;identity_finding variant-inputs-agree measured "$detail";;
      fail)
        identity_finding variant-inputs-agree fail
        printf 'conformance: ingredients: %s\n' "$detail" >&2
        status=1;;
      *)exit 2;;
    esac
  done < "$tmp/variant-records"
fi
per_variant=" variant arch prefix pkg identifier "
for key in $(sed -n 's/^build-info [^ ][^ ]* \([^ ][^ ]*\) .*/\1/p' "$facts" | sort -u); do
  case "$per_variant" in *" $key "*) continue ;; esac
  vals="$(sed -n "s/^build-info [^ ][^ ]* $key \(..*\)$/\1/p" "$facts" | sort -u)"
  [ "$(printf '%s\n' "$vals" | wc -l | tr -d ' ')" -le 1 ] && continue
  files="$(sed -n "s/^build-info \([^ ][^ ]*\) $key .*/\1/p" "$facts" | tr '\n' ' ')"
  if [ "$variant_count" -gt 1 ];then
    if [ -n "$(deviation_reason ingredients)" ];then
      identity_finding variant-inputs-agree exempt-with-record
    else
      identity_finding variant-inputs-agree fail
    fi
  fi
  fail ingredients "variants disagree about $key: $(printf '%s' "$vals" | tr '\n' '/') (from $files)"
done

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- every shipped
#       Mach-O slice records its arch's pinned minos and SDK, unless its bytes are a pinned third-party
#       binary or a declared sdk-pin:<glob> deviation names its path.
while read -r kind file path arch ft mn sd sha; do
  [ "$kind" = macho ] || continue
  # spec: scripts/policy/explain/compat-floor.md -- floor and SDK can fail independently on the same slice.
  if [ "$arch:$ft:$mn" = x86_64:OBJECT:- ] || [ "$arch:$ft" = x86_64:KEXTBUNDLE ];then
    identity_finding compat-floor unmeasured
  else
    identity_finding compat-floor measured
    pinned_floor=$(shipyard_sdk_floor "$arch") || pinned_floor=
    if [ -z "$pinned_floor" ] || [ "$mn" != "$pinned_floor" ];then
      if shipyard_sdk_exempt_sha256 "$sha" || [ -n "$(entry_deviation_reason sdk-pin "$file" "$(dec "$path")")" ];then
        identity_finding compat-floor exempt-with-record
      else
        identity_finding compat-floor fail
      fi
    fi
  fi
  if shipyard_sdk_exempt_sha256 "$sha";then
    identity_finding sdk-pin measured
    identity_finding sdk-pin exempt-with-record
    echo "conformance: sdk-pin: $file installs $(dec "$path") ($arch): pinned third-party bytes; SDK values are exempt"
    continue
  fi
  if why="$(shipyard_sdk_rule "$arch" "$ft" "$mn" "$sd")";then
    case "$arch:$ft:$mn:$sd" in
      x86_64:KEXTBUNDLE:*|x86_64:OBJECT:10.9:n/a|x86_64:OBJECT:-:-) identity_finding sdk-pin unmeasured ;;
      *) identity_finding sdk-pin measured ;;
    esac
  else
    identity_finding sdk-pin measured
    fail sdk-pin "$file installs $(dec "$path") ($arch): $why" "$(dec "$path")" "$file"
  fi
done < "$facts"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Family conventions" check 37 --
#       a pkg ships x86_64 unless INGREDIENTS.md declares '- arm64:<glob>: <reason>' for the install
#       path; a Sparkle updater's slices are exempt, and where the registry derives the product's
#       updater, only that bundle's. A repo grandfathered as modern-smoke is warned.
arm_gf=no
[ -n "$repository" ] && [ -f "$SELF/conventions-grandfathered" ] \
  && grep -qxF "modern-smoke ${repository#*/} release.yml:modern-smoke" "$SELF/conventions-grandfathered" && arm_gf=yes
awk '
  $1=="pkg" {package[$2]=1}
  $1=="manifest" {product[$2]=$3}
  $1=="derived" {registered_app[$2]=$5}
  $1=="sparkle" {sparkle[$2,$3]=1}
  $1=="macho" && $4~/^arm64e?$/ {slice[$2,$3,$4]=1}
  END {
    for(key in sparkle) {
      split(key, fields, SUBSEP); file=fields[1]; app=fields[2]; short=product[file]
      if(short!="" && (short in registered_app) && registered_app[short]!=app)continue
      updater[file,app "/"]=1
    }
    for(key in slice) {
      split(key, fields, SUBSEP); file=fields[1]; path=fields[2]; arch=fields[3]
      if(!(file in package))continue
      role="payload"
      for(subject in updater) {
        split(subject, fields, SUBSEP)
        if(fields[1]==file && index(path,fields[2])==1){role="updater";break}
      }
      print file, path, arch, role
    }
  }
' "$facts" > "$tmp/arm64-unsorted" || exit 2
LC_ALL=C sort "$tmp/arm64-unsorted" > "$tmp/arm64" || exit 2
arm_declared=0; arm_undeclared=0
while read -r file path arch role;do
  identity_finding arch-declared measured
  if [ "$role" = updater ];then
    identity_finding arch-declared exempt-with-record
    continue
  fi
  installed_path="$(dec "$path")"
  ordinary="$(deviation_reason arm64 "$installed_path")"
  pure="$(deviation_reason arm64-pure-go "$installed_path")"
  if [ -n "$ordinary$pure" ];then arm_declared=$((arm_declared + 1));continue;fi
  arm_undeclared=$((arm_undeclared + 1))
  msg="arm64: $file installs $installed_path with an arm64 slice ($arch), and no '- arm64:<glob>: <reason>' under INGREDIENTS.md's ## Conformance deviations matches that install path"
  if [ "$arm_gf" = yes ];then
    identity_finding arch-declared exempt-with-record
    [ "$arm_undeclared" -gt 20 ] ||
      echo "::warning::conformance: $msg (grandfathered: modern-smoke ${repository#*/})"
  else
    identity_finding arch-declared fail
    [ "$arm_undeclared" -gt 20 ] || echo "conformance: $msg" >&2
    status=1
  fi
done < "$tmp/arm64"
if [ "$arm_undeclared" -gt 20 ];then
  if [ "$arm_gf" = yes ];then echo "::warning::conformance: arm64: and $((arm_undeclared - 20)) more undeclared arm64 slices"
  else echo "conformance: arm64: and $((arm_undeclared - 20)) more undeclared arm64 slices" >&2;fi
fi
[ "$arm_declared" -eq 0 ] && [ "$arm_undeclared" -eq 0 ] ||
  echo "conformance: arm64: $arm_declared declared, $arm_undeclared undeclared non-updater arm64 slices in pkgs"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Family conventions" check 37 --
#       a pkg's arm64 slice that '- arm64-pure-go:<glob>: <reason>' covers runs no modern-smoke, so it is
#       proven here: Go without cgo, Go's own linker, only the libraries Go's runtime loads, a macOS
#       LC_BUILD_VERSION at the arm64 floor, an x86_64 slice beside it, and every page of an ad-hoc
#       signature. Reported directly, never through fail(): the declaration's own name would excuse it.
pg_n=0
pg_fail() {  # $1 = finding
  echo "conformance: arm64-pure-go: $file installs $p ($arch): $1 -- drop the arm64-pure-go declaration and run modern-smoke (see the conventions skill, check 37)" >&2
  if [ "$pg_ok" = yes ]; then identity_finding arm64-pure-go-proof fail; fi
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
  identity_finding arm64-pure-go-proof measured
  pf="$(awk -v f="$file" -v q="$path" -v a="$arch" '
    $1=="pure-go" && $2==f && $3==q && $4==a {
      matches++
      if (NF==10) proof=$5 " " $6 " " $7 " " $8 " " $9 " " $10
    }
    END {
      if (matches==1 && proof!="") print proof
      else if (matches) print "ambiguous"
    }
  ' "$facts")"
  case "$pf" in
    '') pg_fail "no pure-go facts -- artifact-facts.sh did not read it"; continue ;;
    ambiguous) pg_fail "ambiguous pure-go facts -- expected exactly one complete record for this slice"; continue ;;
  esac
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

# spec: tests/policy-artifact-go-trimpath-test.sh -- require scan coverage on current native streams without changing the older unframed input convention.
if LC_ALL=C grep -Eq '^[[:space:]]*go-trimpath-scans-complete([[:space:]]|$)' "$facts";then
  LC_ALL=C awk -v go_trimpath_only=1 -f "$SELF/policy/artifact-fact-coverage.awk" "$facts" ||
    { echo 'conformance: complete Go build-info scan facts are required' >&2;exit 2; }
fi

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
cxx_fail=0
while read -r file path darches larches n loads syms; do
  p="$(dec "$path")"
  gf=""
  if [ -z "$(entry_deviation_reason cxxabi "$file" "$p")" ]; then
    [ -n "$repository" ] && [ -f "$SELF/conventions-grandfathered" ] \
      && for _gp in "$path" $(shipyard_standalone_entry_pkg_path "$file" "$p" 2>/dev/null | sed 's/ /%20/g'); do
           grep -qxF "cxxabi ${repository#*/} $_gp" "$SELF/conventions-grandfathered" && { gf="cxxabi ${repository#*/} $_gp"; break; }
         done
    if [ -z "$gf" ]; then cxx_fail=$((cxx_fail + 1)); [ "$cxx_fail" -le 20 ] || { status=1; continue; }; fi
  fi
  how="link the family's runtime (libcxx22), or declare '- cxxabi:$p: <reason>; exit: <how it goes away>' under INGREDIENTS.md's ## Conformance deviations"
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

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Kexts that load at boot" -- a
#       kext in Library/Extensions that loads other than as a dependency is listed through
#       stage_product.sh --boot-kext or declared '- kext-sig-exception:<id>: <reason>'; the facility lists
#       only kexts the pkg ships; and no script edits Apple's exclude list itself, which no deviation excuses.
while read -r kind file path id how; do
  [ "$kind" = kext ] || continue
  identity_finding kext-exception-exact measured
  [ "$how" = boot ] || continue
  case "$path" in Library/Extensions/*.kext) ;; *) continue ;; esac
  case "${path#Library/Extensions/}" in */*) continue ;; esac
  awk -v p="$file" -v i="$id" '$1 == "kext-exception" && $2 == p && $3 == i { f = 1 } END { exit !f }' "$facts" \
    || fail kext-sig-exception "$file installs $(dec "$path") ($id), which 10.9's kextd refuses unsigned unless its id is in OSKextSigExceptionList -- stage it with stage_product.sh --boot-kext $id, or declare '- kext-sig-exception:$id: <reason>' under INGREDIENTS.md's ## Conformance deviations" "$id"
done < "$facts"
awk '
  $1=="kext" {count[$2,$4]++; kind[$2,$4]=$5}
  $1=="kext-exception" {entries[$2,$3]++}
  END{
    for(key in entries) {
      split(key, fields, SUBSEP)
      print fields[1], fields[2], entries[key], count[key]+0, kind[key]
    }
  }
' "$facts" > "$tmp/kext-exceptions-unsorted" || exit 2
LC_ALL=C sort "$tmp/kext-exceptions-unsorted" > "$tmp/kext-exceptions" || exit 2
while read -r file id entries matches kind;do
  identity_finding kext-exception-exact measured
  case "$matches:$kind" in
    0:*) fail kext-sig-exception "$file lists $id in OSKextSigExceptionList but installs no kext with that CFBundleIdentifier -- the list carries exactly the kexts a product ships" "$id" ;;
    1:library) fail kext-exception-exact "$file lists the dependency-only kext $id in OSKextSigExceptionList" "$id" ;;
    1:boot) ;;
    *) fail kext-exception-exact "$file lists $id in OSKextSigExceptionList but more than one installed kext has that CFBundleIdentifier" "$id" ;;
  esac
  [ "$entries" = 1 ] || fail kext-exception-exact "$file lists $id twice or more in OSKextSigExceptionList" "$id"
done < "$tmp/kext-exceptions"
while read -r kind file script; do
  [ "$kind" = excludelist-script ] || continue
  echo "conformance: kext-exclude-list: $file's $script edits AppleKextExcludeList other than through stage_product.sh --boot-kext -- every other key of Apple's file is left alone, so declare the kext's id with --boot-kext and drop the hand-written edit" >&2
  identity_finding kext-no-bespoke-edit fail
  status=1
done < "$facts"

if [ -n "$identity_output" ];then
  # spec: tests/artifact-conformance-identity-test.sh -- expose identity findings only after all conformance checks finish.
  LC_ALL=C awk -v repository="$repository" -v measured_rules="$artifact_measurement_rules" '
    BEGIN {OFS="\t"; rule_count=split(measured_rules, rules); print "schema","shipyard-policy/v1"}
    FILENAME==ARGV[1] {
      if($1=="pkg") count["identifier"]++
      if($1=="bundle") count["bundle-id"]++
      if($1=="launchd") count["launchd-label"]++
      if($1=="standalone-checks") {
        count["standalone-shape"]++
        if($6!="not-applicable")count["standalone-requires"]++
        if($4!="not-applicable")count["standalone-text"]++
        if($5!="not-applicable")count["standalone-install-name"]++
      }
      if($1=="installs") count["install-path"]++
      if($1=="go-trimpath") count["go-trimpath"]++
      if($1=="kext-script") count["kext-no-bespoke-edit"]++
      if($1=="deviation" && $2~/^(sdk-pin|cxxabi)(:|$)/) count["compat-exception-scoped"]++
      if($1=="macho" && $4=="x86_64" && $5~/^(EXECUTE|DYLIB|BUNDLE)$/ && $6~/^10[.]9([.]0)*$/)
        mavericks[$2 SUBSEP $3]=1
      if($1=="macho-signature" && $4=="x86_64" && $5=="absent")
        unsigned_x86[$2 SUBSEP $3]=1
      if($1~/^(manifest|appcast)$/) count["feed"]++
      if($1=="manifest-origin" ||
          ($1=="installs" && index($3,"usr/local/mavergreen/.base/")!=1)) {
        if(!manifest_subject[$2]++) {
          count["manifest"]++;count["manifest-outside-complete"]++
        }
      }
      if($1=="manifest") {
        if(!manifest_present[$2]++)count["base"]++
        if(repository!="")count["repository"]++
      }
      next
    }
    $2=="measured" {count[$1]+=$3}
    $2=="fail" {failed[$1]+=$3}
    $2=="exempt-with-record" {exempt[$1]+=$3}
    $2=="unmeasured" {unmeasured[$1]+=$3}
    END {
      for(subject in unsigned_x86)if(subject in mavericks)count["x86-signature-optional"]++
      for(i=1;i<=rule_count;i++) {
        rule=rules[i]; n=count[rule]+0
        metadata=rule=="compat-floor" ? "deployment floor metadata" : "SDK metadata"
        partial=unmeasured[rule] ? "; " unmeasured[rule] " slices without usable " metadata : ""
        if(failed[rule])print "result",rule,"fail","dist",failed[rule] " identity violation(s) among " n " measured subjects" partial,"fix the named conformance findings"
        else if(exempt[rule])print "result",rule,"exempt-with-record","dist",exempt[rule] " documented identity deviation(s) among " n " measured subjects" partial,"see conformance findings"
        else if(n)print "result",rule,"pass","dist",n " measured subjects" partial,"-"
        else if(unmeasured[rule])print "result",rule,"not-applicable","dist",unmeasured[rule] " slices observed without usable " metadata,"-"
        else print "result",rule,"not-applicable","dist","no applicable subjects in the measured distribution","-"
      }
      print "end",rule_count
    }
  ' "$facts" "$tmp/identity-findings" > "$tmp/identity-results" || exit 2
  (set -C; cat "$tmp/identity-results" > "$identity_output") || exit 2
fi

if [ "$status" -eq 0 ];then
 if [ -n "$before_request" ];then echo "conformance: before-sign ok — $expected; deferred assets still require final conformance"
 else echo "conformance: ok — $expected";fi
fi
exit "$status"
