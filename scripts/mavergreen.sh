#!/bin/sh
# platform: host-agnostic -- PlistBuddy reads each manifest where there is one, else stevedore (STEVEDORE, on
#   PATH, or fetch_stevedore.sh beside this script); launchctl runs only for the boot volume, pkgutil only where present
#   usage: mavergreen [--root VOLUME] <command> [args]
#            link <product>               export a product's commands and manpages
#            unlink <product>             remove them (never changes a selection)
#            select <group> [<product>]   show or change which member owns the bare names
#            list                         installed products, groups, lines, selections
#            check                        verify the farm's links and manifests; problems to stderr
#            uninstall <product>          remove it, its farm links, and what its manifest lists as outside or generated;
#                                         refused while another product links into it or requires it
#            system-replace [--expect-sha256 FILE] <product>
#                                         swap the manifest's :replaces system paths for links into the tree (10.9 only)
#            system-restore <product>     put those system paths back
#            slim status|on|off           show or set thinning of installed products to this Mac's arches
#            slim apply <product>         thin one product's slim-host files now (every product's postinstall calls this)
#            version                      print the mavergreen helper's stamped version
# spec: tests/mavergreen-helper-test.sh
set -eu
# spec: tests/product-names-test.sh -- a name is lowercase ASCII; a UTF-8 locale can collate [a-z] to
#       admit uppercase in case patterns and awk ranges, so names are matched in the C locale.
LC_ALL=C; export LC_ALL
MAVERGREEN_VERSION="@MAVERGREEN_VERSION@"
PB="${MAVERGREEN_PLISTBUDDY:-/usr/libexec/PlistBuddy}"
SD=""
ROOT=/
if [ "${1:-}" = --root ]; then ROOT="${2:?mavergreen: --root needs a volume}"; shift 2; fi
R="${ROOT%/}"
MG="$R/usr/local/mavergreen"
SEL="$MG/var/mavergreen/selections"

die() { echo "mavergreen: $1" >&2; exit "${2:-1}"; }
# spec: tests/sh-pattern-ranges-test.sh -- a shell pattern's letters are spelled out, never a range (QUEUE 408)
valid() { case "$1" in ''|-*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*|var|bin|sbin|share|mavergreen|system-replace|base) return 1 ;; esac; }
manifest() { printf '%s/%s/mavergreen.plist' "$MG" "$1"; }
# spec: tests/mavergreen-helper-test.sh -- PlistBuddy prints its read error on stdout, so a failed read prints nothing.
pl_get() {
  if [ -z "$SD" ]; then _plv="$("$PB" -c "Print :$2" "$1" 2>/dev/null)" || return 1
  else _plv="$("$SD" plist get "$1" "$2" 2>/dev/null)" || return 1; fi
  printf '%s\n' "$_plv"
}
pick_reader() {
  [ ! -x "$PB" ] || return 0
  if [ -n "${STEVEDORE:-}" ]; then
    [ -x "$STEVEDORE" ] || die "STEVEDORE is $STEVEDORE, which is not executable"
    SD="$STEVEDORE"; return 0
  fi
  SD="$(command -v stevedore 2>/dev/null || :)"
  [ -z "$SD" ] || return 0
  _fs="$(dirname "$0")/fetch_stevedore.sh"
  if [ -f "$_fs" ]; then SD="$(sh "$_fs" 2>/dev/null || :)"; fi
  [ -n "$SD" ] || die "no $PB to read manifests with, and no stevedore: set STEVEDORE, or put stevedore on PATH"
}
mf() { pl_get "$(manifest "$1")" "$2" || true; }
mf_array() {
  _i=0
  while _v="$(pl_get "$(manifest "$1")" "$2:$_i")"; do
    printf '%s\n' "$_v"; _i=$((_i + 1))
  done
}
need_product() {
  valid "$1" || die "not a product name: '$1'" 2
  [ -f "$(manifest "$1")" ] || die "$1 is not installed (no $(manifest "$1"))"
}
group_of() { _g="$(mf "$1" group)"; printf '%s' "${_g:-$1}"; }
selection() { cat "$SEL/$1" 2>/dev/null || true; }
set_selection() { mkdir -p "$SEL"; printf '%s\n' "$2" > "$SEL/$1"; }
installed() { for _m in "$MG"/*/mavergreen.plist; do if [ -f "$_m" ]; then basename "$(dirname "$_m")"; fi; done; }

# spec: tests/mavergreen-helper-test.sh -- an exports-exclude entry ending in / keeps everything under that
#       directory out of the farm; any other entry matches one path exactly. One awk filters every file, so
#       openssl's thousands of man3 pages cost no process each on 10.9.
exports() {
  pl_get "$(manifest "$1")" product > /dev/null || die "cannot read $(manifest "$1")"
  _ex="$(mf_array "$1" exports-exclude)"
  _fs="$(cd "$MG/$1" && for _f in bin/* sbin/* share/man/man*/*; do
      if [ -f "$_f" ] || [ -L "$_f" ]; then printf '%s\n' "$_f"; fi
    done)" || die "cannot read $MG/$1"
  [ -n "$_fs" ] || return 0
  printf '%s\n' "$_fs" | MG_EXCLUDE="$_ex" awk '
    BEGIN { n = split(ENVIRON["MG_EXCLUDE"], e, "\n")
            for (i = 1; i <= n; i++) if (e[i] ~ /\/$/) d[++nd] = e[i]; else if (e[i] != "") x[e[i]] = 1 }
    $0 in x { next }
    { for (i = 1; i <= nd; i++) if (substr($0, 1, length(d[i])) == d[i]) next; print }'
}
versioned() {
  _d="${1%/*}"; _b="${1##*/}"
  case "$_d" in
    share/man/*) _n="${_b%%.*}"; printf '%s/%s-%s%s' "$_d" "$_n" "$2" "${_b#"$_n"}" ;;
    *) printf '%s/%s-%s' "$_d" "$_b" "$2" ;;
  esac
}
up() { printf '%s' "${1%/*}" | awk -F/ '{ for (i = 1; i <= NF; i++) printf "../" }'; }
owner() {
  _t="$(readlink "$1")"
  while case "$_t" in ../*) true ;; *) false ;; esac; do _t="${_t#../}"; done
  printf '%s' "${_t%%/*}"
}

plan_links() {
  _line="$(mf "$1" line)"
  _rels="$(exports "$1")" || exit 1
  [ -n "$_rels" ] || return 0
  while IFS= read -r _rel; do
    if [ -n "$_line" ]; then printf '%s\t%s\n' "$(versioned "$_rel" "$_line")" "$_rel"; fi
    if [ "$2" = bare ]; then printf '%s\t%s\n' "$_rel" "$_rel"; fi
  done <<EOF
$_rels
EOF
}
refusals() {
  _g="$(group_of "$1")"
  printf '%s\n' "$2" | while IFS="	" read -r _link _rel; do
    [ -n "$_link" ] || continue
    _full="$MG/$_link"
    [ -L "$_full" ] || { [ ! -e "$_full" ] || echo "$_link exists and is not a mavergreen link"; continue; }
    _o="$(owner "$_full")"
    [ "$_o" = "$1" ] && continue
    [ -f "$(manifest "$_o")" ] && [ "$(group_of "$_o")" = "$_g" ] && [ "$_link" = "$_rel" ] \
      && [ "$(readlink "$_full")" = "$(up "$_link")$_o/$_link" ] && continue
    echo "$_link is owned by $_o"
  done
}
place() {
  printf '%s\n' "$2" | while IFS="	" read -r _link _rel; do
    [ -n "$_link" ] || continue
    mkdir -p "$MG/${_link%/*}"
    rm -f "$MG/$_link"
    ln -s "$(up "$_link")$1/$_rel" "$MG/$_link"
  done
}
farm_dirs() {
  printf '%s\n' bin sbin
  for _d in "$MG"/share/man/man*; do
    if [ -d "$_d" ]; then printf 'share/man/%s\n' "$(basename "$_d")"; fi
  done
}
unlink_product() {
  farm_dirs | while IFS= read -r _d; do
    for _l in "$MG/$_d"/*; do
      if [ -L "$_l" ] && [ "$(owner "$_l")" = "$1" ]; then rm -f "$_l"; fi
    done
  done
}
unlink_bare_of_group() {
  _bare=""
  for _o in $(installed); do
    [ "$(group_of "$_o")" = "$1" ] || continue
    _rels="$(exports "$_o")" || exit 1
    while IFS= read -r _rel; do
      [ -z "$_rel" ] || _bare="$_bare$_o	$_rel
"
    done <<EOF
$_rels
EOF
  done
  while IFS="	" read -r _o _rel; do
    [ -n "$_rel" ] || continue
    if [ -L "$MG/$_rel" ] && [ "$(owner "$MG/$_rel")" = "$_o" ]; then rm -f "$MG/$_rel"; fi
  done <<EOF
$_bare
EOF
}

do_link() {
  need_product "$1"
  _g="$(group_of "$1")"; _s="$(selection "$_g")"
  if [ -z "$_s" ] || [ ! -f "$(manifest "$_s")" ]; then _s="$1"; fi
  _mode=versioned; [ "$_s" = "$1" ] && _mode=bare
  _plan="$(plan_links "$1" "$_mode")" || exit 1
  _bad="$(refusals "$1" "$_plan")"
  [ -z "$_bad" ] || die "refusing to link $1: $(printf '%s' "$_bad" | tr '\n' ';')"
  if [ "$_s" = "$1" ]; then set_selection "$_g" "$1"; fi
  place "$1" "$_plan"
}
do_unlink() { need_product "$1"; unlink_product "$1"; }
do_select() {
  valid "$1" || die "not a group name: '$1'" 2
  if [ -z "${2:-}" ]; then selection "$1"; return 0; fi
  need_product "$2"
  [ "$(group_of "$2")" = "$1" ] || die "$2 is in group $(group_of "$2"), not $1"
  _plan="$(plan_links "$2" bare)" || exit 1
  _bad="$(refusals "$2" "$_plan")"
  [ -z "$_bad" ] || die "refusing to select $2: $(printf '%s' "$_bad" | tr '\n' ';')"
  unlink_bare_of_group "$1"
  set_selection "$1" "$2"
  place "$2" "$_plan"
}
do_list() {
  installed | while IFS= read -r _p; do
    _g="$(group_of "$_p")"; _l="$(mf "$_p" line)"
    _mark=""; [ "$(selection "$_g")" = "$_p" ] && _mark=selected
    printf '%s %s %s %s %s\n' "$_p" "$_g" "${_l:--}" "$(mf "$_p" version)" "$_mark" | sed 's/ *$//'
  done
}

do_check() {
  _n=0
  for _d in $(farm_dirs); do
    for _l in "$MG/$_d"/*; do
      [ -L "$_l" ] || continue
      if [ ! -e "$_l" ]; then echo "mavergreen: dangling link ${_l#"$MG/"}" >&2; _n=$((_n + 1)); continue; fi
      _o="$(owner "$_l")"
      [ -f "$(manifest "$_o")" ] || { echo "mavergreen: ${_l#"$MG/"} points into $_o, which has no manifest" >&2; _n=$((_n + 1)); }
    done
  done
  for _p in $(installed); do
    [ "$(mf "$_p" product)" = "$_p" ] || { echo "mavergreen: $_p's manifest names product '$(mf "$_p" product)'" >&2; _n=$((_n + 1)); }
    _mode=versioned; [ "$(selection "$(group_of "$_p")")" = "$_p" ] && _mode=bare
    _pl="$(plan_links "$_p" "$_mode")" || { _n=$((_n + 1)); continue; }
    _missing="$(printf '%s\n' "$_pl" | while IFS="	" read -r _link _rel; do
      [ -n "$_link" ] || continue
      [ -L "$MG/$_link" ] && [ "$(owner "$MG/$_link")" = "$_p" ] || echo "$_link"; done)"
    [ -z "$_missing" ] || { echo "mavergreen: $_p is missing links: $(printf '%s' "$_missing" | tr '\n' ' ')" >&2; _n=$((_n + 1)); }
    if [ -f "$MG/var/system-replace/$_p/.replaced" ]; then need_pb check; _n=$((_n + $(replace_drift "$_p"))); fi
  done
  [ "$_n" -eq 0 ]
}
need_pb() { [ -z "$SD" ] || die "$1 reads the manifest's :replaces dict, which needs $PB; stevedore reads only scalars"; }
replaces() {
  "$PB" -c "Print :replaces" "$(manifest "$1")" 2>/dev/null \
    | sed -n 's/^[[:space:]]*\(\/[^ =]*\) = \(.*\)$/\1	\2/p'
}
replace_shape_ok() {
  case "$1" in /*) : ;; *) return 1 ;; esac
  case "/$1/" in *"/./"*|*"/../"*) return 1 ;; esac
  case "$2" in ''|/*) return 1 ;; esac
  case "/$2/" in *"/./"*|*"/../"*) return 1 ;; esac
  return 0
}
owns_replace_link() {
  if [ -L "$1" ]; then
    case "$(readlink "$1")" in
      "$2"*) return 0 ;;
    esac
  fi
  return 1
}
is_real_dir() {
  [ -d "$1" ] || return 1
  [ ! -L "$1" ]
}
norm_abs() {
  _na="$(printf '%s' "$1" | sed -e 's|//*|/|g')"
  while [ "$_na" != / ] && [ "${_na%/}" != "$_na" ]; do _na="${_na%/}"; done
  printf '%s\n' "$_na"
}
# spec: tests/mavergreen-helper-test.sh -- collapse //, /./, and /../ even when directories do not exist yet.
lex_abs() {
  _la_in="$(norm_abs "$1")"
  case "$_la_in" in /*) ;; *) _la_in="/$_la_in" ;; esac
  _la_out=""
  _la_rest="${_la_in#/}"
  while [ -n "$_la_rest" ]; do
    case "$_la_rest" in
      */*) _la_seg="${_la_rest%%/*}"; _la_rest="${_la_rest#*/}" ;;
      *) _la_seg="$_la_rest"; _la_rest="" ;;
    esac
    case "$_la_seg" in
      ''|.) continue ;;
      ..)
        case "$_la_out" in
          */*) _la_out="${_la_out%/*}" ;;
          *) _la_out="" ;;
        esac ;;
      *) _la_out="${_la_out}/$_la_seg" ;;
    esac
  done
  printf '%s\n' "${_la_out:-/}"
}
is_mavergreen_symlink() {
  _ims_cur="$1"
  _ims_rl="$2"
  _ims_mg_norm="$(lex_abs "$MG")"
  _ims_mg_real="$(phys_path "$MG" 2>/dev/null || printf '%s' "$_ims_mg_norm")"
  case "$_ims_rl" in
    /*)
      _ims_cand="$(lex_abs "$_ims_rl")"
      case "$_ims_cand" in
        /usr/local/mavergreen/*|"$_ims_mg_norm"/*|"$_ims_mg_real"/*) return 0 ;;
      esac
      _ims_rcand="$(lex_abs "$R$_ims_cand")"
      case "$_ims_rcand" in
        "$_ims_mg_norm"/*|"$_ims_mg_real"/*) return 0 ;;
      esac
      return 1 ;;
    *)
      _ims_base="$(dirname "$_ims_cur")"
      _ims_cand="$(lex_abs "$_ims_base/$_ims_rl")"
      case "$_ims_cand" in
        /usr/local/mavergreen/*|"$_ims_mg_norm"/*|"$_ims_mg_real"/*) return 0 ;;
      esac
      _ims_pbase="$(phys_path "$_ims_base" 2>/dev/null || printf '%s' "$_ims_base")"
      _ims_pcand="$(lex_abs "$_ims_pbase/$_ims_rl")"
      case "$_ims_pcand" in
        /usr/local/mavergreen/*|"$_ims_mg_norm"/*|"$_ims_mg_real"/*) return 0 ;;
      esac
      return 1 ;;
  esac
}
entry_target() {
  _et_want="$(lex_abs "$2")"
  printf '%s\n' "$1" | while IFS="	" read -r _et_abs _et_rel; do
    [ -n "$_et_abs" ] || continue
    if [ "$(lex_abs "$_et_abs")" = "$_et_want" ]; then
      printf '%s\n' "$_et_rel"
      break
    fi
  done
}
check_foreign_replace_claims() {
  _cf_self="$1"
  _cf_entries="$2"
  _cf_root="$MG/var/system-replace"
  [ -e "$_cf_root" ] || [ -L "$_cf_root" ] || return 0
  [ ! -L "$_cf_root" ] || die "refusing system-replace for $_cf_self -- $_cf_root is a symlink"
  [ -d "$_cf_root" ] || die "refusing system-replace for $_cf_self -- $_cf_root is not a directory"
  [ -r "$_cf_root" ] && [ -x "$_cf_root" ] || die "refusing system-replace for $_cf_self -- $_cf_root is unreadable"
  _cf_claims=""
  _cf_nl="$(printf '\nx')"; _cf_nl="${_cf_nl%x}"
  for _cf_od in "$_cf_root"/*; do
    [ -e "$_cf_od" ] || [ -L "$_cf_od" ] || continue
    _cf_other="${_cf_od##*/}"
    [ "$_cf_other" != "$_cf_self" ] || continue
    [ ! -L "$_cf_od" ] || die "refusing system-replace for $_cf_self -- foreign replacement path $_cf_od is a symlink"
    [ -d "$_cf_od" ] || die "refusing system-replace for $_cf_self -- foreign replacement path $_cf_od is not a directory"
    _cf_mark="$_cf_od/.replaced"
    [ ! -L "$_cf_mark" ] || die "refusing system-replace for $_cf_self -- foreign marker $_cf_mark is a symlink"
    if [ -e "$_cf_mark" ]; then
      [ -f "$_cf_mark" ] && [ -r "$_cf_mark" ] || die "refusing system-replace for $_cf_self -- foreign marker $_cf_mark is unreadable"
      while IFS= read -r _cf_line || [ -n "$_cf_line" ]; do
        [ -n "$_cf_line" ] || continue
        replace_shape_ok "$_cf_line" x \
          || die "refusing system-replace for $_cf_self -- foreign marker $_cf_mark has malformed entry '$_cf_line'"
        _cf_claims="${_cf_claims}$(lex_abs "$_cf_line")	$_cf_other${_cf_nl}"
      done < "$_cf_mark"
    fi
    _cf_saved="$(cd "$_cf_od" 2>/dev/null && find . -mindepth 1 \( -type f -o -type l \) ! -path ./.replaced 2>/dev/null)" \
      || die "refusing system-replace for $_cf_self -- cannot inspect foreign backup directory $_cf_od"
    while IFS= read -r _cf_rp; do
      _cf_rp="${_cf_rp#./}"
      [ -n "$_cf_rp" ] || continue
      _cf_claims="${_cf_claims}$(lex_abs "/$_cf_rp")	$_cf_other${_cf_nl}"
    done <<EOF
$_cf_saved
EOF
    _cf_mf="$(manifest "$_cf_other")"
    if [ -f "$_cf_mf" ] || [ -L "$_cf_mf" ]; then
      [ ! -L "$_cf_mf" ] && [ -r "$_cf_mf" ] || die "refusing system-replace for $_cf_self -- foreign manifest $_cf_mf is unreadable or a symlink"
      "$PB" -c "Print" "$_cf_mf" >/dev/null 2>&1 \
        || die "refusing system-replace for $_cf_self -- foreign manifest $_cf_mf cannot be parsed"
      _cf_re="$(replaces "$_cf_other")"
      while IFS="	" read -r _cf_ra _; do
        [ -n "$_cf_ra" ] || continue
        _cf_claims="${_cf_claims}$(lex_abs "$_cf_ra")	$_cf_other${_cf_nl}"
      done <<EOF
$_cf_re
EOF
    fi
  done
  while IFS="	" read -r _cf_abs _; do
    [ -n "$_cf_abs" ] || continue
    _cf_norm="$(lex_abs "$_cf_abs")"
    _cf_owner="$(printf '%s' "$_cf_claims" | while IFS="	" read -r _cf_p _cf_o; do
      if [ "$_cf_p" = "$_cf_norm" ]; then printf '%s\n' "$_cf_o"; break; fi
    done)"
    [ -z "$_cf_owner" ] || die "refusing to replace $_cf_abs -- already claimed by $_cf_owner"
  done <<EOF
$_cf_entries
EOF
}
write_replaced_marker() {
  _wm_mark="$1/.replaced"
  [ ! -L "$_wm_mark" ] || die "refusing to write $_wm_mark -- it is a symlink"
  if [ -e "$_wm_mark" ]; then
    [ -f "$_wm_mark" ] && [ -r "$_wm_mark" ] || die "refusing to overwrite unreadable marker $_wm_mark"
  fi
  _wm_tmp="$1/.replaced.new.$$"
  {
    if [ -f "$_wm_mark" ]; then
      while IFS= read -r _wm_l || [ -n "$_wm_l" ]; do
        [ -n "$_wm_l" ] || continue
        lex_abs "$_wm_l"
      done < "$_wm_mark"
    fi
    printf '%s\n' "$2" | while IFS="	" read -r _wm_a _; do
      [ -n "$_wm_a" ] || continue
      lex_abs "$_wm_a"
    done
  } | sort -u > "$_wm_tmp" || { rm -f "$_wm_tmp"; die "could not write $_wm_mark"; }
  mv -f "$_wm_tmp" "$_wm_mark" || { rm -f "$_wm_tmp"; die "could not publish $_wm_mark"; }
}
# spec: tests/system-replace-sha256-test.sh
# The trusted caller authenticates the mapping and serializes access to the
# volume, manifest and inputs. This checks bytes only. TSV, no header:
# absolute target, relative payload, original SHA-256, payload SHA-256.
# Snapshot the mapping once. Unlike replaces(), refuse unparsed dict entries.
expected_replacements() {
  [ -f "$2" ] && [ ! -L "$2" ] || die "expected a regular SHA-256 file: $2"
  tr -d '\000' < "$2" | cmp -s - "$2" || die "invalid SHA-256 file: $2"
  _dict="$("$PB" -c 'Print :replaces' "$(manifest "$1")")" || die "cannot read $1 replacements"
  REPLACE_DICT="$_dict" awk -F '\t' '
    function digest(s) { return length(s) == 64 && s !~ /[^0123456789abcdefABCDEF]/ }
    function invalid() { bad = 1; exit 1 }
    {
      if (NF != 4 || $1 !~ /^\// || $2 == "" || $2 ~ /^\// ||
          $1 ~ /\/\/|\/$|[\001-\037\177]/ || $2 ~ /\/\/|\/$|[\001-\037\177]/ ||
          seen[$1]++ || payload[$2]++ || !digest($3) || !digest($4)) invalid()
      pins[$1] = $2 "\t" tolower($3) "\t" tolower($4)
      path[$1] = $2
    }
    END {
      if (bad || !NR) exit 1
      n = split(ENVIRON["REPLACE_DICT"], lines, "\n")
      if (lines[1] != "Dict {" || lines[n] != "}" || n != NR + 2) exit 1
      for (i = 2; i < n; ++i) {
        line = lines[i]
        sub(/^[ ]*/, "", line)
        sep = index(line, " = ")
        target = substr(line, 1, sep - 1)
        if (!sep || target ~ /[ =]/ || !(target in path) ||
            (":" path[target]) != (":" substr(line, sep + 3))) exit 1
        print target "\t" pins[target]
        delete path[target]
      }
    }
  ' < "$2" || die "invalid SHA-256 rows or mapping differs from $1 replacements"
}
read_replace_entry() {
  if [ -n "$expected" ]; then
    IFS="	" read -r _abs _rel _original _payload
  else
    IFS="	" read -r _abs _rel
  fi
}
check_replace_digest() {
  [ -f "$1" ] && [ ! -L "$1" ] || die "expected a regular file: $1"
  parent_in_root "$1" || die "file parent resolves outside $ROOT: $1"
  _hash="$(shasum -a 256 < "$1")" || die "cannot hash $1"
  [ "${_hash%% *}" = "$2" ] || die "SHA-256 mismatch: $1"
}
check_replace_pair() {
  check_replace_digest "$R$_abs" "$_original"
  check_replace_digest "$MG/$1/$_rel" "$_payload"
}
# Different spellings can name the same file through a parent directory.
# Check only after all paths have passed shape, containment and digest checks.
check_replace_identities() {
  while read_replace_entry; do
    while IFS="	" read -r _other _source _rest; do
      if [ "$R$_abs" -ef "$MG/$1/$_source" ]; then
        die "replacement target $_abs aliases payload $_source"
      fi
      [ "$_abs" != "$_other" ] || continue
      if [ "$R$_abs" -ef "$R$_other" ] || [ "$MG/$1/$_rel" -ef "$MG/$1/$_source" ]; then
        die "replacement entries $_abs and $_other alias the same file"
      fi
    done <<EOF
$_entries
EOF
  done <<EOF
$_entries
EOF
}
do_system_replace() {
  need_product "$1"
  need_pb system-replace
  _pv="$(pl_get "$R/System/Library/CoreServices/SystemVersion.plist" ProductVersion || true)"
  case "$_pv" in
    10.9|10.9.*) : ;;
    *) die "system-replace is 10.9-only; this volume is macOS ${_pv:-unknown}, where /usr/bin belongs to the sealed system volume" ;;
  esac
  _b="$MG/var/system-replace/$1"
  parent_dir_in_root "$_b" || die "refusing system-replace for $1 -- backup parent resolves outside $ROOT"
  [ ! -L "$_b" ] || die "refusing system-replace for $1 -- backup path $_b is a symlink"
  if [ -n "$expected" ]; then
    [ ! -e "$_b" ] || die "expected a fresh replacement batch for $1"
    _entries="$(expected_replacements "$1" "$expected")"
  else
    _entries="$(replaces "$1")"
  fi
  check_foreign_replace_claims "$1" "$_entries"
  while read_replace_entry; do
    [ -n "$_abs" ] || continue
    replace_shape_ok "$_abs" "$_rel" || die "$1 declares an unsafe replaces entry: '$_abs' -> '$_rel'"
    if [ -n "$expected" ]; then
      case "$_abs" in /usr/local/mavergreen/*) die "replacement target overlaps the product store: $_abs" ;; esac
      check_replace_pair "$1"
    fi
    [ -e "$MG/$1/$_rel" ] || die "$1 declares $_abs -> $_rel, but $_rel is not in its tree"
    is_real_dir "$MG/$1/$_rel" \
      && die "$1 declares $_abs -> $_rel, but $_rel is a directory; system-replace swaps files and symlinks only"
    _want="/usr/local/mavergreen/$1/$_rel"; _cur="$R$_abs"
    parent_dir_in_root "$_cur" || die "refusing to replace $_abs -- its parent directory resolves outside $ROOT"
    parent_dir_in_root "$_b$_abs" || die "refusing to back up $_abs -- its backup parent resolves outside $ROOT"
    is_real_dir "$_cur" \
      && die "$1 declares $_abs -> $_rel, but $_abs is a directory; system-replace swaps files and symlinks only"
    if [ -L "$_cur" ]; then
      _rl="$(readlink "$_cur")"
      if [ "$_rl" = "$_want" ]; then continue; fi
      if is_mavergreen_symlink "$_cur" "$_rl"; then
        die "refusing to replace $_abs -- already a symlink into /usr/local/mavergreen/ ($_rl)"
      fi
    fi
    if [ -e "$_b$_abs" ] || [ -L "$_b$_abs" ]; then
      die "$_abs was already saved once and has since changed; run system-restore $1 first"
    fi
  done <<EOF
$_entries
EOF
  if [ -n "$expected" ]; then
    check_replace_identities "$1"
    # From here on even a failed run can leave a marker or moved originals.
    trap 'echo "mavergreen: system-replace may be partial. Inspect $_b and the live targets before retrying." >&2' EXIT
  fi
  mkdir -p "$_b"; write_replaced_marker "$_b" "$_entries"
  while read_replace_entry; do
    [ -n "$_abs" ] || continue
    _want="/usr/local/mavergreen/$1/$_rel"; _cur="$R$_abs"
    if [ -z "$expected" ] && [ -L "$_cur" ] && [ "$(readlink "$_cur")" = "$_want" ]; then continue; fi
    parent_dir_in_root "$_b" || die "refusing system-replace for $1 -- backup parent resolves outside $ROOT"
    [ ! -L "$_b" ] || die "refusing system-replace for $1 -- backup path $_b is a symlink"
    parent_dir_in_root "$_cur" || die "refusing to replace $_abs -- its parent directory resolves outside $ROOT"
    parent_dir_in_root "$_b$_abs" || die "refusing to back up $_abs -- its backup parent resolves outside $ROOT"
    if [ -n "$expected" ]; then
      mkdir -p "$(dirname "$_b$_abs")"
      check_replace_pair "$1"
      [ ! -e "$_b$_abs" ] && [ ! -L "$_b$_abs" ] || die "backup appeared for $_abs"
      mv "$_cur" "$_b$_abs"
    elif [ -e "$_cur" ] || [ -L "$_cur" ]; then
      mkdir -p "$(dirname "$_b$_abs")"; mv "$_cur" "$_b$_abs"
    fi
    mkdir -p "$(dirname "$_cur")"
    if [ -n "$expected" ]; then check_replace_digest "$MG/$1/$_rel" "$_payload"; fi
    ln -s "$_want" "$_cur"
  done <<EOF
$_entries
EOF
  if [ -n "$expected" ]; then trap - EXIT; fi
}
do_system_restore() {
  need_product "$1"
  need_pb system-restore
  _b="$MG/var/system-replace/$1"
  parent_dir_in_root "$_b" || { echo "mavergreen: refusing system-restore for $1 -- backup parent resolves outside $ROOT" >&2; return 1; }
  if [ -L "$_b" ]; then
    echo "mavergreen: refusing system-restore for $1 -- backup path $_b is a symlink" >&2
    return 1
  fi
  _entries="$(replaces "$1")"
  _want_prefix="/usr/local/mavergreen/$1/"
  _rfail=0
  _saved=""
  if [ -d "$_b" ]; then
    _saved="$(cd "$_b" && find . -mindepth 1 \( -type f -o -type l \) ! -path ./.replaced)" \
      || { echo "mavergreen: could not inspect backup directory $_b" >&2; return 1; }
  fi
  while IFS= read -r _relpath; do
    _relpath="${_relpath#./}"
    [ -n "$_relpath" ] || continue
    _abs="/$_relpath"; _cur="$R$_abs"
    if ! replace_shape_ok "$_abs" "$_relpath"; then
      echo "mavergreen: refusing to restore unsafe backup path '$_relpath'" >&2
      return 1
    fi
    if [ -L "$_b$_abs" ] && [ -d "$_b$_abs" ]; then
      echo "mavergreen: refusing to restore $_abs -- backup entry is a symlink to a directory" >&2
      return 1
    fi
    if ! parent_dir_in_root "$_b$_abs"; then
      echo "mavergreen: refusing to restore $_abs -- its backup parent resolves outside $ROOT" >&2
      return 1
    fi
    if ! parent_dir_in_root "$_cur"; then
      echo "mavergreen: refusing to restore $_abs -- its parent directory resolves outside $ROOT" >&2
      return 1
    fi
    _exp_rel="$(entry_target "$_entries" "$_abs")"
    if [ -n "$_exp_rel" ] && [ -L "$_cur" ]; then
      _exp_want="/usr/local/mavergreen/$1/$_exp_rel"
      _actual_rl="$(readlink "$_cur")"
      if [ "$_actual_rl" != "$_exp_want" ] && owns_replace_link "$_cur" "$_want_prefix"; then
        echo "mavergreen: refusing to restore $_abs -- points to $_actual_rl, expected $_exp_want; keeping backup" >&2
        return 1
      fi
    fi
  done <<EOF
$_saved
EOF
  while IFS="	" read -r _abs _rel; do
    [ -n "$_abs" ] || continue
    if [ -e "$_b$_abs" ] || [ -L "$_b$_abs" ]; then continue; fi
    if ! replace_shape_ok "$_abs" "$_rel"; then
      echo "mavergreen: $1's replaces entry '$_abs' -> '$_rel' is unsafe; not touching it" >&2
      return 1
    fi
    _cur="$R$_abs"
    if ! parent_dir_in_root "$_cur"; then
      echo "mavergreen: refusing to remove $_abs -- its parent directory resolves outside $ROOT" >&2
      return 1
    fi
    _exp_want="/usr/local/mavergreen/$1/$_rel"
    if [ -L "$_cur" ]; then
      _actual_rl="$(readlink "$_cur")"
      if [ "$_actual_rl" != "$_exp_want" ] && owns_replace_link "$_cur" "$_want_prefix"; then
        echo "mavergreen: refusing to remove $_abs -- points to $_actual_rl, expected $_exp_want; keeping backup" >&2
        return 1
      fi
    fi
  done <<EOF
$_entries
EOF
  while IFS= read -r _relpath; do
    _relpath="${_relpath#./}"
    [ -n "$_relpath" ] || continue
    _abs="/$_relpath"; _cur="$R$_abs"
    _exp_rel="$(entry_target "$_entries" "$_abs")"
    if [ -n "$_exp_rel" ]; then
      if [ -L "$_cur" ] && [ "$(readlink "$_cur")" = "/usr/local/mavergreen/$1/$_exp_rel" ]; then
        rm -f "$_cur" 2>/dev/null || true
      fi
    elif owns_replace_link "$_cur" "$_want_prefix"; then
      rm -f "$_cur" 2>/dev/null || true
    fi
    if [ -e "$_cur" ] || [ -L "$_cur" ]; then
      echo "mavergreen: $_abs still exists after removing $1's link; keeping the saved original" >&2
      _rfail=1
      continue
    fi
    mkdir -p "$(dirname "$_cur")"
    mv "$_b$_abs" "$_cur" || { echo "mavergreen: could not restore $_abs" >&2; _rfail=1; }
  done <<EOF
$_saved
EOF
  while IFS="	" read -r _abs _rel; do
    [ -n "$_abs" ] || continue
    if [ -e "$_b$_abs" ] || [ -L "$_b$_abs" ]; then continue; fi
    _cur="$R$_abs"
    if [ -L "$_cur" ] && [ "$(readlink "$_cur")" = "/usr/local/mavergreen/$1/$_rel" ]; then
      rm -f "$_cur" || { echo "mavergreen: could not remove $_abs" >&2; _rfail=1; }
    fi
  done <<EOF
$_entries
EOF
  if [ "$_rfail" -eq 0 ]; then rm -rf "$_b"; fi
  [ "$_rfail" -eq 0 ]
}
replace_drift() {
  _msgs="$(replaces "$1" | while IFS="	" read -r _abs _rel; do
    if [ -L "$R$_abs" ] && [ "$(readlink "$R$_abs")" = "/usr/local/mavergreen/$1/$_rel" ]; then :; else
      echo "mavergreen: $_abs is no longer $1's replacement"; fi
  done)"
  if [ -z "$_msgs" ]; then echo 0; return 0; fi
  printf '%s\n' "$_msgs" >&2
  printf '%s\n' "$_msgs" | wc -l | tr -d ' '
}
unload() {
  [ -z "$R" ] || return 0
  command -v launchctl >/dev/null 2>&1 || return 0
  # platform: never unload -w: launchd would keep the label disabled after its plist is gone, and a reinstalled
  #           product's plain load would start nothing
  case "$1" in
    # platform: guarded macOS-only call -- unload returns first unless the root is / and launchctl exists
    Library/LaunchDaemons/*.plist) launchctl unload "/$1" 2>/dev/null || true ;;
    Library/LaunchAgents/*.plist)
      _u="$(stat -f %Su /dev/console 2>/dev/null || echo root)"
      # platform: guarded macOS-only call -- unload returns first unless the root is / and launchctl exists
      [ "$_u" = root ] || sudo -u "$_u" launchctl unload "/$1" 2>/dev/null || true ;;
  esac
}
outside_shape_ok() {
  case "$1" in ''|/*|*/|*//*) return 1 ;; esac
  case "/$1/" in *"/./"*|*"/../"*) return 1 ;; esac
  case "$1" in usr/local/mavergreen|usr/local/mavergreen/*) return 1 ;; esac
  return 0
}
parent_in_root() {
  _pr_dir="$(dirname "$1")"
  [ -d "$_pr_dir" ] || return 2
  _pr_real="$(cd -P "$_pr_dir" 2>/dev/null && pwd -P)" || return 1
  _pr_root="$(cd -P "$R/" 2>/dev/null && pwd -P)" || return 1
  case "$_pr_real/" in "${_pr_root%/}/"*) return 0 ;; esac
  return 1
}
parent_dir_in_root() {
  _pdr_dir="$(dirname "$1")"
  if [ -d "$_pdr_dir" ]; then
    parent_in_root "$1"
    return $?
  fi
  [ ! -L "$_pdr_dir" ] || return 1
  _pdr_p="$_pdr_dir"
  while [ -n "$_pdr_p" ] && [ "$_pdr_p" != / ] && [ ! -d "$_pdr_p" ]; do
    [ ! -L "$_pdr_p" ] || return 1
    case "$_pdr_p" in
      */*) _pdr_p="${_pdr_p%/*}"; [ -n "$_pdr_p" ] || _pdr_p=/ ;;
      *) return 1 ;;
    esac
  done
  _pdr_real="$(cd -P "$_pdr_p" 2>/dev/null && pwd -P)" || return 1
  _pdr_root="$(cd -P "$R/" 2>/dev/null && pwd -P)" || return 1
  case "$_pdr_real/" in "${_pdr_root%/}/"*) return 0 ;; esac
  return 1
}
remove_outside() {
  _full="$R/$1"
  _pi=0; parent_in_root "$_full" || _pi=$?
  [ "$_pi" -ne 2 ] || return 0
  [ "$_pi" -eq 0 ] || { echo "mavergreen: refusing to remove $1 -- its parent directory resolves outside $ROOT" >&2; return 1; }
  if [ -L "$_full" ] || [ -f "$_full" ]; then
    unload "$1"
    rm -f "$_full" || { echo "mavergreen: could not remove $1" >&2; return 1; }
    return 0
  fi
  if [ -d "$_full" ]; then
    case "$(basename "$_full")" in
      *.app|*.kext|*.prefPane|*.plugin|*.bundle|*.framework|*.jdk)
        unload "$1"
        rm -rf "$_full" || { echo "mavergreen: could not remove $1" >&2; return 1; }
        return 0 ;;
      *)
        echo "mavergreen: refusing to remove $1 -- not an app/plugin bundle" >&2
        return 1 ;;
    esac
  fi
  return 0
}
remove_listed() {
  _rl_rc=0
  _rl_entries="$(mf_array "$1" "$2")"
  while IFS= read -r _o; do
    [ -n "$_o" ] || continue
    if outside_shape_ok "$_o"; then
      remove_outside "$_o" || _rl_rc=1
    else
      echo "mavergreen: refusing to remove unsafe $2 path '$_o'" >&2
      _rl_rc=1
    fi
  done <<EOF
$_rl_entries
EOF
  return "$_rl_rc"
}
run_pre_uninstall_hook() {
  _puh="$MG/$1/libexec/mavergreen/pre-uninstall"
  _puh_pi=0; parent_in_root "$_puh" || _puh_pi=$?
  case "$_puh_pi" in
    2) return 0 ;;
    0) ;;
    *) die "refusing to run $1's pre-uninstall hook ($_puh) -- its parent directory resolves outside $ROOT" ;;
  esac
  if [ -L "$_puh" ]; then
    die "refusing to run $1's pre-uninstall hook ($_puh) -- it is a symlink, and a hook is never a link into the payload"
  fi
  [ -e "$_puh" ] || return 0
  [ -x "$_puh" ] \
    || die "$1's pre-uninstall hook ($_puh) exists but is not executable; uninstall stopped, nothing removed"
  _puh_rc=0
  trap : INT
  MAVERGREEN_ROOT="$ROOT" MAVERGREEN_PRODUCT="$1" "$_puh" || _puh_rc=$?
  trap - INT
  _puh_after="${2:-}"
  _puh_note="uninstall stopped, nothing removed"
  if [ "$_puh_after" = after-restore ]; then
    _puh_note="system files were already restored; product not removed"
  fi
  [ "$_puh_rc" -eq 0 ] || {
    if [ "$_puh_rc" -gt 128 ]; then
      die "$1's pre-uninstall hook ($_puh) was cancelled (status $_puh_rc); $_puh_note" "$_puh_rc"
    else
      die "$1's pre-uninstall hook ($_puh) failed (status $_puh_rc); $_puh_note" "$_puh_rc"
    fi
  }
}
phys_path() {
  _pp="$1"; _ps=""
  while [ "${_pp%/}" != "$_pp" ]; do _pp="${_pp%/}"; done
  while [ -n "$_pp" ] && [ ! -d "$_pp" ]; do
    _ps="/${_pp##*/}$_ps"; _pp="${_pp%/*}"
  done
  [ -n "$_pp" ] || _pp=/
  _pd="$(cd -P "$_pp" 2>/dev/null && pwd -P)" || return 1
  printf '%s%s' "${_pd%/}" "$_ps"
}
links_into() {
  _li_links="$(find "$MG/$1" -type l 2>/dev/null)"
  [ -n "$_li_links" ] || return 1
  while IFS= read -r _l; do
    _t="$(readlink "$_l")" || continue
    case "$_t" in /*) ;; *) _t="$(dirname "$_l")/$_t" ;; esac
    _t="$(phys_path "$_t")" || continue
    case "$_t/" in "$2/"*) return 0 ;; esac
  done <<EOL
$_li_links
EOL
  return 1
}
# spec: scripts/stage_product.sh header (--requires-on-host) -- the preinstall takes every arch's entries on a
#       volume other than /, and on / the host's hardware arch; a Linux install takes none of them.
requires_on_host_arch() {
  if [ -n "$R" ]; then echo all; return 0; fi
  [ "$(uname -s)" = Darwin ] || return 0
  slim_host_arch
}
# spec: tests/mavergreen-uninstall-requires-test.sh -- requires_of PRODUCT ARCH prints the SHORT of each
#       `requires` entry and each `requires-on-host` entry for ARCH (all: every one; empty: none); SHORT>=FLOOR is SHORT.
requires_of() {
  for _ro in $(mf_array "$1" requires); do printf '%s\n' "${_ro%%>=*}"; done
  [ -n "$2" ] || return 0
  for _ro in $(mf_array "$1" requires-on-host); do
    case "$2:$_ro" in all:*:*|"${_ro%%:*}:$_ro") _ro="${_ro#*:}"; printf '%s\n' "${_ro%%>=*}" ;; esac
  done
}
# spec: shipyard .superpowers/QUEUE.md "425. `mavergreen uninstall` ignores a manifest's `requires`" -- a product
#       another installed product links into, or whose manifest requires, stays; each dependent is named once.
refuse_if_depended_on() {
  _real="$(phys_path "$MG/$1")" || return 0
  _arch="$(requires_on_host_arch)" || die "cannot tell which requires-on-host entries apply here"
  _deps=""
  for _q in $(installed); do
    [ "$_q" != "$1" ] || continue
    if links_into "$_q" "$_real"; then
      echo "mavergreen: $_q links into $1" >&2; _deps="$_deps $_q"
    elif requires_of "$_q" "$_arch" | grep -qxF -- "$1"; then
      echo "mavergreen: $_q requires $1" >&2; _deps="$_deps $_q"
    fi
  done
  [ -z "$_deps" ] && return 0
  {
    echo "mavergreen: not uninstalling $1 -- the products above depend on it, and would be left broken. Uninstall them first:"
    for _q in $_deps; do echo "sudo mavergreen uninstall $_q"; done
  } >&2
  exit 1
}
is_boot_kext_hook() {
  _bkh="$MG/$1/libexec/mavergreen/pre-uninstall"
  _bkh_pi=0; parent_in_root "$_bkh" || _bkh_pi=$?
  [ "$_bkh_pi" -eq 0 ] || return 1
  [ ! -L "$_bkh" ] && [ -f "$_bkh" ] && [ -x "$_bkh" ] || return 1
  grep -qxF '# spec: shipyard scripts/stage_product.sh --boot-kext -- removes the ids it listed in OSKextSigExceptionList' "$_bkh" 2>/dev/null
}
do_uninstall() {
  need_product "$1"
  if [ -f "$MG/var/system-replace/$1/.replaced" ]; then need_pb "uninstalling a system-replaced product"; fi
  refuse_if_depended_on "$1"
  if is_boot_kext_hook "$1"; then
    if [ -f "$MG/var/system-replace/$1/.replaced" ]; then
      do_system_restore "$1" \
        || die "system-restore failed for $1; uninstall stopped before removing anything else -- fix it, then retry"
      run_pre_uninstall_hook "$1" after-restore
    else
      run_pre_uninstall_hook "$1"
    fi
  else
    run_pre_uninstall_hook "$1"
    if [ -f "$MG/var/system-replace/$1/.replaced" ]; then
      do_system_restore "$1" \
        || die "system-restore failed for $1; uninstall stopped before removing anything else -- fix it, then retry"
    fi
  fi
  _g="$(group_of "$1")"; _id="$(mf "$1" identifier)"
  _failed=0
  unlink_product "$1"
  remove_listed "$1" outside || _failed=1
  remove_listed "$1" generated || _failed=1
  rm -f "$MG/var/mavergreen/slimmed/$1"
  for _d in "$MG/$1" "$MG/var/$1"; do
    _pi=0; parent_in_root "$_d" || _pi=$?
    case "$_pi" in
      0) rm -rf "$_d" || { echo "mavergreen: could not remove $_d" >&2; _failed=1; } ;;
      2) ;;
      *) echo "mavergreen: refusing to remove $_d -- its parent directory resolves outside $ROOT" >&2; _failed=1 ;;
    esac
  done
  if [ "$(selection "$_g")" = "$1" ]; then
    _left="$(for _p in $(installed); do if [ "$(group_of "$_p")" = "$_g" ]; then echo "$_p"; fi; done)"
    if [ -n "$_left" ] && [ "$(printf '%s\n' "$_left" | wc -l | tr -d ' ')" -eq 1 ]; then
      if _pl="$(plan_links "$_left" bare)"; then set_selection "$_g" "$_left"; place "$_left" "$_pl"
      else rm -f "$SEL/$_g"; echo "mavergreen: $_left is left unselected" >&2; _failed=1; fi
    else
      rm -f "$SEL/$_g"
    fi
  fi
  if [ -n "$_id" ] && command -v pkgutil >/dev/null 2>&1; then
    # platform: guarded macOS-only call -- only where command -v finds pkgutil
    pkgutil --volume "$ROOT" --forget "$_id" >/dev/null 2>&1 || true
    _re="^$(printf '%s' "$_id" | sed 's/\./\\./g')\\.part-[0-9]+\$"
    # platform: guarded macOS-only call -- only where command -v finds pkgutil
    for _part in $(pkgutil --volume "$ROOT" --pkgs 2>/dev/null | grep -E "$_re" || true); do
      # platform: guarded macOS-only call -- only where command -v finds pkgutil
      pkgutil --volume "$ROOT" --forget "$_part" >/dev/null 2>&1 || true
    done
  fi
  [ "$_failed" -eq 0 ]
}
slim_host_arch() {
. "$(dirname "$0")/lib/host-arch.sh"
mavergreen_host_arch
}
slim_dir() { printf '%s/var/mavergreen' "$MG"; }
slim_setting() {
  _s="$(cat "$(slim_dir)/slim" 2>/dev/null || true)"
  case "$_s" in
    on|off) printf '%s\tset with mavergreen slim %s\n' "$_s" "$_s" ;;
    *) if [ "$1" = arm64 ]; then printf 'off\tthe default on an arm64 Mac\n'; else printf 'on\tthe default on an x86_64 Mac\n'; fi ;;
  esac
}
slim_hex() {
  od -An -tx1 -j "$2" -N "$3" "$1" 2>/dev/null | tr -d ' \n'
}
slim_glob_match() {
  _gp="$1/"; _pp="$2/"
  while [ -n "$_gp" ] && [ -n "$_pp" ]; do
    _gc="${_gp%%/*}"; _gp="${_gp#*/}"
    _pc="${_pp%%/*}"; _pp="${_pp#*/}"
    case "$_pc" in $_gc) ;; *) return 1 ;; esac
  done
  [ -z "$_gp" ] && [ -z "$_pp" ]
}
slim_is_host_payload() {
  [ -n "$_host" ] || return 1
  printf '%s\n' "$_host" | { while IFS= read -r _g; do
    if slim_glob_match "$_g" "$1"; then exit 0; fi
  done; exit 1; }
}
slim_in_signed_bundle() {
  [ -n "$_signed" ] || return 1
  printf '%s\n' "$_signed" | { while IFS= read -r _d; do
    case "$_d" in .) exit 0 ;; esac
    case "$1" in "$_d"/*) exit 0 ;; esac
  done; exit 1; }
}
slim_arches() {
  _am="$(slim_hex "$1" 0 4)"
  case "$_am" in
    cafebabe)
      _an=$((0x$(slim_hex "$1" 4 4)))
      [ "$_an" -ge 1 ] && [ "$_an" -le 30 ] || return 1
      _ah="$(slim_hex "$1" 8 $((20 * _an)))"
      _ai=0; _al=""
      while [ "$_ai" -lt "$_an" ]; do
        _ac="$(printf '%s' "$_ah" | cut -c$((_ai * 40 + 1))-$((_ai * 40 + 8)))"
        _ao=$((0x$(printf '%s' "$_ah" | cut -c$((_ai * 40 + 17))-$((_ai * 40 + 24)))))
        case "$(slim_hex "$1" "$_ao" 4)" in cffaedfe|cefaedfe) ;; *) return 1 ;; esac
        _al="$_al $_ac"; _ai=$((_ai + 1))
      done
      printf '%s\n' "$_al" | tr ' ' '\n' | sed '/^$/d' | sort -u ;;
    cffaedfe|cefaedfe)
      _ac="$(slim_hex "$1" 4 4)"
      printf '%s%s%s%s\n' "$(printf %s "$_ac" | cut -c7-8)" "$(printf %s "$_ac" | cut -c5-6)" \
        "$(printf %s "$_ac" | cut -c3-4)" "$(printf %s "$_ac" | cut -c1-2)" ;;
    *) return 1 ;;
  esac
}
slim_all_arm64() {
  for _c in $1; do [ "$_c" = 0100000c ] || return 1; done
}
slim_file() {
  _have="$(slim_arches "$1")" || return 0
  if [ "$(slim_hex "$1" 0 4)" != cafebabe ]; then
    [ "$2" = x86_64 ] && [ "$_have" = 0100000c ] || return 0
    rm -f "$1" || die "could not remove $1"
    echo rm; return 0
  fi
  _want=""; _keepargs=""
  if [ "$2" = arm64 ]; then
    case "$_have" in *0100000c*) _want="0100000c"; _keepargs="--arch arm64" ;; esac
  else
    case "$_have" in *01000007*) _want="01000007"; _keepargs="--arch x86_64" ;; esac
    case "$_have" in *00000007*) _want="$_want 00000007"; _keepargs="$_keepargs --arch i386" ;; esac
    _want="$(printf '%s\n' $_want | sort -u)"
  fi
  if [ -z "$_want" ]; then
    [ "$2" = x86_64 ] && slim_all_arm64 "$_have" || return 0
    rm -f "$1" || die "could not remove $1"
    echo rm; return 0
  fi
  [ "$_want" != "$_have" ] || return 0
  _tmp="$1.mavergreen-slim"
  if "${MAVERGREEN_DITTO:-/usr/bin/ditto}" $_keepargs "$1" "$_tmp" && [ -s "$_tmp" ] \
     && [ "$(slim_arches "$_tmp" || :)" = "$_want" ]; then
    mv -f "$_tmp" "$1" || { rm -f "$_tmp"; die "could not thin $1"; }
  else
    rm -f "$_tmp"; die "could not thin $1; it is unchanged"
  fi
  echo thin
}
slim_tree() {
  _host="$(mf_array "$1" slim-host)"
  _lst="$(mktemp "${TMPDIR:-/tmp}/mavergreen-slim.XXXXXX")"
  _signed="$(find "$MG/$1" -type f -name CodeResources -path '*/_CodeSignature/CodeResources' 2>/dev/null \
    | while IFS= read -r _cr; do
        _cr="${_cr#"$MG/$1/"}"
        if [ "$_cr" = _CodeSignature/CodeResources ]; then printf '.\n'; else printf '%s\n' "${_cr%/_CodeSignature/CodeResources}"; fi
      done)"
  find "$MG/$1" -type f -links 1 > "$_lst"
  _cnt=0
  while IFS= read -r _f; do
    _rel="${_f#"$MG/$1/"}"
    if ! slim_is_host_payload "$_rel"; then continue; fi
    if slim_in_signed_bundle "$_rel"; then continue; fi
    _r="$(slim_file "$_f" "$2")" || { rm -f "$_lst"; exit 1; }
    if [ -n "$_r" ]; then _cnt=$((_cnt + 1)); fi
  done < "$_lst"
  rm -f "$_lst"
  printf '%s\n' "$_cnt"
}
slim_apply() {
  need_product "$1"
  _eff="$(slim_setting "$2")"; _eff="${_eff%%	*}"
  if [ "$_eff" = off ]; then rm -f "$(slim_dir)/slimmed/$1"; return 0; fi
  if [ -z "$(mf_array "$1" slim-host)" ]; then echo "mavergreen: $1 declares no host payload; nothing to slim"; return 0; fi
  _mk="$(slim_dir)/slimmed/$1"; _had=0
  [ ! -f "$_mk" ] || _had=1
  mkdir -p "$(slim_dir)/slimmed"; printf '%s\n' "$2" > "$_mk"
  _n="$(slim_tree "$1" "$2")" || exit $?
  if [ "$_n" -eq 0 ] && [ "$_had" -eq 0 ]; then rm -f "$_mk"; fi
  echo "mavergreen: slimmed $_n files in $1 to $2"
}
do_slim() {
  [ $# -ge 1 ] || die "usage: mavergreen slim status|on|off|apply <product>" 2
  if [ -z "${MAVERGREEN_HOST_ARCH:-}" ] && [ "$(uname -s)" != Darwin ]; then die "slimming is for a Mac"; fi
  _ha="$(slim_host_arch)" || exit 2
  _sub="$1"; shift
  case "$_sub" in
    status)
      _st="$(slim_setting "$_ha")"
      printf 'slim: %s, %s\n' "${_st%%	*}" "${_st#*	}" ;;
    on)
      mkdir -p "$(slim_dir)"; printf 'on\n' > "$(slim_dir)/slim"
      pick_reader
      for _p in $(installed); do slim_apply "$_p" "$_ha"; done ;;
    off)
      mkdir -p "$(slim_dir)"; printf 'off\n' > "$(slim_dir)/slim"
      _done="$(ls "$(slim_dir)/slimmed" 2>/dev/null | tr '\n' ' ')"; _done="${_done% }"
      if [ -n "$_done" ]; then echo "mavergreen: slimming is off; reinstall these to restore their other slices: $_done"
      else echo "mavergreen: slimming is off; nothing installed was slimmed"; fi ;;
    apply)
      [ $# -eq 1 ] || die "usage: mavergreen slim apply <product>" 2
      pick_reader
      slim_apply "$1" "$_ha" ;;
    *) die "usage: mavergreen slim status|on|off|apply <product>" 2 ;;
  esac
}
do_version() { printf '%s\n' "$MAVERGREEN_VERSION"; }

cmd="${1:-}"; [ $# -gt 0 ] && shift
case "$cmd" in link|unlink|select|list|check|uninstall|system-replace|system-restore) pick_reader ;; esac
case "$cmd" in
  link) [ $# -eq 1 ] || die "usage: mavergreen link <product>" 2; do_link "$1" ;;
  unlink) [ $# -eq 1 ] || die "usage: mavergreen unlink <product>" 2; do_unlink "$1" ;;
  select) [ $# -ge 1 ] || die "usage: mavergreen select <group> [<product>]" 2; do_select "$@" ;;
  list) do_list ;;
  check) do_check ;;
  uninstall) [ $# -eq 1 ] || die "usage: mavergreen uninstall <product>" 2; do_uninstall "$1" ;;
  system-replace)
    expected=""
    if [ "${1:-}" = --expect-sha256 ]; then
      [ "$#" -eq 3 ] && [ -n "$2" ] || die "usage: mavergreen system-replace --expect-sha256 FILE <product>" 2
      expected="$2"; shift 2
    fi
    [ "$#" -eq 1 ] || die "usage: mavergreen system-replace [--expect-sha256 FILE] <product>" 2
    do_system_replace "$1" ;;
  system-restore) [ $# -eq 1 ] || die "usage: mavergreen system-restore <product>" 2; do_system_restore "$1" ;;
  slim) do_slim "$@" ;;
  version) do_version ;;
  *) die "usage: mavergreen [--root VOLUME] link|unlink|select|list|check|uninstall|system-replace|system-restore|slim|version ..." 2 ;;
esac
