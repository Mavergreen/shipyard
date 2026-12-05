#!/bin/sh
# platform: host-agnostic
#   usage: assert_binary_compatible.sh <binary>...
#          assert_binary_compatible.sh --observations NEW_FILE BINARY
#          assert_binary_compatible.sh --subjects FRAME [--observations NEW_FILE]
#          Subject frames select per-artifact strict contexts; unused SDK/ObjC declarations fail after all checks.
#          The optional single-artifact measurement records completion and actual deviation use;
#          it preserves stdout and exits 0/1 for completed checks, 2 for output misuse, 4 if unmeasurable.
#          10.9 userland compat guard for one or more shipped Mach-O binaries. Per binary:
#          (1) no post-10.9 UNDEFINED import, (2) no post-10.9 ObjC selector sent, (3) the arches
#          present are exactly MAVERICKS_ALLOW_ARCHS, (4) every slice records its arch's
#          pinned minos and SDK (sdk-pins.sh). (1) and (2) read the x86_64 slice. A file whose bytes are
#          a pinned third-party binary (Sparkle) is exempt by content. A declared "- sdk-pin:<glob>:
#          <reason>" deviation whose glob matches the file's path AS GIVEN here excuses (4), and only
#          (4). Fail-closed if nothing measured, or if the deviations cannot be read.
#          (2) is a selector list unless the caller opts in with MAVERGREEN_OBJC_STRICT=1. Opted in, (2) is
#          the strict Objective-C analyzer (scripts/objc-compat.sh) run on the binary as shipped: every
#          send it finds unsupported or unresolved against the versioned reference set
#          (scripts/objc-reference-dir.sh) fails, with no selector list anywhere, and one it cannot measure is
#          cannot-measure. Each run measures afresh; no earlier report is an input. Opted in, a declared
#          "- objc-api:<glob>: evidence=<file>#<record id> <review reason>" deviation whose glob matches
#          the file's path RELATIVE TO MAVERGREEN_OBJC_ROOT hands that reviewed record (a plain file
#          inside MAVERICKS_DEVIATIONS_ROOT) to the analyzer, which excuses the one blocking finding the
#          record names exactly -- artifact, site, receiver, kind, selector, digests, basis, reviewer,
#          the declared reason and a retirement condition (Drydock's src/objc/main.m "objc-api scoped
#          deviations"); the finding stays in the report, and the guard says which deviation applied.
#          Exit 0 clean, 1 a check failed, 2 misuse (MAVERGREEN_OBJC_STRICT neither 1 nor unset, an
#          analyzer knob without it, a selector knob with it, evidence for more than one binary, a
#          source root without evidence, a binary outside MAVERGREEN_OBJC_ROOT), 4 cannot measure.
#          Knobs:
#            MAVERICKS_DEVIATIONS_ROOT         the repo whose INGREDIENTS.md declares the deviations
#                                               (default: the current directory;
#                                               mavericks_assert_binary_compatible passes
#                                               CMAKE_SOURCE_DIR).
#            MAVERICKS_ALLOW_ARCHS             the exact arch set each binary must contain (default
#                                               "x86_64"; a universal updater passes "x86_64 arm64").
#            MAVERICKS_POST_10_9_SYMBOLS       extra post-10.9 symbols (grep -E alternation) that
#                                               must not appear as undefined imports.
#            MAVERICKS_POST_10_9_SELECTORS     extra post-10.9 ObjC selectors (grep -E alternation)
#                                               to deny. Not opted in only.
#            MAVERICKS_ALLOW_SELECTORS         post-10.9 selectors the code guards with
#                                               -respondsToSelector:. Not opted in only.
#            MAVERGREEN_OBJC_STRICT             1: (2) is the strict analyzer. Unset or empty: the list.
#          Opted in only (each is misuse otherwise, never silently ignored):
#            MAVERGREEN_OBJC_ROOT               the shipped root the analyzer resolves each binary's
#                                               dependencies in, and names it relative to (default:
#                                               the binary's own directory). Every binary must be
#                                               inside it.
#            MAVERGREEN_OBJC_REFERENCES         the reference set (default: the pinned Drydock's,
#                                               scripts/objc-reference-dir.sh).
#            MAVERGREEN_OBJC_BUILD_EVIDENCE     build evidence (scripts/objc-build-evidence.sh, and for
#                                               schema 2 scripts/objc-resolve.sh),
#            MAVERGREEN_OBJC_PROVIDER_PREFIX    an Objective-C provider prefix, and
#            MAVERGREEN_OBJC_SOURCE_RECEIPT     the provider body's source receipt, each passed to the
#                                               analyzer as its --build-evidence, --provider-prefix
#                                               and --source-receipt. Build evidence is bound to one
#                                               artifact, so with it the guard takes one binary.
#            MAVERGREEN_OBJC_SOURCE_ROOT        where schema-2 build evidence's cited files are hashed:
#            MAVERGREEN_OBJC_CRATE_SOURCES      the prepared source tree, the crate sources (as
#            MAVERGREEN_OBJC_SDK_ROOT           NAME-VERSION/) and the SDK, each passed to the analyzer
#                                               as its --source-root, --crate-sources and --sdk-root.
#                                               Each needs MAVERGREEN_OBJC_BUILD_EVIDENCE.
#            MAVERGREEN_OBJC_LINK_MAP           the link map the build evidence names, passed to the
#                                               analyzer as its --link-map; needs
#                                               MAVERGREEN_OBJC_BUILD_EVIDENCE.
#            MAVERGREEN_OBJC_OBJECT_DIRS        colon-separated directories holding the archives the
#                                               link placed, each passed to the analyzer as an
#                                               --object-dir, in order; needs MAVERGREEN_OBJC_LINK_MAP.
#            MAVERGREEN_OBJC_DSYM               the artifact's dSYM, passed to the analyzer as its --dsym,
#                                               through which it resolves inlined sends.
#            MAVERGREEN_OBJC_ROOT_KIND          tree (default) or volume: MAVERGREEN_OBJC_ROOT is a
#                                               staged volume as installed at /, passed to the analyzer
#                                               as its --root-kind.
#            MAVERGREEN_OBJC_REPORT_DIR         keep each binary's report there, as
#                                               N.<basename>.objc-compat.json; one already there is
#                                               never replaced (the guard fails instead).
#            OBJC_COMPAT                       the analyzer command (default: sh objc-compat.sh beside
#                                               this script, the pinned Drydock's drydock-objc). An
#                                               analyzer that is missing, cannot be fetched or cannot
#                                               measure is fail-closed.
#          Shared:
#            MAVERICKS_REQUIRE_DEFINED_SYMBOLS symbols that MUST be DEFINED (a project's 10.9 shims).
#            LIPO, NM, STRINGS, OTOOL          the Mach-O readers (default: lipo, nm, otool and strings as
#                                               scripts/lib/mach-nm.sh resolves them, clang22's llvm-
#                                               tools off macOS; macho-slices.sh reads LIPO and OTOOL). A 10.9 build without Xcode's Command Line
#                                               Tools, whose lipo, nm, otool and strings are stubs,
#                                               names mavericks-clang-22's llvm-lipo, llvm-nm,
#                                               llvm-strings and llvm-otool, which give this guard
#                                               the same answers. A reader that fails is fail-closed.
#            MAVERICKS_ALLOW_GUARDED_WEAK      grep -E alternation of post-10.9 symbols permitted
#                                               ONLY when imported *weak*, for a runtime (e.g.
#                                               mavericks-swift) that weak-links a post-10.9 SPI and
#                                               NULL-checks it first (Swift's
#                                               SWIFT_RUNTIME_WEAK_CHECK). Default empty => strict:
#                                               ANY post-10.9 undefined fails, weak or not.
# platform: a newer-SDK cross-build will happily let you LINK a post-10.9 symbol that simply is not
#           present on a real Mavericks box; this catches it before it ships. A HARD post-10.9 import
#           always fails, allowlisted or not -- 10.9's dyld-239 aborts on a missing hard lazy symbol,
#           and also on a missing weak lazy symbol that is actually called, so the weak allowlist is
#           an assertion that the runtime guards the call with a NULL-check.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
case "${1-}" in --subjects)exec sh "$SELF/lib/compatibility-batch.sh" "$@";;esac
compat_observations=;compat_pending=
if [ "${1-}" = --observations ];then
 [ $# = 3 ] || { echo 'compat guard: --observations needs a new file and exactly one binary' >&2;exit 2; }
 compat_observations=$2;shift 2
 [ ! -e "$compat_observations" ] && [ ! -L "$compat_observations" ] || exit 2
 case "$compat_observations" in /*);;*)compat_observations=$PWD/$compat_observations;;esac
 compat_parent=$(CDPATH='' cd "$(dirname "$compat_observations")" && pwd -P) || exit 2
 compat_observations=$compat_parent/$(basename "$compat_observations")
 compat_root=$(CDPATH='' cd "${MAVERGREEN_OBJC_ROOT:-$(dirname "$1")}" && pwd -P) || exit 2
 case "$compat_observations/" in "$compat_root/"*)echo 'compat guard: observations must be outside the shipped root' >&2;exit 2;;esac
fi
. "$SELF/sdk-pins.sh"
. "$SELF/deviation-reason.sh"
. "$SELF/lib/mach-nm.sh"
# platform: the readers are resolved once, here, by shipyard_mach_tool: a set variable wins, else clang22's llvm- tool off macOS (a host nm
#           and ar cannot read Mach-O) and Apple's on macOS, so a guard run with nothing exported still reads the binary.
NM="$(shipyard_mach_tool nm)"; LIPO="$(shipyard_mach_tool lipo)"; OTOOL="$(shipyard_mach_tool otool)"; STRINGS="$(shipyard_mach_tool strings)"

shipyard_die() { echo "compat guard CANNOT MEASURE (fail-closed): $*" >&2; exit 4; }
# spec: a reader's stderr goes to $work/reader.err, quiet on success (nm warns about every empty archive
#       member) and replayed here when the reader fails, so the failure shows the reader's own error.
shipyard_reader_die() { echo "compat guard CANNOT MEASURE (fail-closed): $*" >&2; cat "$work/reader.err" >&2; exit 4; }
shipyard_misuse() { echo "compat guard: $*" >&2; exit 2; }

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Objective-C sends are measured, not
#       listed" -- the analyzer is opt-in until every family product has been measured; a knob that belongs to
#       the other mode fails rather than being silently ignored.
case "${MAVERGREEN_OBJC_STRICT:-}" in
  1) OBJC_STRICT=1 ;;
  '') OBJC_STRICT= ;;
  *) shipyard_misuse "MAVERGREEN_OBJC_STRICT is 1 or unset, not '$MAVERGREEN_OBJC_STRICT'" ;;
esac
if [ -n "$OBJC_STRICT" ]; then
  [ -z "${MAVERICKS_POST_10_9_SELECTORS:-}" ] || shipyard_misuse "MAVERICKS_POST_10_9_SELECTORS is retired under
  MAVERGREEN_OBJC_STRICT=1: the strict Objective-C analyzer finds any send the 10.9 floor cannot answer from the
  versioned reference set (reference/objc), without a list. Unset it; a later API the reference set does not
  catch is a reference gap to report, not a pattern to add."
  [ -z "${MAVERICKS_ALLOW_SELECTORS:-}" ] || shipyard_misuse "MAVERICKS_ALLOW_SELECTORS is retired under
  MAVERGREEN_OBJC_STRICT=1: a selector string is not proof that a call is guarded. Unset it, and give each send
  that the analyzer blocks but your code guards a reviewed, scoped exception: an INGREDIENTS.md \"- objc-api:<artifact
  path>: evidence=<file>#<record id> <review reason>\" deviation whose evidence record names that finding."
else
  for _k in MAVERGREEN_OBJC_ROOT MAVERGREEN_OBJC_REFERENCES MAVERGREEN_OBJC_BUILD_EVIDENCE MAVERGREEN_OBJC_PROVIDER_PREFIX \
            MAVERGREEN_OBJC_SOURCE_RECEIPT MAVERGREEN_OBJC_SOURCE_ROOT MAVERGREEN_OBJC_CRATE_SOURCES MAVERGREEN_OBJC_SDK_ROOT \
            MAVERGREEN_OBJC_ROOT_KIND MAVERGREEN_OBJC_LINK_MAP MAVERGREEN_OBJC_OBJECT_DIRS MAVERGREEN_OBJC_REPORT_DIR MAVERGREEN_OBJC_DSYM OBJC_COMPAT; do
    eval "_v=\${$_k:-}"
    [ -z "$_v" ] || shipyard_misuse "$_k needs MAVERGREEN_OBJC_STRICT=1: it is the strict Objective-C analyzer's"
  done
fi

# spec: scripts/policy/explain/compat-symbols.md -- retain the verified post-Mavericks libSystem additions.
POST_10_9='_clock_gettime|_clock_gettime_nsec_np|_os_unfair_lock_.*|_os_log.*|_getattrlistbulk'
if [ -n "${MAVERICKS_POST_10_9_SYMBOLS:-}" ]; then
  POST_10_9="$POST_10_9|$MAVERICKS_POST_10_9_SYMBOLS"
fi

REQUIRE_DEFINED="${MAVERICKS_REQUIRE_DEFINED_SYMBOLS:-}"
ALLOW_WEAK="${MAVERICKS_ALLOW_GUARDED_WEAK:-}"

# platform: post-10.9 Objective-C SELECTORS dispatch through objc_msgSend, so they are NOT undefined
#           symbols -- the import check above (nm) cannot see them. A 10.9 binary that SENDS one
#           (e.g. -[NSColor labelColor], 10.10+) links clean but no-ops/misbehaves on 10.9 (grey
#           buttons, wrong colors) -- the exact gap that let an SDK-12 Sparkle ship a grey "Install"
#           button. The selector name is a C string in __TEXT,__objc_methname; matched whole-line via
#           `strings -a`. See tests/compat_guard.bats.
POST_10_9_SEL='labelColor|secondaryLabelColor|tertiaryLabelColor|quaternaryLabelColor|controlAccentColor'
[ -n "${MAVERICKS_POST_10_9_SELECTORS:-}" ] && POST_10_9_SEL="$POST_10_9_SEL|$MAVERICKS_POST_10_9_SELECTORS"
ALLOW_SEL="${MAVERICKS_ALLOW_SELECTORS:-}"
ALLOW_ARCHS="$(printf '%s\n' ${MAVERICKS_ALLOW_ARCHS:-x86_64} | sort -u | xargs)"
OBJC_REFS="${MAVERGREEN_OBJC_REFERENCES:-}"
if [ -n "${MAVERGREEN_OBJC_BUILD_EVIDENCE:-}" ] && [ "$#" -ne 1 ]; then
  shipyard_misuse "MAVERGREEN_OBJC_BUILD_EVIDENCE is bound to one artifact: give exactly one binary, not $#"
fi
if [ -z "${MAVERGREEN_OBJC_BUILD_EVIDENCE:-}" ]; then
  for _k in MAVERGREEN_OBJC_SOURCE_ROOT MAVERGREEN_OBJC_CRATE_SOURCES MAVERGREEN_OBJC_SDK_ROOT; do
    eval "_v=\${$_k:-}"
    [ -z "$_v" ] || shipyard_misuse "$_k needs MAVERGREEN_OBJC_BUILD_EVIDENCE: it says where that evidence's cited files are"
  done
  [ -z "${MAVERGREEN_OBJC_LINK_MAP:-}" ] ||
    shipyard_misuse "MAVERGREEN_OBJC_LINK_MAP needs MAVERGREEN_OBJC_BUILD_EVIDENCE: it must be the map that evidence names"
fi
[ -z "${MAVERGREEN_OBJC_OBJECT_DIRS:-}" ] || [ -n "${MAVERGREEN_OBJC_LINK_MAP:-}" ] ||
  shipyard_misuse "MAVERGREEN_OBJC_OBJECT_DIRS needs MAVERGREEN_OBJC_LINK_MAP: the analyzer finds placed archives through the map"
case "${MAVERGREEN_OBJC_ROOT_KIND:-tree}" in
  tree|volume) ;;
  *) shipyard_misuse "MAVERGREEN_OBJC_ROOT_KIND is tree or volume, not '$MAVERGREEN_OBJC_ROOT_KIND'" ;;
esac
_tmp="${TMPDIR:-/tmp}"
work="$(mktemp -d "${_tmp%/}/compat-guard.XXXXXX")"
trap 'compat_exit=$?;rm -rf "$work";[ -z "$compat_pending" ] || rm -f "$compat_pending";exit "$compat_exit"' EXIT
compat_completed=0
: > "$work/compat-events"
# spec: tests/compat_guard.bats -- split the declared names without pathname expansion or pattern matching.
printf '%s\n' "$REQUIRE_DEFINED" | awk '{gsub(/[|]/, " ");for(i=1;i<=NF;i++)print $i}' > "$work/required-symbols" ||
  shipyard_die 'cannot read the required symbol names'

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the guard
#       honours the same sdk-pin:<glob> exemptions as the package-time rule, parsed by the same
#       deviations.sh and matched by the same shipyard_deviation_reason, so a file excused in the pkg is
#       excused at build time. Read before any binary: a malformed declaration fails every run, not
#       only the one that needed it.
devs_root="${MAVERICKS_DEVIATIONS_ROOT:-.}"
# platform: not a pipeline -- deviations.sh exits 1 on a malformed entry, and a pipeline would report
#           shipyard_deviation_facts' status instead, turning "this declaration is malformed" into "there
#           are no deviations".
_devs="$(sh "$SELF/deviations.sh" "$devs_root")" \
  || shipyard_die "$devs_root/INGREDIENTS.md declares a malformed conformance deviation (deviations.sh said why above)"
printf '%s\n' "$_devs" | shipyard_deviation_facts > "$work/devs"

# platform: nm -m lines look like "<addr|spaces> (undefined) [weak] external _sym (from libX)"; nm
#           -u loses the weak flag, so nm -m is parsed instead (the undefined NAME set is identical).
#           Stripping only a trailing " (from libX)" parenthetical, not also " (dynamically looked
#           up)", left $NF = "up)" for a dynamic_lookup undefined, and the hard import slipped past
#           the guard.
shipyard_undefs() {
  _nm_out="$("$NM" -m "$1" 2>"$work/reader.err")" || return 1
  printf '%s\n' "$_nm_out" | grep -F '(undefined)' | sed -E 's/ \([^)]*\)$//' \
    | awk '{ w = (/ weak /) ? "W" : "H"; print w, $NF }'
}

command -v shasum >/dev/null 2>&1 \
  || shipyard_die "no shasum on PATH, so no binary can be matched to a pinned third-party one (on Linux, shasum is perl's)"
# spec: tests/policy-compatibility-pattern-test.sh -- malformed extensions cannot erase the built-in denial set through a swallowed grep error.
shipyard_validate_pattern() {
 [ -n "$2" ] || return 0
 _pattern_status=0
 printf '\n' | grep -E -- "$2" > /dev/null 2>&1 || _pattern_status=$?
 case "$_pattern_status" in
  0|1)return 0;;
  2)shipyard_misuse "$1 is not a valid extended regular expression";;
  *)shipyard_die "cannot validate $1 with grep";;
 esac
}
shipyard_validate_pattern MAVERICKS_POST_10_9_SYMBOLS "${MAVERICKS_POST_10_9_SYMBOLS:-}"
shipyard_validate_pattern post-10.9-imports "($POST_10_9)"
shipyard_validate_pattern MAVERICKS_ALLOW_GUARDED_WEAK "$ALLOW_WEAK"
if [ -z "$OBJC_STRICT" ];then
 shipyard_validate_pattern MAVERICKS_POST_10_9_SELECTORS "${MAVERICKS_POST_10_9_SELECTORS:-}"
 shipyard_validate_pattern post-10.9-selectors "($POST_10_9_SEL)"
 shipyard_validate_pattern MAVERICKS_ALLOW_SELECTORS "$ALLOW_SEL"
fi
# spec: scripts/objc-compat.sh header -- strict mode on the binary as shipped (its x86_64 slice, fat or
#       not, so the evidence's artifact hash is the shipped file's), a fresh report each time. Sets
#       objc_rc; the analyzer's stderr, which names each blocking finding, is in $work/objc.err.
shipyard_objc() {  # $1 binary, $2 report
  _objc_report=$2
  # spec: scripts/objc-reference-dir.sh header -- the default reference set is the pinned Drydock's, resolved (and perhaps
  #       fetched) only when the analyzer first runs, after every misuse check and this binary's other checks; one that
  #       cannot be had is cannot-measure.
  if [ -z "$OBJC_REFS" ]; then
    OBJC_REFS="$(sh "$SELF/objc-reference-dir.sh" 2>"$work/objc.err")" || {
      OBJC_REFS=; echo "no Objective-C reference set (scripts/objc-reference-dir.sh)" >>"$work/objc.err"; objc_rc=4; return; }
  fi
  set -- --artifact "$1" --root "${MAVERGREEN_OBJC_ROOT:-$(dirname "$1")}" --references "$OBJC_REFS" \
    --report "$2" --mode strict
  [ -z "${MAVERGREEN_OBJC_BUILD_EVIDENCE:-}" ] || set -- "$@" --build-evidence "$MAVERGREEN_OBJC_BUILD_EVIDENCE"
  [ -z "${MAVERGREEN_OBJC_PROVIDER_PREFIX:-}" ] || set -- "$@" --provider-prefix "$MAVERGREEN_OBJC_PROVIDER_PREFIX"
  [ -z "${MAVERGREEN_OBJC_SOURCE_RECEIPT:-}" ] || set -- "$@" --source-receipt "$MAVERGREEN_OBJC_SOURCE_RECEIPT"
  [ -z "${MAVERGREEN_OBJC_SOURCE_ROOT:-}" ] || set -- "$@" --source-root "$MAVERGREEN_OBJC_SOURCE_ROOT"
  [ -z "${MAVERGREEN_OBJC_CRATE_SOURCES:-}" ] || set -- "$@" --crate-sources "$MAVERGREEN_OBJC_CRATE_SOURCES"
  [ -z "${MAVERGREEN_OBJC_SDK_ROOT:-}" ] || set -- "$@" --sdk-root "$MAVERGREEN_OBJC_SDK_ROOT"
  [ -z "${MAVERGREEN_OBJC_ROOT_KIND:-}" ] || set -- "$@" --root-kind "$MAVERGREEN_OBJC_ROOT_KIND"
  [ -z "${MAVERGREEN_OBJC_LINK_MAP:-}" ] || set -- "$@" --link-map "$MAVERGREEN_OBJC_LINK_MAP"
  [ -z "${MAVERGREEN_OBJC_DSYM:-}" ] || set -- "$@" --dsym "$MAVERGREEN_OBJC_DSYM"
  if [ -n "${MAVERGREEN_OBJC_OBJECT_DIRS:-}" ]; then
    _dirs=$MAVERGREEN_OBJC_OBJECT_DIRS
    while :; do
      set -- "$@" --object-dir "${_dirs%%:*}"
      [ "$_dirs" != "${_dirs#*:}" ] || break
      _dirs=${_dirs#*:}
    done
  fi
  [ ! -s "$work/exceptions" ] || set -- "$@" --exceptions "$work/exceptions"
  objc_rc=0
  if [ -n "${OBJC_COMPAT:-}" ]; then
    # platform: bash 3.2 as sh, under set -e, reports a command that does not exist as status 1 from
    #           inside a function -- a missing analyzer would read as a blocking verdict.
    [ -x "$OBJC_COMPAT" ] || { echo "OBJC_COMPAT $OBJC_COMPAT is not an executable" >"$work/objc.err"; objc_rc=4; return; }
    "$OBJC_COMPAT" "$@" >"$work/objc.err" 2>&1 || objc_rc=$?
  else sh "$SELF/objc-compat.sh" "$@" >"$work/objc.err" 2>&1 || objc_rc=$?; fi
  # spec: Drydock's src/objc/main.m header -- a verdict comes with its strict report: 0 only from a complete one, 1
  #       only with the blocking findings it names. Anything else is not a measurement.
  case "$objc_rc" in
    1) [ -f "$_objc_report" ] && grep '^objc-compat: blocking: ' "$work/objc.err" >/dev/null ||
         { echo "the analyzer exited 1 without a report naming a blocking finding" >>"$work/objc.err"; objc_rc=4; } ;;
  esac
  case "$objc_rc" in 0|1)
    if ! sh "$SELF/policy/objc-strict-report.sh" "$compat_artifact_digest" "$OBJC_REFS" "$_objc_report";then
      echo "the Objective-C analyzer has no complete strict report or its report does not bind the analyzed artifact and reference manifest" >> "$work/objc.err"
      objc_rc=4
      return
    fi
    if [ -n "${MAVERGREEN_OBJC_DSYM:-}" ] &&
       ! sh "$SELF/policy/objc-dsym-report.sh" "$MAVERGREEN_OBJC_DSYM" "$_objc_report";then
      echo "the Objective-C analyzer report does not record the supplied dSYM digest" >> "$work/objc.err"
      objc_rc=4
    fi ;;
  esac
}

# spec: scripts/assert_binary_compatible.sh header -- the objc-api deviations whose declared glob matches the
#       binary's path relative to the shipped root, through the common matcher, become the analyzer's
#       --exceptions list, "EVIDENCE<TAB>RECORD_ID<TAB>REVIEW_REASON" per line, EVIDENCE the physical path of a
#       plain file inside MAVERICKS_DEVIATIONS_ROOT. Any other evidence path is cannot-measure: an exception's
#       proof lives in the repo that declares it.
shipyard_objc_exceptions() {  # $1 binary
  : > "$work/exceptions"
  _oe_root="$(cd "${MAVERGREEN_OBJC_ROOT:-$(dirname "$1")}" 2>/dev/null && pwd -P)" || return 0
  _oe_bin="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
  case "$_oe_bin" in "$_oe_root"/*) _oe_rel="${_oe_bin#"$_oe_root"/}" ;; *) return 0 ;; esac
  _oe_devs="$(cd "$devs_root" && pwd -P)"
  _oe_tab="$(printf '\t')"
  shipyard_deviation_reasons "$work/devs" objc-api "$_oe_rel" > "$work/objc-api"
  while IFS= read -r _oe_line; do
    _oe_ref="${_oe_line%% *}"; _oe_ref="${_oe_ref#evidence=}"; _oe_why="${_oe_line#* }"
    _oe_path="${_oe_ref%#*}"; _oe_id="${_oe_ref##*#}"
    case "$_oe_path" in
      /*|..|../*|*/..|*/../*) shipyard_die "objc-api:$_oe_rel names evidence $_oe_path outside $devs_root" ;;
    esac
    case "$_oe_line" in *"$_oe_tab"*) shipyard_die "objc-api:$_oe_rel: a tab in the declaration" ;; esac
    _oe_file="$devs_root/$_oe_path"
    [ -f "$_oe_file" ] && [ ! -L "$_oe_file" ] \
      || shipyard_die "objc-api:$_oe_rel names evidence $_oe_path, which is not a plain file in $devs_root"
    _oe_dir="$(cd "$(dirname "$_oe_file")" && pwd -P)"
    case "$_oe_dir/" in "$_oe_devs"/*) ;; *) shipyard_die "objc-api:$_oe_rel names evidence $_oe_path, which resolves outside $devs_root" ;; esac
    printf '%s\t%s\t%s\n' "$_oe_dir/$(basename "$_oe_file")" "$_oe_id" "$_oe_why" >> "$work/exceptions"
  done < "$work/objc-api"
}

# spec: tests/policy-compatibility-observations-test.sh -- completion is acknowledged inside actual checks, including explicit exemptions and non-x86 subjects.
compat_record_complete() {
 [ -z "$compat_observations" ] || compat_completed=$((compat_completed+1))
 return 0
}
# spec: tests/policy-compatibility-batch-test.sh -- record only an actual SDK excusing event, using the existing matcher for the first applicable declaration.
compat_record_sdk() {
 [ -n "$compat_observations" ] || return 0
 compat_index=0
 while IFS= read -r compat_fact;do
  compat_index=$((compat_index+1));printf '%s\n' "$compat_fact" > "$work/compat-one"
  compat_reason=$(shipyard_deviation_reason "$work/compat-one" sdk-pin "$1")
  [ -n "$compat_reason" ] || continue
  printf 'event\tsdk-pin\t%s\n' "$compat_index" >> "$work/compat-events"
  return 0
 done < "$work/devs"
 shipyard_die 'actual SDK exception has no matching source declaration'
}
# spec: scripts/objc-compat.sh -- applied findings come from the real strict analyzer; source reasons and scope still use the existing native matcher.
compat_record_objc() {
 [ -n "$compat_observations" ] || return 0
 compat_objc_root=$(CDPATH='' cd "${MAVERGREEN_OBJC_ROOT:-$(dirname "$1")}" && pwd -P) || shipyard_die 'no shipped Objective-C root'
 compat_objc_binary=$(CDPATH='' cd "$(dirname "$1")" && pwd -P)/$(basename "$1")
 case "$compat_objc_binary" in "$compat_objc_root"/*)compat_objc_relative=${compat_objc_binary#"$compat_objc_root"/};;*)shipyard_die 'applied Objective-C finding is outside its shipped root';;esac
 compat_index=0
 while IFS= read -r compat_fact;do
  compat_index=$((compat_index+1));printf '%s\n' "$compat_fact" > "$work/compat-one"
  compat_reason=$(shipyard_deviation_reasons "$work/compat-one" objc-api "$compat_objc_relative")
  [ -n "$compat_reason" ] || continue
  compat_reference=${compat_reason%% *}
  [ "${compat_reference##*#}" = "$2" ] || continue
  printf 'event\tobjc-api\t%s\n' "$compat_index" >> "$work/compat-events"
 done < "$work/devs"
}
fail=0; checked=0; excused=0; measured=0
for b in "$@"; do
  [ -f "$b" ] || { echo "compat guard: MISSING $b" >&2; fail=1; continue; }
  checked=$((checked+1))
  compat_artifact_digest=$(shasum -a 256 "$b" | awk '{print $1}')
  if [ -n "$compat_observations" ];then
   [ "${#compat_artifact_digest}" = 64 ] || shipyard_die 'artifact digest is unavailable'
   case "$compat_artifact_digest" in *[!a-f0-9]*)shipyard_die 'invalid artifact digest';;esac
  fi
  if shipyard_sdk_exempt_sha256 "$compat_artifact_digest"; then
    echo "compat guard: $b is a pinned third-party binary (exempt by content)";compat_record_complete;continue
  fi
  rc=0; slices="$(sh "$SELF/macho-slices.sh" "$b")" || rc=$?
  [ "$rc" -ne 4 ] || shipyard_die "a Mach-O reader ($LIPO or $OTOOL) failed on $b (macho-slices.sh said which, above)"
  [ "$rc" -eq 0 ] || { echo "compat guard: $b is not a readable Mach-O" >&2; fail=1;compat_record_complete;continue; }

  archs="$(printf '%s\n' "$slices" | awk '{print $1}' | sort -u | xargs)"
  [ "$archs" = "$ALLOW_ARCHS" ] || { echo "compat guard: $b arches '$archs' != '$ALLOW_ARCHS'" >&2; fail=1; }
  sdk_bad=""
  while read -r _a _ft _mn _sd; do
    why="$(shipyard_sdk_rule "$_a" "$_ft" "$_mn" "$_sd")" || sdk_bad="${sdk_bad}compat guard: $b: $why
"
  done <<EOF
$slices
EOF
  if [ -n "$sdk_bad" ]; then
    excuse="$(shipyard_deviation_reason "$work/devs" sdk-pin "$b")"
    if [ -n "$excuse" ]; then
      echo "compat guard: $b is excused from sdk-pin: $excuse"; excused=$((excused+1));compat_record_sdk "$b"
    else
      printf '%s' "$sdk_bad" >&2; fail=1
    fi
  fi

  # platform: the post-10.9 import and selector checks concern what runs ON 10.9, which is only ever the
  #           x86_64 slice; thinned first, because nm -m and strings read every slice of a fat file.
  case " $archs " in *" x86_64 "*) ;; *)compat_record_complete;continue;;esac
  x="$b"
  if [ "$archs" != x86_64 ]; then
    x="$work/x86_64.$checked"
    "$LIPO" -thin x86_64 "$b" -output "$x" 2>"$work/reader.err" \
      || shipyard_reader_die "$LIPO -thin could not read the x86_64 slice of $b"
  fi

  U=$(shipyard_undefs "$x") || shipyard_reader_die "$NM -m could not read $b's symbols"
  hard_leak=$(printf '%s\n' "$U" | awk '$1=="H"{print $2}' | grep -xE "($POST_10_9)" || true)
  weak_leak=$(printf '%s\n' "$U" | awk '$1=="W"{print $2}' | grep -xE "($POST_10_9)" || true)
  if [ -n "$ALLOW_WEAK" ]; then
    weak_leak=$(printf '%s\n' "$weak_leak" | grep -vxE "($ALLOW_WEAK)" || true)
  fi
  leak=$(printf '%s\n%s\n' "$hard_leak" "$weak_leak" | grep -v '^$' || true)
  [ -z "$leak" ] || { echo "compat guard: post-10.9 undefined import(s) in $b:" >&2; printf '%s\n' "$leak" | sed 's/^/  /' >&2; fail=1; }

  if [ -n "$OBJC_STRICT" ]; then
    # platform: Objective-C selectors dispatch through objc_msgSend, so they are NOT undefined symbols -- the
    #           import check above cannot see them. A 10.9 binary that SENDS a later one (-[NSColor
    #           labelColor], -[NSWorkspace openURLs:...]) links clean and misbehaves or aborts on 10.9. The
    #           analyzer measures every send; the selector list below finds only the names it lists.
    if [ -n "${MAVERGREEN_OBJC_REPORT_DIR:-}" ]; then report="${MAVERGREEN_OBJC_REPORT_DIR%/}/$checked.$(basename "$b").objc-compat.json"
    else report="$work/objc.$checked.json"; fi
    shipyard_objc_exceptions "$b"
    shipyard_objc "$b" "$report"
    # spec: scripts/assert_binary_compatible.sh header -- every applied (or unused) objc-api deviation is said.
    case "$objc_rc" in 0|1)
      grep '^objc-compat: deviation: ' "$work/objc.err" | while IFS= read -r _l; do
        case "$_l" in 'objc-compat: deviation: '*' applies to '*)
          compat_applied=${_l#'objc-compat: deviation: '};compat_record_objc "$b" "${compat_applied%% *}";;esac
        echo "compat guard: $b: objc-api deviation ${_l#objc-compat: deviation: }"
      done ;;
    esac
    case "$objc_rc" in
      0) measured=$((measured+1)) ;;
      1) echo "compat guard: Objective-C send(s) in $b that 10.9 cannot answer (report: $report):" >&2
         sed -n 's/^objc-compat: blocking: /  /p' "$work/objc.err" >&2
         measured=$((measured+1)); fail=1 ;;
      2) cat "$work/objc.err" >&2
         shipyard_misuse "the Objective-C analyzer refused its arguments for $b (said why above; a binary not inside MAVERGREEN_OBJC_ROOT, or a report already in MAVERGREEN_OBJC_REPORT_DIR)" ;;
      *) cat "$work/objc.err" >&2
         shipyard_die "the Objective-C analyzer (${OBJC_COMPAT:-objc-compat.sh}) could not measure $b (exit $objc_rc, said why above)" ;;
    esac
  else
    _strings_out="$("$STRINGS" -a "$x" 2>"$work/reader.err")" || shipyard_reader_die "$STRINGS -a could not read $b"
    sel_leak=$(printf '%s\n' "$_strings_out" | grep -xE "($POST_10_9_SEL)" | sort -u || true)
    if [ -n "$ALLOW_SEL" ]; then
      sel_leak=$(printf '%s\n' "$sel_leak" | grep -vxE "($ALLOW_SEL)" || true)
    fi
    sel_leak=$(printf '%s\n' "$sel_leak" | grep -v '^$' || true)
    [ -z "$sel_leak" ] || { echo "compat guard: post-10.9 ObjC selector(s) sent in $b:" >&2; printf '%s\n' "$sel_leak" | sed 's/^/  /' >&2; fail=1; }
  fi

  if [ -s "$work/required-symbols" ]; then
    # platform: nm marks an undefined symbol's line with a leading 'U'/'u'; everything else counts
    #           as defined.
    "$NM" "$x" > "$work/nm.definitions" 2> "$work/reader.err" || shipyard_reader_die "$NM could not read $b's symbols"
    # spec: tests/compat_guard.bats -- a short-circuit match must not close a large symbol producer's pipe.
    awk '$0 !~ /^[[:space:]]*[Uu] / {print $NF}' "$work/nm.definitions" > "$work/defined-symbols" 2> "$work/reader.err" \
      || shipyard_reader_die "could not read defined symbols of $b"
    while IFS= read -r _req; do
      grep -Fxq -e "$_req" "$work/defined-symbols" \
        || { echo "compat guard: required symbol '$_req' not DEFINED in $b" >&2; fail=1; }
    done < "$work/required-symbols"
  fi
  compat_record_complete
done
[ "$checked" -gt 0 ] || shipyard_die "no binaries checked"
if [ "$fail" = 0 ]; then
  pinned="pinned minos and SDK per arch"
  [ "$excused" = 0 ] || pinned="$pinned, $excused excused from sdk-pin"
  if [ -n "$OBJC_STRICT" ]; then
    echo "compat guard: $checked binaries clean ($ALLOW_ARCHS, $pinned, no post-10.9 imports, Objective-C sends measured floor-answerable in $measured)"
  else
    echo "compat guard: $checked binaries clean ($ALLOW_ARCHS, $pinned, no post-10.9 imports)"
  fi
fi
if [ -n "$compat_observations" ];then
 [ "$compat_completed" = 1 ] || shipyard_die 'artifact measurement did not complete'
 shasum -a 256 < "$b" > "$work/compat-after" || shipyard_die 'cannot revalidate artifact bytes'
 read -r compat_after_digest compat_rest < "$work/compat-after" || shipyard_die 'cannot read artifact digest'
 [ "$compat_after_digest" = "$compat_artifact_digest" ] || shipyard_die 'artifact changed during measurement'
 shasum -a 256 < "$work/devs" > "$work/compat-declarations" || shipyard_die 'cannot bind source declarations'
 read -r compat_declarations_digest compat_rest < "$work/compat-declarations" || shipyard_die 'cannot read declaration digest'
 compat_mode=selectors;[ -z "$OBJC_STRICT" ] || compat_mode=strict
 compat_verdict=pass;[ "$fail" = 0 ] || compat_verdict=fail
 printf 'schema\tshipyard-compatibility-measurement/v1\nidentity\texecution-authority\tnone\nidentity\tartifact-sha256\t%s\nidentity\tdeclarations-sha256\t%s\nidentity\tobjc-mode\t%s\n' "$compat_artifact_digest" "$compat_declarations_digest" "$compat_mode" > "$work/compat-report"
 LC_ALL=C sort -u "$work/compat-events" > "$work/compat-sorted" || shipyard_die 'cannot account for exception use'
 cat "$work/compat-sorted" >> "$work/compat-report"
 printf 'observation\tartifact\t%s\t%s\t%s\t%s\n' "$compat_verdict" "$checked" "$excused" "$measured" >> "$work/compat-report"
 printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$work/compat-report")" >> "$work/compat-report"
 compat_pending=$(mktemp "$compat_observations.pending.XXXXXX") || exit 2
 cp "$work/compat-report" "$compat_pending" || exit 2
 ln "$compat_pending" "$compat_observations" || exit 2
 rm "$compat_pending";compat_pending=
fi
exit "$fail"
