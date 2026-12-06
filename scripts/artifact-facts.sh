#!/bin/sh
# platform: host-agnostic -- Mach-O payloads need LIPO, OTOOL and NM off macOS (macho-slices.sh, macho-cxxabi.sh)
#   usage: artifact-facts.sh <dist-dir> <version> [repo-root [--programs FILE | --standalone-note-output FILE]]
#          --programs reads source-declared raw Mach-O basenames, one per line.
#          --standalone-note-output writes the first measured standalone section to a new file.
#          Emits the fact stream check-artifact-conformance.sh consumes, by inspecting a built dist/
#          directory and the repo it came from. Deliberately thin: all judgement lives in the
#          checker, so this can be read in one sitting and the interesting logic stays testable
#          without fabricating .pkg files. Also emits a `macho` fact per Mach-O slice in every pkg
#          payload and shipped tarball, and the `cxxabi-defines` and `cxxabi-loads` facts of each, and a
#          `standalone` fact per <short>-<version>-macos-<arch>.tar.gz, from check-standalone-archive.sh
#          given --plist with the mavergreen.plist that SHORT's pkg in the dist installs, and --repo the
#          repo root, whose standalone-text and standalone-install-name deviations it honours; a
#          `pure-go` fact per arm64 slice an arm64-pure-go deviation covers, and a `go-trimpath` fact per
#          slice of every Go binary, from macho-pure-go.py; a
#          `standalone-text-unused` or `standalone-install-name-unused` fact names each entry that no
#          archive in the dist used; and a `standalone-flow` fact per archive,
#          archive-first when the repo root declares packaging/SHORT.standalone-bundled (the list
#          derive_pkg_tree.sh derives SHORT's pkg with), else pkg-first. kext-facts.sh adds each pkg's
#          kext, kext-exception, kext-script and excludelist-script facts.
# platform: runs at PACKAGE TIME, on any host that has the artifacts; stevedore reads the pkgs and plists.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact
#       conformance (checked at package time)" -- distinct in scope from the conventions gate, which
#       reads a repo in seconds and gates every PR.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"   # siblings live here (deviations.sh)
. "$SELF/lib/mach-nm.sh"; NM="$(shipyard_mach_nm)"
. "$SELF/deviation-reason.sh"
. "$SELF/registry-lookup.sh"
. "$SELF/lib/standalone-tree.sh"
. "$SELF/lib/requires.sh"
dist="${1:?artifact-facts: dist directory required}"
version="${2:?artifact-facts: version required}"
root="${3:-$(pwd)}"
PROGRAMS=
standalone_note_output=
if [ $# -gt 3 ];then
  [ $# = 5 ] && [ -n "$5" ] && [ ! -L "$5" ] || exit 2
  case "$4" in
    --programs) [ -f "$5" ] || exit 2; PROGRAMS=$5 ;;
    --standalone-note-output) [ ! -e "$5" ] || exit 2; standalone_note_output=$5 ;;
    *) exit 2 ;;
  esac
fi

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact
#       conformance", "A truncated fact stream fails" -- this producer runs upstream of a pipe with
#       no pipefail, so dying here does not fail the step, it TRUNCATES the stream, and every check
#       downstream is a "stay quiet with no records" check. A successful run therefore ends with
#       `end-of-facts`, catching truncation from ANY cause; `abort` carries the human-readable reason
#       across the pipe as a RECORD (so it survives) plus a line on stderr (for this script's own
#       log), so the operator reads WHY rather than only "the stream stopped".
abort() {  # $1 = why.
  printf 'abort %s\n' "$1"
  echo "artifact-facts: $1" >&2
  exit 1
}

printf 'expected %s\n' "$version"
[ -z "${GITHUB_REPOSITORY:-}" ] || printf 'repository %s\n' "$GITHUB_REPOSITORY"

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Install layout and
#       identity" -- what a pkg INSTALLS, read from its payload rather than from the recipe that built it:
#       every installed file or link (installs), every top-level bundle's CFBundleIdentifier (bundle),
#       every launchd job's Label (launchd). Paths are relative to "/" and carry spaces as %20, since
#       the stream is whitespace-delimited and "Application Support" is in nearly every product.
enc() { sed -e 's/%/%25/g' -e 's/ /%20/g'; }
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- one fact per
#       Mach-O slice of every shipped file, read by the ONE parser (macho-slices.sh). A file with an
#       unambiguous Mach-O magic that cannot be read aborts the stream rather than vanishing from it;
#       "cafebabe" (and its 64-bit-offset twin "cafebabf") is also a Java class file's magic and
#       "!<arch>" any ar archive's, so those are Mach-O only if lipo can read them.
cxxabi_tmp=""
sa_tmp="$(mktemp -d "${TMPDIR:-/tmp}/standalone-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
trap 'rm -rf "$sa_tmp" ${cxxabi_tmp:+"$cxxabi_tmp"}' EXIT
: > "$sa_tmp/programs"
if [ -n "$PROGRAMS" ];then
  LC_ALL=C tr -d '\000' < "$PROGRAMS" > "$sa_tmp/programs" || abort 'cannot read declared raw programs'
  cmp -s "$PROGRAMS" "$sa_tmp/programs" || abort 'declared raw program list contains NUL or changed'
  LC_ALL=C awk '$0!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || seen[$0]++ {bad=1} END{exit bad ? 2 : 0}' "$sa_tmp/programs" || abort 'invalid or duplicate declared raw program basename'
fi
: > "$sa_tmp/archives"
: > "$sa_tmp/used"
: > "$sa_tmp/nameused"
cxxabi_allowlist() {  # the allow-list, fetched at most once per run, into $cxxabi_tmp/allow as "<name> <visible|hidden>". Non-zero, the reason in _mf_why, when unavailable.
  [ ! -f "$cxxabi_tmp/allow" ] || return 0
  _al="$(sh "$SELF/cxxabi-allowlist.sh" 2>"$cxxabi_tmp/err")" || {
    _mf_why="cxxabi allow-list unavailable: $(sed -n 's/^cxxabi-allowlist: //p' "$cxxabi_tmp/err" | tail -1)"; return 1; }
  printf '%s\n' "$_al" | awk '$1 == "__ZTVN10__cxxabiv119__pointer_type_infoE" || $1 == "__ZTVN10__cxxabiv129__pointer_to_member_type_infoE" { $2 = "hidden" } 1' \
    > "$cxxabi_tmp/allow"
}
cxxabi_facts() {  # $1 = artifact, $2 = file, $3 = encoded path, $4 = volume, $5 = relative path, $6 = Mach-O slices.
  if [ -z "$cxxabi_tmp" ]; then
    cxxabi_tmp="$(mktemp -d "${TMPDIR:-/tmp}/cxxabi-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
    trap 'rm -rf "$sa_tmp" ${cxxabi_tmp:+"$cxxabi_tmp"}' EXIT
  fi
  command -v "$NM" >/dev/null 2>&1 \
    || { _mf_why="NM: $NM not found; set NM to a Mach-O nm such as clang22's llvm-nm"; return 1; }
  _cx_rpath=
  case "$1" in *.pkg) _cx_rpath=--first-rpath ;; esac
  _cx="$(sh "$SELF/macho-cxxabi.sh" ${_cx_rpath:+"$_cx_rpath"} "$2" 2>"$cxxabi_tmp/err")" || {
    _mf_why="cannot read the C++ runtime symbols of $1:$3 (macho-cxxabi.sh exit $?): $(sed -n 's/^macho-cxxabi: //p' "$cxxabi_tmp/err" | head -1 | sed 's/ could not read .*//')"; return 1; }
  case "$_cx" in
    *" defines "*)
      cxxabi_allowlist || return 1
      printf '%s\n' "$_cx" | awk -v art="$1" -v p="$3" '
        NR == FNR { a[$1] = $2; next }
        $2 == "defines" && !(($3 in a) && (a[$3] == "visible" || a[$3] == $4)) { print "cxxabi-defines", art, p, $1, $3, $4 }' \
        "$cxxabi_tmp/allow" - ;;
  esac
  printf '%s\n' "$_cx" | while read -r _ca _ck _cv; do
    [ "$_ck" = loads ] || continue
    _cx_selected=$_cv
    # spec: tests/artifact-facts-cxxabi-test.sh -- a pkg's actual adjacent private copy remains visible through a loader-relative command.
    case "$1:$_cv" in
      *.pkg:@loader_path/*libc++abi.1.dylib)
        if _cx_resolved=$(shipyard_standalone_resolve_link "$4" "$(dirname "./$5")/${_cv#@loader_path/}" volume) &&
           { [ "$_cx_resolved" = /usr/lib/libc++abi.dylib ] || [ -f "$4$_cx_resolved" ]; };then
          _cx_selected=$_cx_resolved
        fi;;
      *.pkg:@executable_path/libc++abi.1.dylib|*.pkg:@executable_path/*/libc++abi.1.dylib|*.pkg:@rpath/libc++abi.1.dylib)
        # spec: scripts/policy/explain/cxxabi-single.md -- resolve only against a measured main executable, not an unknown loader chain.
        printf '%s\n' "$6" | awk -v a="$_ca" '$1==a && $2=="EXECUTE" {found=1} END {exit !found}' || continue
        case "$_cv" in
          @executable_path/*) _cx_lookup="$(dirname "./$5")/${_cv#@executable_path/}" ;;
          @rpath/*)
            # spec: tests/artifact-facts-cxxabi-test.sh -- an earlier unmeasured run path can shadow a packaged candidate.
            _cx_first=$(printf '%s\n' "$_cx" | awk -v a="$_ca" '$1==a && $2=="first-rpath" {sub(/^[^ ]+ first-rpath /,"");print;exit}')
            case "$_cx_first" in
              @loader_path/*|@executable_path/*) _cx_lookup="$(dirname "./$5")/${_cx_first#*/}/${_cv#@rpath/}" ;;
              /*) _cx_lookup="$_cx_first/${_cv#@rpath/}" ;;
              *) continue ;;
            esac ;;
        esac
        _cx_resolved=$(shipyard_standalone_resolve_link "$4" "$_cx_lookup" volume) || continue
        [ -f "$4$_cx_resolved" ] && [ -r "$4$_cx_resolved" ] || continue
        _cx_target=$(sh "$SELF/macho-slices.sh" "$4$_cx_resolved" 2>/dev/null) || continue
        printf '%s\n' "$_cx_target" | awk -v a="$_ca" '$1==a && $2=="DYLIB" {found=1} END {exit !found}' || continue
        _cx_selected=$_cx_resolved ;;
    esac
    case "$_cx_selected" in
      /usr/lib/libc++abi.dylib|/usr/local/mavergreen/libcxx22/lib/libc++abi.1.dylib|@*/libc++abi.1.dylib) : ;;
      *) printf 'cxxabi-loads %s %s %s %s\n' "$1" "$3" "$_ca" "$(printf '%s' "$_cv" | enc)" ;;
    esac
  done
}
# spec: SKILL.md "Family conventions" check 37 -- an arm64 slice an '- arm64-pure-go:<glob>: <reason>'
#       covers is read by macho-pure-go.py, with no codesign, so the checker can prove it on any host.
pure_go_facts() {  # $1 = artifact name, $2 = file, $3 = its path (encoded), $4 = its macho-slices.sh lines. Non-zero, the reason in _mf_why, on abort.
  printf '%s\n' "$4" | grep -q '^arm64e\{0,1\} ' || return 0
  [ -s "$sa_tmp/devs" ] || return 0
  [ -n "$(shipyard_deviation_reason "$sa_tmp/devs" arm64-pure-go "$(printf '%s' "$3" | sed -e 's/%20/ /g' -e 's/%25/%/g')")" ] || return 0
  _pg="$(python3 "$SELF/macho-pure-go.py" "$2" 2>&1)" || { _mf_why="cannot read the arm64 slice of $1:$3 for arm64-pure-go (macho-pure-go.py): $(printf '%s' "$_pg" | head -1)"; return 1; }
  printf '%s\n' "$_pg" | while read -r _pa _prest; do printf 'pure-go %s %s %s %s\n' "$1" "$3" "$_pa" "$_prest"; done
}
# spec: SKILL.md "Artifact conformance" -- every Go binary of any arch records whether it was built
#       with -trimpath; grep spares python3 the Mach-O files that carry no Go build info at all.
go_trimpath_facts() {  # $1 = artifact name, $2 = file, $3 = its path (encoded). Non-zero, the reason in _mf_why, on abort.
  _gt_rc=0
  LC_ALL=C grep -q 'Go buildinf:' "$2" 2>/dev/null || _gt_rc=$?
  case "$_gt_rc" in
    0)
      _gt="$(python3 "$SELF/macho-pure-go.py" --go-trimpath "$2" 2>&1)" ||
        { _mf_why="cannot read the Go build info of $1:$3: $(printf '%s' "$_gt" | head -1)"; return 1; }
      if [ -n "$_gt" ]; then
        printf '%s\n' "$_gt" | LC_ALL=C SHIPYARD_NATIVE_ASSET="$1" SHIPYARD_NATIVE_PATH="$3" awk '
          BEGIN {asset=ENVIRON["SHIPYARD_NATIVE_ASSET"];path=ENVIRON["SHIPYARD_NATIVE_PATH"]}
          NF!=2 || $2!~/^(yes|no|unreadable)$/ {bad=1;next}
          {print "go-trimpath",asset,path,$1,$2;n++}
          END {if(bad)exit 1;print "go-trimpath-scan",asset,path,n+0}
        ' || return 1
        return 0
      fi;;
    1);;
    *) _mf_why="cannot scan $1:$3 for Go build info"; return 1;;
  esac
  printf 'go-trimpath-scan %s %s 0\n' "$1" "$3"
}
macho_facts() {  # $1 = artifact name, $2 = root dir or declared raw file, $3 = path prefix (encoded, may be empty). Non-zero on abort, the reason in _mf_why when known.
  # platform: the file list is captured to a temp file and the loop below reads it via "< $_ml",
  #           not piped in -- a `while` fed by a pipe is the LAST stage of that pipeline, which runs
  #           in a subshell on both dash and bash (no lastpipe by default), so a `return` inside it
  #           only exits the subshell and this function would silently keep going and return 0. A
  #           redirected-in loop has no such subshell, so `return` here really does abort the caller.
  _mf_why=""
  _ml="$(mktemp "${TMPDIR:-/tmp}/macho-facts-list.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  if [ -f "$2" ];then
    _mf_file=${2##*/}
    set -- "$1" "${2%/*}" "$3"
    printf '%s\n' "$_mf_file" > "$_ml"
  else ( cd "$2" && find . -type f ) | sed 's|^\./||' > "$_ml";fi
  while IFS= read -r _mf; do
    [ -r "$2/$_mf" ] || { echo "artifact-facts: cannot read $1:$_mf" >&2; rm -f "$_ml"; return 1; }
    _mg="$(head -c 4 "$2/$_mf" | od -An -tx1 | tr -d ' \n')"
    case "$_mg" in
      cffaedfe|cefaedfe|feedfacf|feedface) _strict=1 ;;
      cafebabe|cafebabf|213c6172) _strict=0 ;;
      *) continue ;;
    esac
    _rc=0; _sl="$(sh "$SELF/macho-slices.sh" --with-signature "$2/$_mf")" || _rc=$?
    # spec: scripts/macho-slices.sh -- exit 1 is "not Mach-O" (skipped for the ambiguous magics); exit 4 is a
    #       reader that is missing or failed, and any other status is unexpected: both abort, never vanish.
    if [ "$_rc" -ne 0 ]; then
      [ "$_strict" = 0 ] && [ "$_rc" -eq 1 ] && continue
      echo "artifact-facts: cannot read Mach-O $1:$_mf (macho-slices.sh exit $_rc)" >&2; rm -f "$_ml"; return 1
    fi
    _sha="$(shasum -a 256 "$2/$_mf" | awk '{print $1}')"
    _p="$3$(printf '%s' "$_mf" | enc)"
    printf '%s\n' "$_sl" | LC_ALL=C SHIPYARD_NATIVE_ASSET="$1" SHIPYARD_NATIVE_PATH="$_p" SHIPYARD_NATIVE_SHA="$_sha" awk '
      BEGIN {asset=ENVIRON["SHIPYARD_NATIVE_ASSET"];path=ENVIRON["SHIPYARD_NATIVE_PATH"];digest=ENVIRON["SHIPYARD_NATIVE_SHA"]}
      NF!=5 || $5!~/^(present|absent)$/ {bad=1;next}
      {print "macho",asset,path,$1,$2,$3,$4,digest}
      !seen[$1]++ {print "macho-signature",asset,path,$1,$5}
      END{exit bad ? 2 : 0}
    ' || { rm -f "$_ml"; return 1; }
    cxxabi_facts "$1" "$2/$_mf" "$_p" "$2" "$_mf" "$_sl" || { rm -f "$_ml"; return 1; }
    pure_go_facts "$1" "$2/$_mf" "$_p" "$_sl" || { rm -f "$_ml"; return 1; }
    go_trimpath_facts "$1" "$2/$_mf" "$_p" || { rm -f "$_ml"; return 1; }
  done < "$_ml"
  rm -f "$_ml"
}
# spec: tests/stage-pkg-from-archive-test.sh -- measure one declared matching archive against the package volume already extracted by the shared reader.
archive_recipe_fact() (
  _route_archive=$1; _route_pkg=$2; _route_version=$3; _route_derivation=$4
  _route_status=0
  rm -f "$sa_tmp/archive-recipe.tsv"
  sh "$SELF/policy/workflow/archive-recipe.sh" "$root" "$sa_tmp/archive-recipe.tsv" \
    > "$sa_tmp/archive-recipe.out" 2> "$sa_tmp/archive-recipe.err" || _route_status=$?
  case "$_route_status" in
    0)
      _route_expected=$(printf '%s\t%s\n' "$_route_archive" "$_route_pkg")
      _route_actual=$(LC_ALL=C awk -F '\t' -v version="$_route_version" '
        $1=="identity" && $2=="archive-pattern" {archive=$3}
        $1=="identity" && $2=="package-pattern" {package=$3}
        END {
          sub(/[{]version[}]/,version,archive)
          sub(/[{]version[}]/,version,package)
          printf "%s\t%s\n",archive,package
        }
      ' "$sa_tmp/archive-recipe.tsv") || exit 2
      if [ "$_route_expected" != "$_route_actual" ];then
        _route_status=1
        _route_reason=$(printf 'the source recipe selected different release artifacts' | enc)
      elif [ "$_route_derivation" -eq 1 ];then
        _route_status=1
        _route_reason=$(tail -1 "$sa_tmp/archive-primary.err" | enc)
      fi;;
    1) _route_reason=$(awk -F '\t' '$1=="result" {printf "%s",$5}' "$sa_tmp/archive-recipe.tsv");;
    *) exit 2;;
  esac
  case "$_route_status" in
    0) printf 'archive-primary %s pass %s -\n' "$_route_archive" "$_route_pkg";;
    1) printf 'archive-primary %s fail %s %s\n' "$_route_archive" "$_route_pkg" "$_route_reason";;
  esac
)
# spec: tests/stage-pkg-from-archive-test.sh -- require both the declared source route and paired observed bytes before reporting archive-primary.
archive_primary_facts() {
  _ap_pkg=$1
  _ap_short=$2
  _ap_volume=$3
  [ -f "$root/packaging/$_ap_short.standalone-bundled" ] || return 0
  _ap_archive=
  for _ap_arch in universal x86_64 arm64;do
    _ap_candidate=$dist/${_ap_pkg%.pkg}-macos-$_ap_arch.tar.gz
    [ -f "$_ap_candidate" ] && [ ! -L "$_ap_candidate" ] || continue
    [ -z "$_ap_archive" ] || return 0
    _ap_archive=$_ap_candidate
  done
  [ -n "$_ap_archive" ] || return 0
  _ap_identity=$(shipyard_standalone_top "${_ap_archive##*/}") || return 0
  [ "${_ap_identity##* }" = "$_ap_short" ] || return 0
  sh "$SELF/policy/git-read.sh" "$root" rev-parse --verify 'HEAD^{commit}' >/dev/null 2>&1 || return 0
  _ap_status=0
  STEVEDORE="$STEVEDORE" sh "$SELF/policy/archive-primary-measure.sh" "$root" "$_ap_archive" --volume "$_ap_volume" \
    > "$sa_tmp/archive-primary.out" 2> "$sa_tmp/archive-primary.err" || _ap_status=$?
  _ap_bundle=$(awk '$1=="bundled-requires" && $2~/^(pass|fail)$/ && NF==2 {if (++n==1) print $2} END {exit n>1}' \
    "$sa_tmp/archive-primary.out") || return 1
  case "$_ap_status" in
    0) printf 'standalone-derivation %s pass %s -\n' "${_ap_archive##*/}" "$_ap_pkg";;
    1) printf 'standalone-derivation %s fail %s %s\n' "${_ap_archive##*/}" "$_ap_pkg" "$(tail -1 "$sa_tmp/archive-primary.err" | enc)";;
    *) _pf_why="cannot measure the archive derivation of $_ap_pkg: $(tail -1 "$sa_tmp/archive-primary.err")";return 1;;
  esac
  case "$_ap_bundle" in
    pass) printf 'bundled-requires %s pass %s -\n' "${_ap_archive##*/}" "$_ap_pkg";;
    fail) printf 'bundled-requires %s fail %s %s\n' "${_ap_archive##*/}" "$_ap_pkg" "$(tail -1 "$sa_tmp/archive-primary.err" | enc)";;
    '') [ "$_ap_status" -ne 0 ] || return 1;;
  esac
  if [ -f "$root/packaging/build-pkg.sh" ];then
    _ap_version=${_ap_identity% *}
    _ap_version=${_ap_version#"$_ap_short-"}
    archive_recipe_fact "${_ap_archive##*/}" "$_ap_pkg" "$_ap_version" "$_ap_status" ||
      { _pf_why="cannot verify the archive-first release recipe for $_ap_pkg";return 1; }
  fi
}
# spec: tests/policy-artifact-adaptive-updater-test.sh -- the selected app executable serves both declared distribution hosts.
shipyard_adaptive_updater() (
  [ -n "$2" ] && [ "$3" -eq 1 ] || { echo 'expected one registered Shipyard Sparkle updater app';exit 1; }
  if ! LC_ALL=C awk '
    $1=="distribution" && $2=="host-architectures" {
      if (++n!=1 || NF!=3 || $3!~/^(x86_64,arm64|arm64,x86_64)$/)bad=1
    }
    END {exit bad || n!=1}
  ' "$4";then
    echo 'the Shipyard distribution must admit x86_64 and arm64';exit 1
  fi
  app=${2#/}
  expected=${app##*/};expected=${expected%.app}
  info="$app/Contents/Info.plist"
  executable="$app/Contents/MacOS/$expected"
  if ! shipyard_standalone_real_parents "$1" "$info" || [ ! -f "$1/$info" ] || [ -L "$1/$info" ];then
    echo 'the registered Shipyard updater Info.plist must be an installed regular file';exit 1
  fi
  feed=$("$STEVEDORE" plist get "$1/$info" SUFeedURL 2>/dev/null) || feed=
  [ -n "$feed" ] || { echo 'the registered Shipyard updater must be the packaged Sparkle app';exit 1; }
  # spec: scripts/policy/updater-agent-mode.sh -- the sentinel preserves trailing newlines in plist values.
  newline='
'
  executable_key=$("$STEVEDORE" plist get "$1/$info" CFBundleExecutable 2>/dev/null && printf '.') || executable_key=
  if [ "$executable_key" != "$expected$newline." ] || ! shipyard_standalone_real_parents "$1" "$executable" ||
     [ ! -f "$1/$executable" ] || [ -L "$1/$executable" ] || [ ! -x "$1/$executable" ];then
    echo 'CFBundleExecutable must select the installed registered Shipyard updater executable';exit 1
  fi
  encoded_executable=$(printf '%s' "$executable" | enc)
  if ! LC_ALL=C awk -v path="$encoded_executable" '
    $1=="macho" && $3==path {
      if ($5!="EXECUTE" || $4!~/^(x86_64|arm64)$/ || slice[$4]++)bad=1
    }
    END {exit bad || slice["x86_64"]!=1 || slice["arm64"]!=1}
  ' "$5";then
    echo 'the same Shipyard updater executable must have x86_64 and arm64 slices';exit 1
  fi
)
payload_facts() {  # $1 = pkg basename, $2 = its expanded tree, $3 = native distribution facts. Failure reason in _pf_why.
  _pf_why="";_pf_pkg=$1;_pf_expanded=$2;_pf_distribution=$3
  _root=$2.volume;_loc=
  sh "$SELF/pkg_read.sh" volume "$2" "$_root" --manifest-origins > "$sa_tmp/volume-origins" ||
    { _pf_why="cannot prepare the validated installed volume of $1";return 1; }
  LC_ALL=C awk -F '\t' -v package="$1" '
    function escape(s) {gsub(/%/,"%25",s);gsub(/ /,"%20",s);return s}
    NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-pkg-manifest-origins/v1")bad=1;next}
    done {bad=1;next}
    $1=="end" {if(NF!=2 || $2!~/^[0-9]+$/ || $2!=n)bad=1;done=1;next}
    $1=="origin" && NF==5 && $4~/^\// && $5~/^(file|symlink|dir)$/ {
      print "manifest-origin",package,escape($2),$3,escape($4),$5;n++;next
    }
    {bad=1}
    END{exit bad || !done ? 2 : 0}
  ' "$sa_tmp/volume-origins" > "$sa_tmp/manifest-origins" ||
    { _pf_why="cannot validate installed manifest origins for $1";return 1; }
  cat "$sa_tmp/manifest-origins" || return 1
  # spec: tests/set-install-floor-base-test.sh -- recheck multipart layout from the package's actual choices and validated installed manifest origin.
  if LC_ALL=C awk '$1=="component" && $2~/^dev[.]mavergreen[.].*[.]part-/ && $3=="version" {found=1} END{exit !found}' "$3";then
    _part_python=$(command -v python3 || command -v python) || { _pf_why='cannot read multipart Distribution without Python';return 1; }
    _part_status=0
    "$_part_python" "$SELF/policy/multipart-package-layout.py" "$2" "$sa_tmp/volume-origins" > "$sa_tmp/multipart.log" 2>&1 || _part_status=$?
    case "$_part_status" in
      0) printf 'multipart-package-layout %s pass -\n' "$1";;
      1) printf 'multipart-package-layout %s fail %s\n' "$1" "$(tail -1 "$sa_tmp/multipart.log" | enc)";;
      *) _pf_why="cannot measure multipart package $1: $(tail -1 "$sa_tmp/multipart.log")";return 1;;
    esac
  else
    printf 'multipart-package-layout %s not-applicable -\n' "$1"
  fi
  macho_facts "$1" "$_root" "$(printf '%s' "$_loc" | enc)" > "$sa_tmp/package-machos" || { _pf_why="$_mf_why"; return 1; }
  cat "$sa_tmp/package-machos" || return 1
  ( cd "$_root" && find . \( -type f -o -type l \) ) > "$sa_tmp/installed-paths" ||
    { _pf_why="cannot enumerate installed paths of $_pf_pkg";return 1; }
  LC_ALL=C awk -v pkg="$1" '
    {sub(/^\.\//,"");gsub(/%/,"%25");gsub(/ /,"%20");print "installs",pkg,$0}
  ' "$sa_tmp/installed-paths" || return 1
  ( cd "$_root" && find . -type d \( -name '*.app' -o -name '*.prefPane' -o -name '*.kext' -o -name '*.bundle' \
      -o -name '*.plugin' -o -name '*.framework' -o -name '*.appex' -o -name '*.xpc' -o -name '*.jdk' \) ) > "$sa_tmp/bundles" ||
    { _pf_why="cannot enumerate the bundles of $_pf_pkg";return 1; }
  LC_ALL=C awk '{ sub(/^\.\//, ""); n = split($0, c, "/"); nested = 0
             for (i = 1; i < n; i++) if (c[i] ~ /\.(app|prefPane|kext|bundle|plugin|framework|appex|xpc|jdk)$/) nested = 1
             if (!nested) print }' "$sa_tmp/bundles" > "$sa_tmp/top-level-bundles" ||
    { _pf_why="cannot classify the bundles of $_pf_pkg";return 1; }
  _pf_sparkle_count=0
  while IFS= read -r _bd; do
        _id=none; _feed=""
        for _ip in Contents/Info.plist Resources/Info.plist Info.plist; do
          [ -f "$_root/$_bd/$_ip" ] || continue
          _id="$("$STEVEDORE" plist get "$_root/$_bd/$_ip" CFBundleIdentifier 2>/dev/null || echo none)"
          _feed="$("$STEVEDORE" plist get "$_root/$_bd/$_ip" SUFeedURL 2>/dev/null || true)"; break
        done
        case "$_id" in *[[:space:]]*)_id=none;;esac
        printf 'bundle %s %s%s %s\n' "$1" "$(printf '%s' "$_loc" | enc)" "$(printf '%s' "$_bd" | enc)" "${_id:-none}"
        if [ -n "$_feed" ];then
          printf 'sparkle %s %s%s %s\n' "$1" "$(printf '%s' "$_loc" | enc)" \
            "$(printf '%s' "$_bd" | enc)" "$(printf '%s' "$_feed" | tr -s '[:space:]' '_')"
          _pf_sparkle_count=$((_pf_sparkle_count+1))
        fi
  done < "$sa_tmp/top-level-bundles"
  for _ld in Library/LaunchAgents Library/LaunchDaemons; do
    [ -z "$_loc" ] && [ -d "$_root/$_ld" ] || continue
    for _lp in "$_root/$_ld"/*.plist; do
      [ -f "$_lp" ] || continue
      _lab="$("$STEVEDORE" plist get "$_lp" Label 2>/dev/null || echo none)"
      case "$_lab" in *[[:space:]]*)_lab=none;;esac
      printf 'launchd %s %s/%s %s\n' "$1" "$_ld" "$(basename "$_lp" | enc)" "${_lab:-none}"
    done
  done
  set -- "$_pf_pkg" --root "$_root"
  for _pi in "$_pf_expanded/PackageInfo" "$_pf_expanded"/*/PackageInfo;do
    [ -f "$_pi" ] || continue
    set -- "$@" --component "${_pi%/PackageInfo}"
  done
  sh "$SELF/kext-facts.sh" "$@" || { _pf_why="kext-facts.sh cannot read $_pf_pkg";return 1; }
  set -- "$_pf_pkg" "$_pf_expanded" "$_pf_distribution"
  # spec: tests/policy-artifact-package-layout-test.sh -- the shared installed volume includes relocated manifests; preserve existing encoded fact fields.
  for _mf in "$_root"/usr/local/mavergreen/*/mavergreen.plist; do
    [ -f "$_mf" ] && [ ! -L "$_mf" ] || continue
    _mf_short="$(basename "$(dirname "$_mf")")"
    _dir="$(printf '%s' "$_mf_short" | enc)"
    cp "$_mf" "$sa_tmp/$_mf_short.$_pf_pkg.plist" || { _pf_why="cannot keep $_mf"; return 1; }
    if [ ! -f "$sa_tmp/$_mf_short.plist" ];then
      cp "$_mf" "$sa_tmp/$_mf_short.plist" || { _pf_why="cannot keep $_mf"; return 1; }
    elif ! cmp -s "$_mf" "$sa_tmp/$_mf_short.plist";then
      : > "$sa_tmp/$_mf_short.ambiguous" || return 1
    fi
    _mp="$("$STEVEDORE" plist get "$_mf" product 2>/dev/null)" || _mp=""
    _mi="$("$STEVEDORE" plist get "$_mf" identifier 2>/dev/null)" || _mi=""
    _reg=""; _repo=""; _dv=""; _updater_path=""; _updater_agent=""
    for _q in identifier repo updater-bundle-id agent-label updater-app feed; do
      _rc=0; registry_lookup "$_q" "$_mp" || _rc=$?
      [ "$_rc" -ne 1 ] || break
      [ "$_rc" -eq 0 ] || { _pf_why="cannot look up $_mp in shipyard's registry: $(printf '%s' "$REG_WHY" | tr '\n' ' ')"; return 1; }
      case "$_q" in
        identifier) _reg="$REG_V" ;;
        repo) _repo="$REG_V" ;;
        agent-label) _updater_agent="Library/LaunchAgents/$REG_V.plist";_dv="$_dv $REG_V";;
        updater-app) _updater_path="$REG_V";_dv="$_dv $(printf '%s' "$REG_V" | enc)" ;;
        *) _dv="$_dv $REG_V" ;;
      esac
    done
    _dv="${_dv# }"
    _ml="$("$STEVEDORE" plist get "$_mf" line 2>/dev/null)" || _ml=""
    _ma="$("$STEVEDORE" plist get "$_mf" appcast 2>/dev/null)" || _ma=""
    _mp="$(printf '%s' "${_mp:-none}" | tr -s '[:space:]' '_')"
    printf 'manifest %s %s %s %s\n' "$1" "$_mp" "$(printf '%s' "${_mi:-none}" | tr -s '[:space:]' '_')" "$_dir"
    printf 'registered %s %s %s\n' "$_mp" "$(printf '%s' "${_reg:-none}" | tr -s '[:space:]' '_')" "${_repo:-none}"
    archive_primary_facts "$1" "$_mf_short" "$_root" || return 1
    # spec: tests/policy-required-symbol-purpose-test.sh -- the native Go manifest selects both installed compiler entry points and their own archive.
    if [ "$_mp" = go127 ];then
      _go_objdump=$(command -v "${OBJDUMP-$(shipyard_mach_tool objdump)}") || {
        _pf_why='cannot find the pinned llvm-objdump for the native Go package';return 1;
      }
      _go_nm=$(command -v "$NM") && _go_ar=$(command -v "${AR-$(shipyard_mach_tool ar)}") || {
        _pf_why='cannot find the pinned Mach-O symbol and archive readers';return 1;
      }
      _go_status=0
      sh "$SELF/policy/go-required-symbol-purpose.sh" "$_go_objdump" "$_go_nm" "$_go_ar" "$_root" > "$sa_tmp/go-purpose" 2>&1 || _go_status=$?
      case "$_go_status" in
        0) printf 'required-symbol-purpose %s pass -\n' "$1";;
        1) printf 'required-symbol-purpose %s fail %s\n' "$1" "$(awk '$2!="pass"{print;exit}' "$sa_tmp/go-purpose" | enc)";;
        *) _pf_why="cannot measure Go's required symbol from $1: $(tail -1 "$sa_tmp/go-purpose")";return 1;;
      esac
    fi
    # spec: tests/policy-artifact-preset-source-test.sh -- a real installed Porthole preset selects the caller check even if its workflow was removed.
    for _preset in "$(dirname "$_mf")/share/porthole/presets/"*.conf;do
      [ -e "$_preset" ] || [ -L "$_preset" ] || continue
      _preset_path="$(printf '%s' "${_preset#"$_root/"}" | enc)"
      _preset_status=0
      sh "$SELF/check-preset-icon-source.sh" "$root" "${_preset##*/}" "$_preset" > "$sa_tmp/preset-source.log" 2>&1 || _preset_status=$?
      if [ "$_preset_status" = 0 ];then
        sh "$SELF/policy/packed-preset-artwork.sh" "$_root" "$_mf_short" "$root/${_preset##*/}" "$sa_tmp/devs" \
          > "$sa_tmp/preset-source.log" 2>&1 || _preset_status=$?
      fi
      case "$_preset_status" in
        0) printf 'preset-icon-source %s %s pass -\n' "$1" "$_preset_path";;
        1) printf 'preset-icon-source %s %s fail %s\n' "$1" "$_preset_path" "$(tail -1 "$sa_tmp/preset-source.log" | enc)";;
        *) _pf_why="cannot measure the shipped preset $_preset_path: $(tail -1 "$sa_tmp/preset-source.log")";return 1;;
      esac
    done
    printf 'manifest-line %s %s\n' "$1" "$(printf '%s' "${_ml:-none}" | tr -s '[:space:]' '_')"
    printf 'manifest-appcast %s %s\n' "$1" "$(printf '%s' "${_ma:-none}" | tr -s '[:space:]' '_')"
    [ -z "$_dv" ] || printf 'derived %s %s\n' "$_mp" "$_dv"
    if [ "$_mp" = shipyard ];then
      if _adaptive_reason=$(shipyard_adaptive_updater "$_root" "$_updater_path" "$_pf_sparkle_count" "$3" "$sa_tmp/package-machos");then
        printf 'shipyard-updater-adaptive %s pass -\n' "$1"
      else
        printf 'shipyard-updater-adaptive %s fail %s\n' "$1" "$(printf '%s' "$_adaptive_reason" | enc)"
      fi
    fi
    # spec: tests/policy-artifact-updater-agent-test.sh -- only the registered updater's installed LaunchAgent supplies the scheduled mode fact.
    if [ -n "$_updater_path" ] && [ -n "$_updater_agent" ] && { [ -e "$_root/$_updater_agent" ] || [ -L "$_root/$_updater_agent" ]; };then
      _updater_status=0
      STEVEDORE="$STEVEDORE" sh "$SELF/policy/updater-agent-mode.sh" "$_root" "$_updater_agent" "$_updater_path" \
        > "$sa_tmp/updater-agent-mode.log" 2>&1 || _updater_status=$?
      case "$_updater_status" in
        0) printf 'updater-agent-mode %s %s pass -\n' "$1" "$_updater_agent";;
        1) printf 'updater-agent-mode %s %s fail %s\n' "$1" "$_updater_agent" "$(tail -1 "$sa_tmp/updater-agent-mode.log" | enc)";;
        *) _pf_why="cannot measure $_updater_agent: $(tail -1 "$sa_tmp/updater-agent-mode.log")";return 1;;
      esac
    fi
    _k=0
    while _o="$("$STEVEDORE" plist get "$_mf" "outside:$_k" 2>/dev/null)"; do
      printf 'manifest-outside %s %s\n' "$1" "$(printf '%s' "$_o" | tr '\n' ' ' | enc)"; _k=$((_k + 1))
    done
    _k=0
    while _g="$("$STEVEDORE" plist get "$_mf" "generated:$_k" 2>/dev/null)"; do
      printf 'manifest-generated %s %s\n' "$1" "$(printf '%s' "$_g" | tr '\n' ' ' | enc)"; _k=$((_k + 1))
    done
    _k=0
    while _h="$("$STEVEDORE" plist get "$_mf" "requires-on-host:$_k" 2>/dev/null)"; do
      _ha="${_h%%:*}"; _hs="${_h#*:}"; _hr=none
      _rc=0; registry_lookup repo "${_hs%%>=*}" || _rc=$?
      [ "$_rc" -ne 0 ] || _hr="$REG_V"
      printf 'manifest-requires-on-host %s %s %s %s\n' "$1" "$(printf '%s' "$_ha" | enc)" "$(printf '%s' "$_hs" | enc)" "$_hr"; _k=$((_k + 1))
    done
    _k=0
    while _h="$("$STEVEDORE" plist get "$_mf" "slim-host:$_k" 2>/dev/null)"; do
      printf 'manifest-slim-host %s %s\n' "$1" "$(printf '%s' "$_h" | tr '\n' ' ' | enc)"; _k=$((_k + 1))
    done
    # spec: tests/policy-artifact-fat-host-test.sh -- classify host paths from the same verified slices, independent of the universal file header width.
    _fh="$(LC_ALL=C awk -v root="usr/local/mavergreen/$_dir/" '
      $1=="macho" && (index($3,root "bin/")==1 || index($3,root "libexec/")==1) {
        if(!seen[$3,$4]++)slices[$3]++
        if($4~/^(x86_64h?|arm64e?)$/)host[$3]=1
      }
      END {for(path in host)if(slices[path]>1){print "yes";exit};print "no"}
    ' "$sa_tmp/package-machos")" || return 1
    printf 'manifest-fat-host %s %s\n' "$1" "$_fh"
  done
  return 0
}

# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Conformance
#       deviations" -- declared under "## Conformance deviations" as "- <check>[:<glob>]: <reason>";
#       a deviation IS a product fact, so it belongs with the other product facts, not a file of its
#       own that could disagree with them. ONE parser reads them -- deviations.sh -- because the
#       conventions gate honours the same declarations, and two regexes for one grammar drift apart
#       silently.
if [ -f "$root/INGREDIENTS.md" ]; then
  # platform: not a pipeline -- deviations.sh exits 1 on an entry with no reason, and a pipeline
  #           reports the `while`'s status instead, turning "this declaration is malformed" into
  #           "there are no deviations".
  _devs="$(sh "$SELF/deviations.sh" "$root")" || abort "cannot read conformance deviations in $root/INGREDIENTS.md"
  printf '%s\n' "$_devs" | shipyard_deviation_facts > "$sa_tmp/devs"
  cat "$sa_tmp/devs"
fi
TAB="$(printf '\t')"
_vers="$(sh "$SELF/versioning.sh" --root "$root" 2>"$sa_tmp/verr")" || abort "INGREDIENTS.md's ## Versioning is malformed: $(head -1 "$sa_tmp/verr")"
printf '%s\n' "$_vers" | while IFS="$TAB" read -r _vs _vsch _; do
  [ -z "$_vs" ] || printf 'versioning %s %s\n' "$_vs" "$_vsch"
done

for f in "$dist"/*; do
  [ -f "$f" ] || continue
  b="${f##*/}"
  printf 'asset %s %s\n' "$b" "$(wc -c < "$f" | tr -d ' ')"

  case "$b" in
    *.pkg)
      # platform: stevedore expand is how to read what the .pkg actually declares; a filename is a
      #           claim, not a fact.
      [ -n "${stevedore_checked:-}" ] || { STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")" && stevedore_checked=1; } || abort "cannot fetch stevedore to read $b"
      x="$(mktemp -d "${TMPDIR:-/tmp}/artifact-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
      if "$STEVEDORE" expand "$f" "$x/x" >/dev/null 2>&1; then
        : > "$x/distribution-facts"
        if [ -f "$x/x/Distribution" ]; then
          # platform: a product archive: version, floor and identity all live in Distribution. The
          #           version and identity are the product's, not those of the dev.mavergreen.base
          #           component set_install_floor.sh lists ahead of it; its choice ids are the pkg
          #           identifiers, in install order.
          nb="$(sed -n '/<pkg-ref[^>]*version=/p' "$x/x/Distribution" | grep -v 'id="dev\.mavergreen\.base"' || true)"
          ver="$(printf '%s\n' "$nb" | sed -n 's/.*<pkg-ref[^>]*version="\([^"]*\)".*/\1/p' | head -1)"
          sh "$SELF/pkg_read.sh" facts "$x/x" > "$x/distribution-facts" || { rm -rf "$x"; abort "cannot read the Distribution minimum of $b"; }
          floor="$(LC_ALL=C awk '
            $1=="distribution" && $2=="os-version-min" {
              count++; minimum=$3
              if (NF!=3 || minimum!~/^[0-9]+[.][0-9]+([.][0-9]+)?$/) invalid=1
            }
            END { if (!count) print "missing"; else if (invalid || count!=1) print "invalid"; else print minimum }
          ' "$x/distribution-facts")" || { rm -rf "$x"; abort "cannot classify the Distribution minimum of $b"; }
          ident="$(printf '%s\n' "$nb" | sed -n 's/.*<pkg-ref[^>]*id="\([^"]*\)".*/\1/p' | head -1)"
          comps="$(sed -n 's/.*<line choice="\([^"]*\)".*/\1/p' "$x/x/Distribution" | grep -v '^default$' || true)"
        else
          # platform: a component package: PackageInfo carries version and identity, and there is NO
          #           floor to read -- that is structural, not a defect (the checker requires an
          #           appcast to declare the minimum instead). Restricted to <pkg-info> and anchored
          #           on a SPACE before the attribute name, or two real artifacts mis-parse: line 1's
          #           <?xml version="1.0"?> would match first without the element restriction, and
          #           generator-version="InstallCmds-864.1 (25E246)" (embedded space) would shift
          #           every later field without the space anchor.
          ver="$(sed -n '/<pkg-info/ s/.*[[:space:]]version="\([^"]*\)".*/\1/p' "$x/x/PackageInfo" 2>/dev/null | head -1)"
          ident="$(sed -n '/<pkg-info/ s/.*[[:space:]]identifier="\([^"]*\)".*/\1/p' "$x/x/PackageInfo" 2>/dev/null | head -1)"
          floor=""
          comps="$ident"
          case "$ident" in dev.mavergreen.*.part-*)
            sh "$SELF/pkg_read.sh" facts "$x/x" > "$x/distribution-facts" || { rm -rf "$x"; abort "cannot identify component of $b"; };;
          esac
        fi
        # spec: tests/artifact-conformance-test.sh -- the fact stream is whitespace-delimited, so a
        #       value containing a space would silently shift the fields after it; collapsed to
        #       underscores instead, so a shifted record can't fail the WRONG check invisibly.
        printf 'pkg %s %s %s %s\n' "$b" \
          "$(printf '%s' "${ver:-unknown}" | tr -s '[:space:]' '_')" \
          "$(printf '%s' "${floor:-none}" | tr -s '[:space:]' '_')" \
          "$(printf '%s' "${ident:-none}" | tr -s '[:space:]' '_')"
        printf '%s\n' "$comps" | while IFS= read -r c; do
          [ -z "$c" ] || printf 'component %s %s\n' "$b" "$(printf '%s' "$c" | tr -s '[:space:]' '_')"
        done
        payload_facts "$b" "$x/x" "$x/distribution-facts" || { rm -rf "$x"; abort "${_pf_why:-cannot read the payload of $b}"; }
      else
        printf 'pkg %s unreadable none none\n' "$b"
      fi
      rm -rf "$x"
      ;;
    *.tar.gz|*.tgz|*.tar.xz|*.tar.bz2)
      case "$b" in
        *-macos-universal.tar.gz|*-macos-x86_64.tar.gz|*-macos-arm64.tar.gz) printf '%s\n' "$f" >> "$sa_tmp/archives" ;;
      esac
      x="$(mktemp -d "${TMPDIR:-/tmp}/artifact-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
      tar -xf "$f" -C "$x" 2>/dev/null || { rm -rf "$x"; abort "cannot extract $b"; }
      macho_facts "$b" "$x" "" || { rm -rf "$x"; abort "${_mf_why:-cannot read a Mach-O in $b}"; }
      rm -rf "$x"
      ;;
    RELEASE_NOTES.md)
      # spec: tests/artifact-conformance-test.sh -- the digest is of the RENDERED body, not the
      #       markdown: what the appcast carries is the HTML fragment, and gen_appcast.sh
      #       --render-notes is the same renderer that builds it, so the two sides of the comparison
      #       cannot drift the way two independent parsers would. Captured rather than piped straight
      #       into shasum: `render-notes | shasum` would let a renderer failure print nothing on
      #       stdout without tripping set -eu, and silently digest to sha256-of-empty.
      render="$(sh "$(dirname "$0")/gen_appcast.sh" --render-notes "$f")" \
        || abort "gen_appcast.sh --render-notes failed for $b"
      [ -n "$render" ] \
        || abort "gen_appcast.sh --render-notes produced no output for $b"
      printf 'notes-render %s %s\n' "$b" "$(printf '%s\n' "$render" | shasum -a 256 | cut -d' ' -f1)"
      # spec: tests/policy-artifact-before-sign-test.sh -- measure the delivered Markdown section independently of its rendered appcast body.
      notes_section="$(LC_ALL=C awk '
        {sub(/\r$/, "")}
        /^[ \t]*[`][`][`]/ || /^[ \t]*~~~/ {fenced=!fenced; if(in_section) in_section=0; next}
        !fenced && /^### Standalone archive[ \t]*$/ {section_count++; in_section=1}
        in_section && !/^### Standalone archive[ \t]*$/ && (/^##*[ \t]/ || /^---[ \t]*$/) {in_section=0}
        in_section {body=body $0 "\n"}
        END {
          if(section_count>1) print "duplicate"
          else if(!section_count) print "none"
          else printf "%s", body
        }
      ' "$f")" || abort "cannot read the standalone section of $b"
      case "$notes_section" in
        none|duplicate) notes_section_digest=$notes_section ;;
        *) notes_section_digest="$(printf '%s\n' "$notes_section" | shasum -a 256 | cut -d' ' -f1)"
           [ "${#notes_section_digest}" -eq 64 ] || abort "cannot hash the standalone section of $b" ;;
      esac
      printf 'notes-standalone %s %s\n' "$b" "$notes_section_digest"
      notes_archive="$(printf '%s\n' "$notes_section" | LC_ALL=C awk -F '[`]' '
        NR==2 && $1=="- " && $2~/^[A-Za-z0-9][A-Za-z0-9._+-]*[.]tar[.]gz$/ {print $2}
      ')"
      notes_requirements="$(printf '%s\n' "$notes_section" | LC_ALL=C awk '
        /^- It requires / {line=$0; count++}
        END { if(count>1) print "invalid"; else print line }
      ')"
      case "$notes_requirements" in
        '') notes_requirements_digest=none ;;
        invalid) notes_requirements_digest=invalid ;;
        *) notes_requirements_digest="$(printf '%s\n' "$notes_requirements" | shasum -a 256 | cut -d' ' -f1)"
           [ "${#notes_requirements_digest}" -eq 64 ] || abort "cannot hash the requirements in $b" ;;
      esac
      printf 'notes-standalone-requires %s %s %s\n' "$b" "${notes_archive:--}" "$notes_requirements_digest"
      # spec: tests/artifact-conformance-test.sh -- observe the final footer, preserving malformed assertions as invalid evidence.
      notes_floor=$(LC_ALL=C awk '
        {sub(/\r$/, "")}
        /^---[ \t]*$/ {footer=1;claims=0;floor="";next}
        footer && /^Requires Mac OS X / {
          claims++; floor=$0
          sub(/^Requires Mac OS X /, "", floor); sub(/ or later[.]$/, "", floor)
          if($0 !~ /^Requires Mac OS X [0-9]+[.][0-9]+([.][0-9]+)? or later[.]$/) floor="invalid"
        }
        END {if(claims>1)print "invalid";else if(claims==1)print floor}
      ' "$f") || abort "cannot read the note footer in $b"
      [ -z "$notes_floor" ] || printf 'notes-floor %s %s\n' "$b" "$notes_floor"
      ;;
    build-info*)
      # spec: SKILL.md "Artifact conformance", "Record what a variant was built FROM" -- one fact
      #       per key so the checker can compare a single key across variants without parsing files
      #       itself.
      LC_ALL=C awk -v file="$b" '
        {
          separator=index($0,"=");key=substr($0,1,separator-1);value=substr($0,separator+1)
          if(key!~/^[a-z][a-z0-9_]*$/ || value=="" || value~/[[:space:]]/ || seen[key]++)bad=1
          else print "build-info",file,key,value
        }
        END{exit (bad || !NR) ? 2 : 0}
      ' "$f" || abort "invalid build-info record $b"
      ;;
    *.xml)
      # spec: tests/policy-artifact-appcast-xml-test.sh -- the human version, floor, length and notes belong to the same real enclosure item.
      sh "$SELF/policy/sparkle-appcast-read.sh" --artifact "$f" > "$sa_tmp/appcast-fields" || abort "cannot read appcast $b"
      IFS=' ' read -r url len ver minos desc < "$sa_tmp/appcast-fields" || abort "incomplete appcast data for $b"
      printf 'appcast %s %s %s %s %s\n' "$b" "$ver" "${url##*/}" "$len" "$minos"
      [ "$url" = - ] || printf 'enclosure-url %s %s\n' "$b" "$url"
      if [ "$desc" != - ]; then
        printf 'appcast-notes %s %s\n' "$b" "$desc"
      else
        printf 'appcast-notes %s\n' "$b"
      fi
      ;;
  esac
done

# spec: tests/policy-artifact-program-test.sh -- only source-declared raw program subjects use this additional collector; existing package/archive scans share the same reader path.
while IFS= read -r program;do
  [ -f "$dist/$program" ] && [ ! -L "$dist/$program" ] || abort "declared raw program is missing or substituted: $program"
  macho_facts "$program" "$dist/$program" "" || abort "${_mf_why:-cannot read raw program $program}"
done < "$sa_tmp/programs"

# spec: tests/artifact-conformance-standalone-test.sh -- judged after every pkg is read, so the
#       product's own mavergreen.plist, from the pkg's payload, declares the requires its scripts may name.
while IFS= read -r f; do
  b="${f##*/}"
  _sa_short="$(printf '%s\n' "$b" | sed 's/-[0-9].*//')"
  _sa_package="${b%-macos-*.tar.gz}.pkg"
  _sa_plist=
  if [ -f "$sa_tmp/$_sa_short.$_sa_package.plist" ];then
    _sa_plist="$sa_tmp/$_sa_short.$_sa_package.plist"
  elif [ -f "$sa_tmp/$_sa_short.ambiguous" ];then
    abort "cannot select one paired package manifest for $b"
  elif [ -f "$sa_tmp/$_sa_short.plist" ];then
    _sa_plist="$sa_tmp/$_sa_short.plist"
  fi
  if [ -n "$_sa_plist" ]; then set -- --plist "$_sa_plist"; else set --; fi
  rm -f "$sa_tmp/archive-checks" || abort "cannot prepare the standalone measurement"
  set -- "$@" --repo "$root" --defer-unused --checks-out "$sa_tmp/archive-checks"
  _sa_rc=0; _sa_out="$(sh "$SELF/check-standalone-archive.sh" "$@" "$f" 2>&1 < /dev/null)" || _sa_rc=$?
  printf '%s\n' "$_sa_out" | sed -n "s|^check-standalone-archive: $b: standalone-text used: ||p" >> "$sa_tmp/used"
  printf '%s\n' "$_sa_out" | sed -n "s|^check-standalone-archive: $b: standalone-install-name used: ||p" >> "$sa_tmp/nameused"
  if [ -f "$root/packaging/$_sa_short.standalone-bundled" ]; then
    printf 'standalone-flow %s archive-first\n' "$b"
  else
    printf 'standalone-flow %s pkg-first\n' "$b"
  fi
  case "$_sa_rc" in
    0) printf 'standalone %s ok\n' "$b" ;;
    1) printf 'standalone %s fail %s\n' "$b" "$(printf '%s\n' "$_sa_out" | sed -n "/^check-standalone-archive: $b: warning: /d; /^check-standalone-archive: $b: standalone-text used: /d; /^check-standalone-archive: $b: standalone-install-name used: /d; s|^check-standalone-archive: $b: ||p" | head -1 | enc)" ;;
    *) abort "check-standalone-archive.sh cannot judge $b: $(printf '%s\n' "$_sa_out" | tail -1)" ;;
  esac
  _sa_shape= _sa_text= _sa_name= _sa_require= _sa_relocation= _sa_extra=
  read -r _sa_shape _sa_text _sa_name _sa_require _sa_relocation _sa_extra < "$sa_tmp/archive-checks" || abort "standalone checks are incomplete for $b"
  [ -z "$_sa_extra" ] || abort "standalone checks have unexpected fields for $b"
  printf 'standalone-checks %s %s %s %s %s\n' "$b" "$_sa_shape" "$_sa_text" "$_sa_name" "$_sa_require"
  case "$_sa_relocation" in pass|fail|exempt-with-record|not-applicable);;*) abort "standalone relocation measurement is incomplete for $b";;esac
  printf 'standalone-relocation %s %s\n' "$b" "$_sa_relocation"
  _sa_note_digest=unreadable
  _sa_requirement_digest=unreadable
  _sa_requires=
  if [ -n "$_sa_plist" ] && [ "$_sa_shape" = pass ];then
    _sa_requires="$(mavergreen_archive_requirements "$STEVEDORE" "$_sa_plist" "$sa_tmp/archive-requires-error" "$_sa_short" "$version")" \
      || abort "$b: cannot read paired requirements: $(cat "$sa_tmp/archive-requires-error")"
  fi
  if [ "$_sa_shape" = pass ] && _sa_note="$(shipyard_standalone_notes "$f" "${version#v}" "" "$_sa_requires" 2>"$sa_tmp/archive-notes-error")";then
    if [ -n "$standalone_note_output" ];then
      (set -C; printf '%s\n' "$_sa_note" > "$standalone_note_output") ||
        abort "cannot publish the measured standalone notes for $b"
      standalone_note_output=
    fi
    _sa_note_digest="$(printf '%s\n' "$_sa_note" | shasum -a 256 | cut -d' ' -f1)"
    [ "${#_sa_note_digest}" -eq 64 ] || abort "cannot hash the notes view of $b"
    _sa_requirement_line="$(printf '%s\n' "$_sa_note" | sed -n '/^- It requires /p')"
    if [ -z "$_sa_requirement_line" ];then
      _sa_requirement_digest=none
    else
      _sa_requirement_digest="$(printf '%s\n' "$_sa_requirement_line" | shasum -a 256 | cut -d' ' -f1)"
      [ "${#_sa_requirement_digest}" -eq 64 ] || abort "cannot hash the package requirements for $b"
    fi
  fi
  printf 'standalone-notes-view %s %s\n' "$b" "$_sa_note_digest"
  printf 'standalone-requires-view %s %s\n' "$b" "$_sa_requirement_digest"
done < "$sa_tmp/archives"
if [ -n "${_devs:-}" ]; then
  printf '%s\n' "$_devs" | awk '$1 == "standalone-text" { print $2 }' | while IFS= read -r _g; do
    grep -qxF "$_g" "$sa_tmp/used" || printf 'standalone-text-unused %s\n' "$_g"
  done
  printf '%s\n' "$_devs" | awk '$1 == "standalone-install-name" { print $2 }' | while IFS= read -r _g; do
    grep -qxF "$_g" "$sa_tmp/nameused" || printf 'standalone-install-name-unused %s\n' "$_g"
  done
fi

# spec: tests/policy-manifest-placement-test.sh -- the default consumer can distinguish complete native origins from historical fact streams.
# spec: tests/policy-artifact-go-trimpath-test.sh -- a current ordinary stream includes the complete per-path Go scans and result counts.
printf 'manifest-origins-complete\ngo-trimpath-scans-complete\nend-of-facts\n'
