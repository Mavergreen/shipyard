#!/bin/sh
# platform: host-agnostic -- Mach-O payloads need LIPO, OTOOL and NM off macOS (macho-slices.sh, macho-cxxabi.sh)
#   usage: artifact-facts.sh <dist-dir> <version> [repo-root]
#          Emits the fact stream check-artifact-conformance.sh consumes, by inspecting a built dist/
#          directory and the repo it came from. Deliberately thin: all judgement lives in the
#          checker, so this can be read in one sitting and the interesting logic stays testable
#          without fabricating .pkg files. Also emits a `macho` fact per Mach-O slice in every pkg
#          payload and shipped tarball, and the `cxxabi-defines` and `cxxabi-loads` facts of each, the
#          `libcxx-image` and `libcxx-load` facts of each C++ slice (macho-libcxx.sh; a host archive's ELF programs through elf-libcxx.sh), and a
#          `standalone` fact per <short>-<version>-macos-<arch>.tar.gz, from check-standalone-archive.sh
#          given --plist with the mavergreen.plist that SHORT's pkg in the dist installs, and --repo the
#          repo root, whose standalone-text and standalone-install-name deviations it honours; a
#          `pure-go` fact per arm64 slice an arm64-pure-go deviation covers, and a `go-trimpath` fact per
#          slice of every Go binary, from macho-pure-go.py; a
#          `standalone-text-unused` or `standalone-install-name-unused` fact names each entry that no
#          archive in the dist used; and a `standalone-flow` fact per archive,
#          archive-first when the repo root declares packaging/SHORT.standalone-bundled (the list
#          derive_pkg_tree.sh derives SHORT's pkg with), else pkg-first. kext-facts.sh adds each pkg's
#          kext, kext-exception and excludelist-script facts. A pkg with a manifest gets `linkage <pkg>
#          ok`, or one `linkage <pkg> fail|buildpath <installed path> <finding>` (both %20-encoded, the
#          finding led by its arches) per finding of check-pkg-linkage.sh, given every component, the
#          manifest, its line, --repo the repo root and, when the repo declares
#          packaging/<product>.standalone-bundled and the dist ships that product's standalone archive,
#          --bundled-list that file; a finding naming a
#          build-machine path is buildpath. A `linkage-upstream-unused` fact names each macho-upstream-path no pkg used.
#          A `bundled <short> <bundled-short> <path> yes|no <repo|none>` fact names each line of
#          packaging/<short>.standalone-bundled, when the dist ships <short>'s standalone archive: yes
#          when <short>'s mavergreen.plist plainly requires it (requires-on-host does not count).
# platform: runs at PACKAGE TIME, on any host that has the artifacts; stevedore reads the pkgs and plists.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Artifact
#       conformance (checked at package time)" -- distinct in scope from the conventions gate, which
#       reads a repo in seconds and gates every PR.
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"   # siblings live here (deviations.sh)
. "$SELF/lib/mach-nm.sh"
. "$SELF/deviation-reason.sh"
. "$SELF/registry-lookup.sh"
. "$SELF/lib/host-archive.sh"
dist="${1:?artifact-facts: dist directory required}"
version="${2:?artifact-facts: version required}"
root="${3:-$(pwd)}"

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
: > "$sa_tmp/archives"
: > "$sa_tmp/used"
: > "$sa_tmp/nameused"
: > "$sa_tmp/lkused"
cxxabi_allowlist() {  # the allow-list, fetched at most once per run, into $cxxabi_tmp/allow as "<name> <visible|hidden>". Non-zero, the reason in _mf_why, when unavailable.
  [ ! -f "$cxxabi_tmp/allow" ] || return 0
  _al="$(sh "$SELF/cxxabi-allowlist.sh" 2>"$cxxabi_tmp/err")" || {
    _mf_why="cxxabi allow-list unavailable: $(sed -n 's/^cxxabi-allowlist: //p' "$cxxabi_tmp/err" | tail -1)"; return 1; }
  printf '%s\n' "$_al" | awk '$1 == "__ZTVN10__cxxabiv119__pointer_type_infoE" || $1 == "__ZTVN10__cxxabiv129__pointer_to_member_type_infoE" { $2 = "hidden" } 1' \
    > "$cxxabi_tmp/allow"
}
cxxabi_facts() {  # $1 = artifact name, $2 = file, $3 = its path (encoded). Non-zero, the reason in _mf_why, on abort.
  if [ -z "$cxxabi_tmp" ]; then
    cxxabi_tmp="$(mktemp -d "${TMPDIR:-/tmp}/cxxabi-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
    trap 'rm -rf "$sa_tmp" ${cxxabi_tmp:+"$cxxabi_tmp"}' EXIT
  fi
  command -v "$NM" >/dev/null 2>&1 \
    || { _mf_why="NM: $NM not found; set NM to a Mach-O nm such as clang22's llvm-nm"; return 1; }
  _cx="$(sh "$SELF/macho-cxxabi.sh" "$2" 2>"$cxxabi_tmp/err")" || {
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
    case "$_cv" in
      /usr/lib/libc++abi.dylib|*/libcxx22/*/libc++abi.1.dylib|@*/libc++abi.1.dylib) : ;;
      *) printf 'cxxabi-loads %s %s %s %s\n' "$1" "$3" "$_ca" "$(printf '%s' "$_cv" | enc)" ;;
    esac
  done
}
libcxx_facts() {  # $1 = artifact name, $2 = file, $3 = its path (encoded), $4 = its macho-slices.sh lines. Non-zero, the reason in _mf_why, on abort.
  _lt="$(mktemp -d "${TMPDIR:-/tmp}/libcxx-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  _lrc=0; sh "$SELF/macho-libcxx.sh" "$2" > "$_lt/out" 2>"$_lt/err" || _lrc=$?
  if [ "$_lrc" -ne 0 ] && [ "$_lrc" -ne 1 ]; then
    _mf_why="cannot read the libc++ facts of $1:$3 (macho-libcxx.sh exit $_lrc): $(sed -n 's/^macho-libcxx: //p' "$_lt/err" | head -1 | sed 's/ could not read .*//')"
    rm -rf "$_lt"; return 1
  fi
  printf '%s\n' "$4" > "$_lt/sl"
  while read -r _xa _xk _xi _xg _xn _xs; do
    case "$_xk" in
      image) _xf="$(awk -v a="$_xa" '$1 == a { print $2; exit }' "$_lt/sl")"
        printf 'libcxx-image %s %s %s %s %s %s %s %s\n' "$1" "$3" "$_xa" "${_xf:-?}" "$(printf '%s' "$_xi" | enc)" "$_xg" "$_xn" "$_xs" ;;
      loads) printf 'libcxx-load %s %s %s %s\n' "$1" "$3" "$_xa" "$(printf '%s' "$_xi" | enc)" ;;
    esac
  done < "$_lt/out"
  rm -rf "$_lt"
}
# spec: Mavergreen/fleet modern-smoke -- an arm64 slice an '- arm64-pure-go:<glob>: <reason>'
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
  LC_ALL=C grep -q 'Go buildinf:' "$2" 2>/dev/null || return 0
  _gt="$(python3 "$SELF/macho-pure-go.py" --go-trimpath "$2" 2>&1)" || { _mf_why="cannot read the Go build info of $1:$3 (macho-pure-go.py --go-trimpath): $(printf '%s' "$_gt" | head -1)"; return 1; }
  [ -z "$_gt" ] || printf '%s\n' "$_gt" | while read -r _ga _gv; do printf 'go-trimpath %s %s %s %s\n' "$1" "$3" "$_ga" "$_gv"; done
}
macho_facts() {  # $1 = artifact name, $2 = root dir, $3 = path prefix (encoded, may be empty). Non-zero on abort, the reason in _mf_why when known.
  # platform: the file list is captured to a temp file and the loop below reads it via "< $_ml",
  #           not piped in -- a `while` fed by a pipe is the LAST stage of that pipeline, which runs
  #           in a subshell on both dash and bash (no lastpipe by default), so a `return` inside it
  #           only exits the subshell and this function would silently keep going and return 0. A
  #           redirected-in loop has no such subshell, so `return` here really does abort the caller.
  _mf_why=""
  _ml="$(mktemp "${TMPDIR:-/tmp}/macho-facts-list.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  ( cd "$2" && find . -type f ) | sed 's|^\./||' > "$_ml"
  while IFS= read -r _mf; do
    [ -r "$2/$_mf" ] || { echo "artifact-facts: cannot read $1:$_mf" >&2; rm -f "$_ml"; return 1; }
    _mg="$(head -c 4 "$2/$_mf" | od -An -tx1 | tr -d ' \n')"
    case "$_mg" in
      cffaedfe|cefaedfe|feedfacf|feedface) _strict=1 ;;
      cafebabe|cafebabf|213c6172) _strict=0 ;;
      *) continue ;;
    esac
    shipyard_mach_tools_fetch "$SELF"; NM="$(shipyard_mach_nm)"
    _rc=0; _sl="$(sh "$SELF/macho-slices.sh" "$2/$_mf")" || _rc=$?
    # spec: scripts/macho-slices.sh -- exit 1 is "not Mach-O" (skipped for the ambiguous magics); exit 4 is a
    #       reader that is missing or failed, and any other status is unexpected: both abort, never vanish.
    if [ "$_rc" -ne 0 ]; then
      [ "$_strict" = 0 ] && [ "$_rc" -eq 1 ] && continue
      echo "artifact-facts: cannot read Mach-O $1:$_mf (macho-slices.sh exit $_rc)" >&2; rm -f "$_ml"; return 1
    fi
    _sha="$(shasum -a 256 "$2/$_mf" | awk '{print $1}')"
    _p="$3$(printf '%s' "$_mf" | enc)"
    printf '%s\n' "$_sl" | while read -r _a _ft _mn _sd; do
      printf 'macho %s %s %s %s %s %s %s\n' "$1" "$_p" "$_a" "$_ft" "$_mn" "$_sd" "$_sha"
    done
    cxxabi_facts "$1" "$2/$_mf" "$_p" || { rm -f "$_ml"; return 1; }
    libcxx_facts "$1" "$2/$_mf" "$_p" "$_sl" || { rm -f "$_ml"; return 1; }
    pure_go_facts "$1" "$2/$_mf" "$_p" "$_sl" || { rm -f "$_ml"; return 1; }
    go_trimpath_facts "$1" "$2/$_mf" "$_p" || { rm -f "$_ml"; return 1; }
  done < "$_ml"
  rm -f "$_ml"
}
fat_host_macho() {
  case "$(od -An -tx1 -N 8 "$1" 2>/dev/null | tr -d ' \n')" in cafebabe????????) ;; *) return 1 ;; esac
  _fn="$(od -An -tx1 -j 4 -N 4 "$1" | tr -d ' \n')"; _fn=$((0x$_fn))
  [ "$_fn" -ge 1 ] && [ "$_fn" -le 30 ] || return 1
  _fi=0
  while [ "$_fi" -lt "$_fn" ]; do
    _fo="$(od -An -tx1 -j $((16 + 20 * _fi)) -N 4 "$1" 2>/dev/null | tr -d ' \n')"
    case "$_fo" in [0123456789abcdef][0123456789abcdef][0123456789abcdef][0123456789abcdef][0123456789abcdef][0123456789abcdef][0123456789abcdef][0123456789abcdef]) ;; *) return 1 ;; esac
    case "$(od -An -tx1 -j $((0x$_fo)) -N 4 "$1" 2>/dev/null | tr -d ' \n')" in cffaedfe|cefaedfe) ;; *) return 1 ;; esac
    _fi=$((_fi + 1))
  done
}
elf_libcxx_facts() {  # $1 = archive name, $2 = file, $3 = its path (encoded), $4 = EXECUTE or DYLIB. Non-zero, the reason in _he_why, on abort.
  _el_t="$(mktemp -d "${TMPDIR:-/tmp}/elf-libcxx-facts.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  _el_rc=0; sh "$SELF/elf-libcxx.sh" "$2" > "$_el_t/out" 2>"$_el_t/err" || _el_rc=$?
  if [ "$_el_rc" -ne 0 ] && [ "$_el_rc" -ne 1 ]; then
    _he_why="cannot read the libc++ facts of $1:$3 (elf-libcxx.sh exit $_el_rc): $(sed -n 's/^elf-libcxx: //p' "$_el_t/err" | head -1 | sed 's/ could not read .*//')"
    rm -rf "$_el_t"; return 1
  fi
  while read -r _el_a _el_k _el_i _el_g _el_n _el_s; do
    case "$_el_k" in
      image) printf 'libcxx-image %s %s %s %s %s %s %s %s\n' "$1" "$3" "$_el_a" "$4" "$(printf '%s' "$_el_i" | enc)" "$_el_g" "$_el_n" "$_el_s" ;;
      loads) printf 'libcxx-load %s %s %s %s\n' "$1" "$3" "$_el_a" "$(printf '%s' "$_el_i" | enc)" ;;
    esac
  done < "$_el_t/out"
  rm -rf "$_el_t"
}
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- one fact per ELF
#       file a host archive carries, its header read with od: EI_CLASS, EI_OSABI, e_type and e_machine,
#       in the byte order EI_DATA names. Which files are judged is the checker's call.
host_elf_facts() {  # $1 = archive name, $2 = its extracted tree. Non-zero, the reason in _he_why, on abort.
  _he_l="$(mktemp "${TMPDIR:-/tmp}/host-elf-list.XXXXXX")"   # template: 10.9 BSD mktemp requires one
  ( cd "$2" && find . -type f ) | sed 's|^\./||' > "$_he_l"
  while IFS= read -r _he_f; do
    _he_rc=0; _he_h="$(shipyard_host_archive_elf "$2/$_he_f")" || _he_rc=$?
    case "$_he_rc" in 0) ;; 1) continue ;; *) rm -f "$_he_l"; _he_why="cannot read the ELF header of $1:$_he_f"; return 1 ;; esac
    _he_e="$(printf '%s' "$_he_f" | enc)"
    printf 'host-elf %s %s %s\n' "$1" "$_he_e" "$_he_h"
    set -- "$1" "$2" $_he_h
    if shipyard_host_archive_program "$_he_f" "$5"; then
      _he_d="$(shipyard_host_archive_elf_detail "$2/$_he_f")" \
        || { rm -f "$_he_l"; _he_why="cannot read the program headers of $1:$_he_f"; return 1; }
      [ -z "$_he_d" ] || printf '%s\n' "$_he_d" | while read -r _he_k _he_v _he_t; do
        case "$_he_k" in
          interp) printf 'host-interp %s %s %s\n' "$1" "$_he_e" "$(printf '%s' "$_he_v" | enc)" ;;
          note) printf 'host-note %s %s %s %s\n' "$1" "$_he_e" "$_he_v" "$_he_t" ;;
        esac
      done
      # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "One libc++ per C++-ABI boundary" -- a
      #       program's libc++ facts, as a Mach-O slice's: ET_EXEC, or ET_DYN with a PT_INTERP (a PIE), is EXECUTE;
      #       any other ET_DYN is DYLIB
      _he_ft=DYLIB
      { [ "$5" = 2 ] || printf '%s\n' "$_he_d" | grep -q '^interp '; } && _he_ft=EXECUTE
      elf_libcxx_facts "$1" "$2/$_he_f" "$_he_e" "$_he_ft" || { rm -f "$_he_l"; return 1; }
    fi
    set -- "$1" "$2"
  done < "$_he_l"
  rm -f "$_he_l"
}
payload_facts() {  # $1 = pkg basename, $2 = its expanded tree. Non-zero when a payload cannot be read, or the registry cannot answer (why in _pf_why).
  _pf_why=""; _lk_pkg="$1"; _lk_plist=""; _lk_line=""
  : > "$sa_tmp/parts"
  for _pl in $(find "$2" -name Payload -type f | sed 's/ /%20/g'); do
    _pl="$(printf '%s' "$_pl" | sed 's/%20/ /g')"
    _dir="${_pl%/Payload}"
    # platform: a payload's paths are relative to its component's install-location, not to "/".
    _loc="$(sed -n '/<pkg-info/ s/.*[[:space:]]install-location="\([^"]*\)".*/\1/p' "$_dir/PackageInfo" 2>/dev/null | head -1)"
    _loc="${_loc:-/}"; _loc="${_loc#/}"; _loc="${_loc%/}"; [ -z "$_loc" ] || _loc="$_loc/"
    _root="$_dir.root"; mkdir -p "$_root"
    # platform: pkgbuild writes a gzip'd cpio archive; captured to a file, not piped, so a failed
    #           decompress is a failure here rather than an empty (and therefore "clean") payload.
    gzip -dc "$_pl" > "$_dir.cpio" 2>/dev/null || return 1
    ( cd "$_root" && cpio -id < "$_dir.cpio" 2>/dev/null ) || return 1
    rm -f "$_dir.cpio"
    macho_facts "$1" "$_root" "$(printf '%s' "$_loc" | enc)" || { _pf_why="$_mf_why"; return 1; }
    printf '%s=%s\n' "${_loc%/}" "$_root" >> "$sa_tmp/parts"
    ( cd "$_root" && find . \( -type f -o -type l \) ) | sed 's|^\./||' | enc \
      | awk -v pkg="$1" -v loc="$(printf '%s' "$_loc" | enc)" '{ print "installs " pkg " " loc $0 }'
    ( cd "$_root" && find . -type d \( -name '*.app' -o -name '*.prefPane' -o -name '*.kext' -o -name '*.bundle' \
        -o -name '*.plugin' -o -name '*.framework' -o -name '*.appex' -o -name '*.xpc' -o -name '*.jdk' \) ) | sed 's|^\./||' \
      | awk '{ n = split($0, c, "/"); nested = 0
               for (i = 1; i < n; i++) if (c[i] ~ /\.(app|prefPane|kext|bundle|plugin|framework|appex|xpc|jdk)$/) nested = 1
               if (!nested) print }' \
      | while IFS= read -r _bd; do
          _id=none; _feed=""
          for _ip in Contents/Info.plist Resources/Info.plist Info.plist; do
            [ -f "$_root/$_bd/$_ip" ] || continue
            _id="$("$STEVEDORE" plist get "$_root/$_bd/$_ip" CFBundleIdentifier 2>/dev/null || echo none)"
            _feed="$("$STEVEDORE" plist get "$_root/$_bd/$_ip" SUFeedURL 2>/dev/null || true)"; break
          done
          printf 'bundle %s %s%s %s\n' "$1" "$(printf '%s' "$_loc" | enc)" "$(printf '%s' "$_bd" | enc)" "${_id:-none}"
          [ -z "$_feed" ] || printf 'sparkle %s %s%s %s\n' "$1" "$(printf '%s' "$_loc" | enc)" \
            "$(printf '%s' "$_bd" | enc)" "$(printf '%s' "$_feed" | tr -s '[:space:]' '_')"
        done
    for _ld in Library/LaunchAgents Library/LaunchDaemons; do
      [ -z "$_loc" ] && [ -d "$_root/$_ld" ] || continue
      for _lp in "$_root/$_ld"/*.plist; do
        [ -f "$_lp" ] || continue
        _lab="$("$STEVEDORE" plist get "$_lp" Label 2>/dev/null || echo none)"
        printf 'launchd %s %s/%s %s\n' "$1" "$_ld" "$(basename "$_lp" | enc)" "${_lab:-none}"
      done
    done
    _ks=""
    if [ -d "$_dir/Scripts" ]; then _ks="$_dir/Scripts"
    elif [ -f "$_dir/Scripts" ]; then
      _ks="$_dir.scripts"; mkdir -p "$_ks"
      ( cd "$_ks" && gzip -dc "$_dir/Scripts" | cpio -id 2>/dev/null ) || { _pf_why="cannot read the scripts of $1"; return 1; }
    fi
    _kr=""; [ -n "$_loc" ] || _kr="$_root"
    sh "$SELF/kext-facts.sh" "$1" --root "$_kr" --scripts "$_ks" || { _pf_why="kext-facts.sh cannot read $1"; return 1; }
    # spec: tests/artifact-conformance-test.sh -- a product tree always installs at "/", so only
    #       such a payload can carry a manifest. Values are collapsed like the pkg record's so a
    #       space cannot shift fields; outside entries are encoded like installs paths so the
    #       checker compares them directly.
    [ -z "$_loc" ] || continue
    for _mf in "$_root"/usr/local/mavergreen/*/mavergreen.plist; do
      [ -f "$_mf" ] || continue
      _dir="$(basename "$(dirname "$_mf")" | enc)"
      cp "$_mf" "$sa_tmp/$(basename "$(dirname "$_mf")").plist" || { _pf_why="cannot keep $_mf"; return 1; }
      _mp="$("$STEVEDORE" plist get "$_mf" product 2>/dev/null)" || _mp=""
      _mi="$("$STEVEDORE" plist get "$_mf" identifier 2>/dev/null)" || _mi=""
      _reg=""; _repo=""; _dv=""
      for _q in identifier repo updater-bundle-id agent-label updater-app feed; do
        _rc=0; registry_lookup "$_q" "$_mp" || _rc=$?
        [ "$_rc" -ne 1 ] || break
        [ "$_rc" -eq 0 ] || { _pf_why="cannot look up $_mp in shipyard's registry: $(printf '%s' "$REG_WHY" | tr '\n' ' ')"; return 1; }
        case "$_q" in
          identifier) _reg="$REG_V" ;;
          repo) _repo="$REG_V" ;;
          updater-app) _dv="$_dv $(printf '%s' "$REG_V" | enc)" ;;
          *) _dv="$_dv $REG_V" ;;
        esac
      done
      _dv="${_dv# }"
      _ml="$("$STEVEDORE" plist get "$_mf" line 2>/dev/null)" || _ml=""
      [ -n "$_lk_plist" ] || { _lk_plist="$sa_tmp/$(basename "$(dirname "$_mf")").plist"; _lk_line="$_ml"; }
      _ma="$("$STEVEDORE" plist get "$_mf" appcast 2>/dev/null)" || _ma=""
      _mp="$(printf '%s' "${_mp:-none}" | tr -s '[:space:]' '_')"
      printf 'manifest %s %s %s %s\n' "$1" "$_mp" "$(printf '%s' "${_mi:-none}" | tr -s '[:space:]' '_')" "$_dir"
      printf 'registered %s %s %s\n' "$_mp" "$(printf '%s' "${_reg:-none}" | tr -s '[:space:]' '_')" "${_repo:-none}"
      printf 'manifest-line %s %s\n' "$1" "$(printf '%s' "${_ml:-none}" | tr -s '[:space:]' '_')"
      printf 'manifest-appcast %s %s\n' "$1" "$(printf '%s' "${_ma:-none}" | tr -s '[:space:]' '_')"
      [ -z "$_dv" ] || printf 'derived %s %s\n' "$_mp" "$_dv"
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
      _fh=no
      if [ -n "$(find "$(dirname "$_mf")/bin" "$(dirname "$_mf")/libexec" -type f 2>/dev/null \
          | while IFS= read -r _ff; do if fat_host_macho "$_ff"; then echo yes; break; fi; done)" ]; then _fh=yes; fi
      printf 'manifest-fat-host %s %s\n' "$1" "$_fh"
    done
  done
  linkage_facts
}
bundled_list_live() {  # $1 = short; 0 when the repo declares its bundled list AND the dist ships its standalone archive
  # spec: tests/check-pkg-linkage-test.sh "stale bundled list" -- a list in a repo whose dist carries no
  #       archive for that short is not archive-first, so it excuses nothing.
  [ -f "$root/packaging/$1.standalone-bundled" ] || return 1
  for _bla in "$dist/$1"-[0-9]*-macos-universal.tar.gz "$dist/$1"-[0-9]*-macos-x86_64.tar.gz "$dist/$1"-[0-9]*-macos-arm64.tar.gz; do
    [ ! -f "$_bla" ] || return 0
  done
  return 1
}
linkage_facts() {  # the pkg in _lk_pkg, its manifest in _lk_plist, its components in $sa_tmp/parts. Non-zero, why in _pf_why, when it cannot be judged.
  [ -n "$_lk_plist" ] || return 0
  set -- --plist "$_lk_plist" --repo "$root" --defer-unused
  [ -z "$_lk_line" ] || set -- "$@" --line "$_lk_line"
  # spec: tests/check-pkg-linkage-test.sh "bundled-list" -- an archive-first pkg's images keep the archive's
  #       rpaths into its bundled requires, judged with the list stage_pkg_from_archive.sh derived the pkg with.
  _lk_short="$("$STEVEDORE" plist get "$_lk_plist" product 2>/dev/null || :)"
  [ -z "$_lk_short" ] || ! bundled_list_live "$_lk_short" \
    || set -- "$@" --bundled-list "$root/packaging/$_lk_short.standalone-bundled"
  while IFS= read -r _lk_p; do set -- "$@" "$_lk_p"; done < "$sa_tmp/parts"
  _lk_rc=0; _lk_out="$(sh "$SELF/check-pkg-linkage.sh" "$@" 2>&1 < /dev/null)" || _lk_rc=$?
  printf '%s\n' "$_lk_out" | sed -n 's|^check-pkg-linkage: macho-upstream-path used: ||p' >> "$sa_tmp/lkused"
  case "$_lk_rc" in
    0) printf 'linkage %s ok\n' "$_lk_pkg" ;;
    1) printf '%s\n' "$_lk_out" | sed -n "s|^check-pkg-linkage: /*\\(.*\\) (\\([a-z0-9_,-]*\\)): \\(.*\\)\$|\\1$TAB(\\2) \\3|p" \
         | while IFS="$TAB" read -r _lk_f _lk_m; do
             case "$_lk_m" in *"build-machine path"*) _lk_k=buildpath ;; *) _lk_k=fail ;; esac
             printf 'linkage %s %s %s %s\n' "$_lk_pkg" "$_lk_k" "$(printf '%s' "$_lk_f" | enc)" "$(printf '%s' "$_lk_m" | enc)"
           done ;;
    *) _pf_why="check-pkg-linkage.sh cannot judge $_lk_pkg: $(printf '%s\n' "$_lk_out" | tail -1)"; return 1 ;;
  esac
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
  _devs="$(sh "$SELF/deviations.sh" "$root")" || exit 1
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
        if [ -f "$x/x/Distribution" ]; then
          # platform: a product archive: version, floor and identity all live in Distribution. The
          #           version and identity are the product's, not those of the dev.mavergreen.base
          #           component set_install_floor.sh lists ahead of it; its choice ids are the pkg
          #           identifiers, in install order.
          nb="$(sed -n '/<pkg-ref[^>]*version=/p' "$x/x/Distribution" | grep -v 'id="dev\.mavergreen\.base"' || true)"
          ver="$(printf '%s\n' "$nb" | sed -n 's/.*<pkg-ref[^>]*version="\([^"]*\)".*/\1/p' | head -1)"
          floor="$(sed -n 's/.*<os-version[^>]*min="\([^"]*\)".*/\1/p' "$x/x/Distribution" | head -1)"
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
        payload_facts "$b" "$x/x" || { rm -rf "$x"; abort "${_pf_why:-cannot read the payload of $b}"; }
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
      # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Host archives" -- a Mach-O
      #       in a host archive is target payload, judged above as 10.9 output; its programs are ELF.
      if shipyard_host_archive_near_miss "$b"; then printf 'host-near-miss %s\n' "$b"; fi
      if _ha="$(shipyard_host_archive_parse "$b")"; then
        _rc=0; registry_lookup repo "${_ha%% *}" || _rc=$?
        case "$_rc" in 0) _har="$REG_V" ;; 1) _har=none ;; *) rm -rf "$x"; abort "cannot look up ${_ha%% *} in shipyard's registry: $(printf '%s' "$REG_WHY" | tr '\n' ' ')" ;; esac
        printf 'host-archive %s %s %s\n' "$b" "$_ha" "$_har"
        if _st="$( (cd "$x" && find . -mindepth 1) | LC_ALL=C sort | shipyard_host_archive_layout "${_ha%% *}")"; then
          printf 'host-root %s ok\n' "$b"
        elif [ -n "$_st" ]; then printf 'host-root %s stray %s\n' "$b" "$(printf '%s' "$_st" | enc)"
        else printf 'host-root %s empty\n' "$b"; fi
        host_elf_facts "$b" "$x" || { rm -rf "$x"; abort "$_he_why"; }
      fi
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
      ;;
    build-info*)
      # spec: SKILL.md "Artifact conformance", "Record what a variant was built FROM" -- one fact
      #       per key so the checker can compare a single key across variants without parsing files
      #       itself.
      sed -n 's/^\([a-z][a-z0-9_]*\)=\(..*\)$/\1 \2/p' "$f" \
        | while read -r k v; do printf 'build-info %s %s %s\n' "$b" "$k" "$v"; done
      ;;
    *.xml)
      # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "The Sparkle
      #       comparison version must be dotted-numeric AND monotonic" -- the version that IDENTIFIES
      #       the release is the human shortVersionString; <sparkle:version> is a separate NUMERIC
      #       comparison key Sparkle can order, deliberately NOT equal to the "-mavericks.N" release
      #       version, so conformance reads shortVersionString here.
      ver="$(sed -n 's|.*<sparkle:shortVersionString>\([^<]*\)<.*|\1|p' "$f" | head -1)"
      minos="$(sed -n 's|.*<sparkle:minimumSystemVersion>\([^<]*\)<.*|\1|p' "$f" | head -1)"
      url="$(sed -n 's/.*<enclosure[^>]*url="\([^"]*\)".*/\1/p' "$f" | head -1)"
      len="$(sed -n 's/.*<enclosure[^>]*length="\([^"]*\)".*/\1/p' "$f" | head -1)"
      printf 'appcast %s %s %s %s %s\n' "$b" "${ver:-unknown}" "${url##*/}" "${len:-0}" "${minos:-none}"
      [ -z "$url" ] || printf 'enclosure-url %s %s\n' "$b" "$url"
      # platform: a CDATA body spans lines, and sed is line-oriented, so it cannot isolate one.
      # spec: tests/artifact-conformance-test.sh -- the <description> CDATA, digested. gen_appcast.sh
      #       wraps the rendered notes in a leading blank line and an injected <style> block that
      #       --render-notes never emits; both are stripped so this compares the NOTES against
      #       notes-render, not gen_appcast's own CDATA wrapping. Emitted with no digest when the
      #       appcast has no description at all -- the checker treats that as a failure.
      desc="$(awk '
        /<!\[CDATA\[/ { inside = 1; sub(/.*<!\[CDATA\[/, ""); }
        inside {
          if (match($0, /\]\]>/)) { $0 = substr($0, 1, RSTART - 1); inside = 0 }
          if ($0 !~ /^[[:space:]]*$/ && $0 !~ /^<style[ >]/) print
          if (inside == 0) exit
        }' "$f" | shasum -a 256 | cut -d' ' -f1)"
      if awk '/<!\[CDATA\[/ { found = 1 } END { exit !found }' "$f"; then
        printf 'appcast-notes %s %s\n' "$b" "$desc"
      else
        printf 'appcast-notes %s\n' "$b"
      fi
      ;;
  esac
done

# spec: tests/artifact-conformance-standalone-test.sh -- judged after every pkg is read, so the
#       product's own mavergreen.plist, from the pkg's payload, declares the requires its scripts may name.
while IFS= read -r f; do
  b="${f##*/}"
  _sa_short="$(printf '%s\n' "$b" | sed 's/-[0-9].*//')"
  if [ -f "$sa_tmp/$_sa_short.plist" ]; then set -- --plist "$sa_tmp/$_sa_short.plist"; else set --; fi
  set -- "$@" --repo "$root" --defer-unused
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
done < "$sa_tmp/archives"
if [ -n "${_devs:-}" ]; then
  printf '%s\n' "$_devs" | awk '$1 == "standalone-text" { print $2 }' | while IFS= read -r _g; do
    grep -qxF "$_g" "$sa_tmp/used" || printf 'standalone-text-unused %s\n' "$_g"
  done
  printf '%s\n' "$_devs" | awk '$1 == "standalone-install-name" { print $2 }' | while IFS= read -r _g; do
    grep -qxF "$_g" "$sa_tmp/nameused" || printf 'standalone-install-name-unused %s\n' "$_g"
  done
  printf '%s\n' "$_devs" | awk '$1 == "macho-upstream-path" { print $2 }' | while IFS= read -r _g; do
    grep -qxF "$_g" "$sa_tmp/lkused" || printf 'linkage-upstream-unused %s\n' "$_g"
  done
fi

# spec: tests/artifact-facts-cxxabi-test.sh "bundled" -- one `bundled` fact per line of each
#       packaging/<short>.standalone-bundled: whether <short>'s own mavergreen.plist declares the bundled
#       product a require, and the repo the registry gives it, so conformance can excuse a cxxabi finding
#       on a bundled copy only where the bundled product is itself excused for that file.
. "$SELF/lib/requires.sh"
for _bl in "$root"/packaging/*.standalone-bundled; do
  [ -f "$_bl" ] || continue
  _bo="${_bl##*/}"; _bo="${_bo%.standalone-bundled}"
  bundled_list_live "$_bo" || continue
  : > "$sa_tmp/bundled-reqs"
  [ ! -f "$sa_tmp/$_bo.plist" ] || mavergreen_requires "$STEVEDORE" "$sa_tmp/$_bo.plist" "$sa_tmp/bundled-err" \
    | sed 's/>=.*//' > "$sa_tmp/bundled-reqs" || :
  while read -r _bs _bp || [ -n "$_bs" ]; do
    [ -n "$_bs" ] || continue
    _br=no; grep -qxF "$_bs" "$sa_tmp/bundled-reqs" && _br=yes
    _bg=none; _rc=0; registry_lookup repo "$_bs" || _rc=$?
    [ "$_rc" -ne 0 ] || _bg="$REG_V"
    printf 'bundled %s %s %s %s %s\n' "$_bo" "$_bs" "$(printf '%s' "${_bp%/}" | enc)" "$_br" "$_bg"
  done < "$_bl"
done

printf 'end-of-facts\n'
