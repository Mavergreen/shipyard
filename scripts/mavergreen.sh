#!/bin/sh
# platform: host-agnostic -- PlistBuddy reads each manifest where there is one, else stevedore (STEVEDORE, on
#   PATH, or fetch_stevedore.sh beside this script); launchctl runs only for the boot volume, pkgutil only where present
#   usage: mavergreen [--root VOLUME] <command> [args]
#            link <product>               export a product's commands and manpages
#            unlink <product>             remove them (never changes a selection)
#            select <group> [<product>]   show or change which member owns the bare names
#            list                         installed products, groups, lines, selections
#            check                        verify the farm's links and manifests; problems to stderr
#            uninstall <product>          remove it, its farm links, and what its manifest lists as outside or generated
#            system-replace <product>     swap the manifest's :replaces system paths for links into the tree (10.9 only)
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
valid() { case "$1" in ''|-*|*[!a-z0-9-]*|var|bin|sbin|share|mavergreen|system-replace|base) return 1 ;; esac; }
manifest() { printf '%s/%s/mavergreen.plist' "$MG" "$1"; }
# spec: tests/mavergreen-helper-test.sh -- PlistBuddy prints its read error on stdout, so a failed read prints nothing;
#       tests/policy-uninstall-path-types-test.sh -- a value's trailing newlines survive.
pl_get() {
  if [ -z "$SD" ]; then _plv="$("$PB" -c "Print :$2" "$1" 2>/dev/null && printf .)" || return 1
  else _plv="$("$SD" plist get "$1" "$2" 2>/dev/null && printf .)" || return 1; fi
  printf '%s' "${_plv%.}"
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
set_selection() { writable_selection "$1" && mkdir -p "$SEL" && printf '%s\n' "$2" > "$SEL/$1"; }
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
farm_target() { printf '%s%s/%s' "$(up "$1")" "$2" "$3"; }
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
    if ! selected_volume_parent "$_full";then
      echo "$_link has a parent directory that resolves outside $ROOT"
      continue
    fi
    [ -L "$_full" ] || { [ ! -e "$_full" ] || echo "$_link exists and is not a mavergreen link"; continue; }
    _o="$(owner "$_full")"
    _actual="$(readlink "$_full")"
    if [ "$_o" = "$1" ]; then
      [ "$_actual" = "$(farm_target "$_link" "$1" "$_rel")" ] || echo "$_link is not the expected mavergreen link"
      continue
    fi
    if ! valid "$_o" || [ ! -f "$(manifest "$_o")" ];then
      echo "$_link is not a mavergreen link"
      continue
    fi
    [ "$(group_of "$_o")" = "$_g" ] && [ "$_link" = "$_rel" ] \
      && [ "$_actual" = "$(farm_target "$_link" "$_o" "$_rel")" ] && continue
    echo "$_link is owned by $_o"
  done
}
place() {
  printf '%s\n' "$2" | (
    _place_failed=0
    while IFS="	" read -r _link _rel; do
      [ -n "$_link" ] || continue
      if ! selected_volume_parent "$MG/$_link" || ! mkdir -p "$MG/${_link%/*}" || ! rm -f "$MG/$_link" \
        || ! ln -s "$(farm_target "$_link" "$1" "$_rel")" "$MG/$_link"; then
        echo "mavergreen: could not place farm link $_link for $1" >&2
        _place_failed=1
      fi
    done
    exit "$_place_failed"
  )
}
farm_dirs() {
  printf '%s\n' bin sbin
  for _d in "$MG"/share/man/man*; do
    if [ -d "$_d" ]; then printf 'share/man/%s\n' "$(basename "$_d")"; fi
  done
}
unlink_product() {
  farm_dirs | (
    _up_failed=0
    while IFS= read -r _d; do
      for _l in "$MG/$_d"/*; do
        if [ -L "$_l" ] && [ "$(owner "$_l")" = "$1" ]; then
          if ! parent_in_root "$_l"; then
            echo "mavergreen: refusing to unlink $_l -- its parent directory resolves outside $ROOT" >&2
            _up_failed=1
          elif ! rm -f "$_l"; then
            echo "mavergreen: could not unlink $_l" >&2
            _up_failed=1
          fi
        fi
      done
    done
    exit "$_up_failed"
  )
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
    if [ -L "$MG/$_rel" ] && [ "$(readlink "$MG/$_rel")" = "$(farm_target "$_rel" "$_o" "$_rel")" ];then
      selected_volume_parent "$MG/$_rel" || die "refusing to unlink $_rel outside $ROOT"
      rm -f "$MG/$_rel"
    fi
  done <<EOF
$_bare
EOF
}

do_link() {
  need_product "$1"
  _g="$(group_of "$1")"
  valid "$_g" || die "$1 declares an invalid group name: '$_g'"
  _s="$(selection "$_g")"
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
  writable_selection "$1" || return 1
  unlink_bare_of_group "$1"
  set_selection "$1" "$2"
  place "$2" "$_plan"
}
# spec: tests/policy-installed-helper-output-test.sh -- publish inventory only when every installed manifest has all required list fields.
do_list() {
  _products=$(installed) || return 1
  [ -n "$_products" ] || return 0
  _list=$(
    while IFS= read -r _p; do
      valid "$_p" || die "invalid installed product name '$_p'"
      _g="$(group_of "$_p")"; _l="$(mf "$_p" line)"
      _v="$(pl_get "$(manifest "$_p")" version)" || die "cannot read $_p's installed version"
      case "$_v" in (''|*[[:space:]]*) die "$_p's installed version must be a nonempty field";; esac
      case "$_g$_l" in (*[[:space:]]*) die "$_p's group and line must each be a single field";; esac
      _mark=""; [ "$(selection "$_g")" = "$_p" ] && _mark=' selected'
      printf '%s %s %s %s%s\n' "$_p" "$_g" "${_l:--}" "$_v" "$_mark"
    done <<EOF
$_products
EOF
  ) || return 1
  printf '%s\n' "$_list"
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
      [ -L "$MG/$_link" ] && [ "$(readlink "$MG/$_link")" = "$(farm_target "$_link" "$_p" "$_rel")" ] || echo "$_link"; done)"
    [ -z "$_missing" ] || { echo "mavergreen: $_p is missing links: $(printf '%s' "$_missing" | tr '\n' ' ')" >&2; _n=$((_n + 1)); }
    if [ -f "$MG/var/system-replace/$_p/.replaced" ]; then need_pb check; _n=$((_n + $(replace_drift "$_p"))); fi
  done
  [ "$_n" -eq 0 ]
}
need_pb() { [ -z "$SD" ] || die "$1 reads the manifest's :replaces dict, which needs $PB; stevedore reads only scalars"; }
# spec: scripts/policy/explain/system-replace-validated.md -- read all typed dictionary entries before validating filesystem destinations.
replaces() {
  _replacements="$("$PB" -x -c "Print :replaces" "$(manifest "$1")" 2>&1)" || {
    case "$_replacements" in
      *'Does Not Exist') return 0 ;;
      *) printf '%s\n' "$_replacements" >&2; return 1 ;;
    esac
  }
  printf '%s\n' "$_replacements" | LC_ALL=C awk '
    function text(v) {
      gsub(/&lt;/, "<", v); gsub(/&gt;/, ">", v); gsub(/&quot;/, "\"", v)
      gsub(/&apos;/, "\047", v); gsub(/&amp;/, "\\&", v)
      return v
    }
    {sub(/^[ \t]*/, "")}
    /^<\?xml |^<!DOCTYPE plist |^<plist |^<\/plist>$/ {next}
    $0=="<dict>" && !state {state=1; next}
    $0=="<dict/>" && !state {state=2; next}
    $0=="</dict>" && state==1 && key=="" {state=2; next}
    state==1 && key=="" && /^<key>[^<]+<\/key>$/ {
      key=text(substr($0, 6, length($0)-11)); next
    }
    state==1 && key!="" && /^<string>[^<]*<\/string>$/ {
      value=text(substr($0, 9, length($0)-17))
      if(key~/[\001-\037\177]/ || value~/[\001-\037\177]/ || seen[key]++)bad=1
      else printf "%s\t%s\n", key, value
      key=""
      next
    }
    {bad=1}
    END {exit bad || state!=2}'
}
replace_shape_ok() {
  case "$1" in /|*//*) return 1 ;; /*/) return 1 ;; /*) : ;; *) return 1 ;; esac
  case "/$1/" in *"/./"*|*"/../"*) return 1 ;; esac
  case "$2" in ''|/*|*/|*//*) return 1 ;; esac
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
do_system_replace() {
  need_product "$1"
  need_pb system-replace
  _pv="$(pl_get "$R/System/Library/CoreServices/SystemVersion.plist" ProductVersion || true)"
  case "$_pv" in
    10.9|10.9.*) : ;;
    *) die "system-replace is 10.9-only; this volume is macOS ${_pv:-unknown}, where /usr/bin belongs to the sealed system volume" ;;
  esac
  _b="$MG/var/system-replace/$1"
  _entries="$(replaces "$1")" || die "cannot read $1's replaces dictionary"
  [ -n "$_entries" ] || die "$1 has no valid replaces entries"
  _volume="$(CDPATH='' cd -P "$ROOT" && pwd -P)" || return 1
  _volume="${_volume%/}"
  _product_root="$(phys_path "$MG/$1")" || die "cannot resolve $1's product tree"
  case "$_product_root/" in "$_volume/"*) ;; *) die "$1's product tree is outside $ROOT" ;; esac
  path_parent_in_volume "$_b" "$_volume" && [ ! -L "$_b" ] \
    || die "$1's saved replacement state is outside $ROOT"
  _backup_root="$(phys_path "$_b")" || die "cannot resolve $1's saved replacement state"
  while IFS="	" read -r _abs _rel; do
    [ -n "$_abs" ] || continue
    replace_shape_ok "$_abs" "$_rel" || die "$1 declares an unsafe replaces entry: '$_abs' -> '$_rel'"
    _source="$MG/$1/$_rel"
    if [ -L "$_source" ];then
      _resolved="$(dependent_link_target "$_source" "$_volume")" || _resolved=
    else
      _resolved="$(phys_path "$_source")" || _resolved=
    fi
    case "$_resolved/" in
      "$_product_root/"*) ;;
      *) die "$1 declares $_abs -> $_rel, but $_rel resolves outside its tree" ;;
    esac
    [ -e "$_resolved" ] || die "$1 declares $_abs -> $_rel, but $_rel is not in its tree"
    [ -f "$_source" ] || [ -L "$_source" ] \
      || die "$1 declares $_abs -> $_rel, but $_rel is a directory or other unsupported type; system-replace swaps files and symlinks only"
    _want="/usr/local/mavergreen/$1/$_rel"; _cur="$R$_abs"
    path_parent_in_volume "$_cur" "$_volume" \
      || die "$1 declares $_abs -> $_rel, but $_abs resolves outside $ROOT"
    path_parent_in_volume "$_b$_abs" "$_backup_root" \
      || die "$1 declares $_abs -> $_rel, but its backup resolves outside $ROOT"
    if [ -e "$_cur" ] && [ ! -f "$_cur" ] && [ ! -L "$_cur" ];then
      die "$1 declares $_abs -> $_rel, but $_abs is a directory or other unsupported type; system-replace swaps files and symlinks only"
    fi
    if [ -L "$_cur" ] && [ "$(readlink "$_cur")" = "$_want" ]; then continue; fi
    if [ -e "$_b$_abs" ] || [ -L "$_b$_abs" ]; then
      die "$_abs was already saved once and has since changed; run system-restore $1 first"
    fi
  done <<EOF
$_entries
EOF
  mkdir -p "$_b"; : > "$_b/.replaced"
  while IFS="	" read -r _abs _rel; do
    [ -n "$_abs" ] || continue
    _want="/usr/local/mavergreen/$1/$_rel"; _cur="$R$_abs"
    if [ -L "$_cur" ] && [ "$(readlink "$_cur")" = "$_want" ]; then continue; fi
    if [ -e "$_cur" ] || [ -L "$_cur" ]; then
      mkdir -p "$(dirname "$_b$_abs")"; mv "$_cur" "$_b$_abs"
    fi
    mkdir -p "$(dirname "$_cur")"; ln -s "$_want" "$_cur"
  done <<EOF
$_entries
EOF
}
# spec: tests/policy-installed-helper-output-test.sh -- use the physical parent even when the final state directory has not been created.
path_parent_in_volume() {
  _root_parent="$(phys_path "$(dirname "$1")")" || return 1
  case "$_root_parent/" in
    *"/../"*|*"/./"*) return 1 ;;
    "$2/"*) return 0 ;;
    *) return 1 ;;
  esac
}
selected_volume_parent() {
  _selected_root="$(CDPATH='' cd -P "$ROOT" && pwd -P)" || return 1
  path_parent_in_volume "$1" "${_selected_root%/}"
}
writable_state() {
  if ! selected_volume_parent "$2" || [ -L "$2" ];then
    echo "mavergreen: refusing $1 -- its path is a symlink or resolves outside $ROOT" >&2
    return 1
  fi
}
writable_selection() {
  valid "$1" || { echo "mavergreen: invalid selection group '$1'" >&2; return 1; }
  writable_state "selection for $1" "$SEL/$1"
}
do_system_restore() {
  need_product "$1"
  need_pb system-restore
  _b="$MG/var/system-replace/$1"
  [ -e "$_b" ] || [ -L "$_b" ] || return 0
  [ -d "$_b" ] && [ ! -L "$_b" ] && parent_in_root "$_b" \
    || die "refusing to restore $1 from unsafe saved state at $_b"
  _restored_log="$_b/.restored"
  if [ -L "$_restored_log" ] || { [ -e "$_restored_log" ] && [ ! -f "$_restored_log" ]; };then
    die "refusing to restore $1 with unsafe state record $_restored_log"
  fi
  _volume="$(CDPATH='' cd -P "$ROOT" && pwd -P)" || return 1
  _entries="$(replaces "$1")" || die "cannot read $1's replaces dictionary"
  _want_prefix="/usr/local/mavergreen/$1/"
  _rfail=0
  _saved="$(cd "$_b" && find . -mindepth 1 \( -type f -o -type l \) ! -path './.replaced' ! -path './.restored' | sed 's|^\./||')"
  while IFS= read -r _relpath; do
    [ -n "$_relpath" ] || continue
    _abs="/$_relpath"; _cur="$R$_abs"
    if ! path_parent_in_volume "$_cur" "${_volume%/}";then
      echo "mavergreen: refusing to restore $_abs outside the selected volume $ROOT" >&2
      _rfail=1
      continue
    fi
    if owns_replace_link "$_cur" "$_want_prefix"; then rm -f "$_cur" 2>/dev/null || true; fi
    if [ -e "$_cur" ] || [ -L "$_cur" ]; then
      echo "mavergreen: $_abs still exists after removing $1's link; keeping the saved original" >&2
      _rfail=1
      continue
    fi
    if [ ! -f "$_restored_log" ] || ! grep -qxF "$_relpath" "$_restored_log";then
      printf '%s\n' "$_relpath" >> "$_restored_log" || {
        echo "mavergreen: could not record restore of $_abs" >&2
        _rfail=1
        continue
      }
    fi
    if ! mkdir -p "$(dirname "$_cur")" || ! mv "$_b$_abs" "$_cur"; then
      echo "mavergreen: could not restore $_abs" >&2
      _rfail=1
    fi
  done <<EOF
$_saved
EOF
  while IFS="	" read -r _abs _rel; do
    [ -n "$_abs" ] || continue
    if ! replace_shape_ok "$_abs" "$_rel"; then
      echo "mavergreen: $1's replaces entry '$_abs' -> '$_rel' is unsafe; not touching it" >&2
      _rfail=1
      continue
    fi
    if [ -e "$_b$_abs" ] || [ -L "$_b$_abs" ];then continue;fi
    if [ -f "$_restored_log" ] && grep -qxF "${_abs#/}" "$_restored_log";then continue;fi
    _cur="$R$_abs"
    if ! path_parent_in_volume "$_cur" "${_volume%/}";then
      echo "mavergreen: refusing to restore $_abs outside the selected volume $ROOT" >&2
      _rfail=1
    elif owns_replace_link "$_cur" "$_want_prefix"; then
      rm -f "$_cur" || { echo "mavergreen: could not remove $_abs" >&2; _rfail=1; }
    elif [ -e "$_cur" ] || [ -L "$_cur" ];then
      echo "mavergreen: $_abs is no longer $1's replacement; leaving it in place" >&2
      _rfail=1
    fi
  done <<EOF
$_entries
EOF
  [ "$_rfail" -eq 0 ] || return 1
  rm -rf "$_b" || { echo "mavergreen: could not clear restored state at $_b" >&2; return 1; }
}
replace_drift() {
  _entries="$(replaces "$1")" || {
    echo "mavergreen: cannot read $1's replaces dictionary" >&2
    echo 1
    return 0
  }
  _msgs="$(printf '%s\n' "$_entries" | while IFS="	" read -r _abs _rel; do
    [ -n "$_abs" ] || continue
    if [ -L "$R$_abs" ] && [ "$(readlink "$R$_abs")" = "/usr/local/mavergreen/$1/$_rel" ]; then :; else
      echo "mavergreen: $_abs is no longer $1's replacement"; fi
  done)"
  if [ -z "$_msgs" ]; then echo 0; return 0; fi
  printf '%s\n' "$_msgs" >&2
  printf '%s\n' "$_msgs" | wc -l | tr -d ' '
}
manifest_xml() {
  if [ -z "$SD" ]; then "$PB" -x -c Print "$1"; else "$SD" plist xml1 "$1"; fi
}
# spec: tests/policy-uninstall-path-types-test.sh -- both plist readers serialize an ordered array with one tab per XML nesting level.
uninstall_path_types() {
  manifest_xml "$1" > "$3" || return 1
  awk -v key="$2" '
    /^<dict>$/ || /^<dict\/>$/ {root=1}
    pending {
      pending=0
      if($0=="\t<array>") {array=1;next}
      if($0=="\t<array/>")next
      bad=1
    }
    $0=="\t<key>" key "</key>" { if(seen++)bad=1;pending=1;next }
    array && $0=="\t</array>" {array=0;next}
    array && /^\t\t<[a-z]/ {print /^\t\t<string([\/>])/ ? "string" : "invalid"}
    END {exit (!root || pending || array || bad) ? 1 : 0}
  ' "$3"
}
# spec: tests/policy-uninstall-path-types-test.sh -- receipt and selection identifiers must be actual single-line strings.
uninstall_string() (
  xml=$(manifest_xml "$1") || exit 1
  kind_status=0
  printf '%s\n' "$xml" | awk -v key="$2" '
    $0=="<dict>" || $0=="<dict/>" {root=1}
    pending {if($0!~/^\t<string(>|\/>)/)bad=1;pending=0;next}
    $0=="\t<key>" key "</key>" {if(seen++)bad=1;pending=1}
    END {if(!root || pending || bad)exit 1; if(!seen)exit 2}
  ' || kind_status=$?
  [ "$kind_status" = 0 ] || exit "$kind_status"
  newline='
'
  value=$(pl_get "$1" "$2" && printf '.') || exit 1
  case "$value" in *"$newline.") value=${value%"$newline."};; *) exit 1;; esac
  case "$value" in *"$newline"*) exit 1;; esac
  printf '%s' "$value"
)
unload() (
  [ -z "$R" ] || exit 0
  command -v launchctl >/dev/null 2>&1 || exit 0
  job="/$1"
  case "$1" in
    Library/LaunchDaemons/*.plist) set -- launchctl ;;
    Library/LaunchAgents/*.plist)
      if ! user="$(stat -f %Su /dev/console 2>/dev/null)" || [ -z "$user" ];then
        echo "mavergreen: could not identify the console user for $job" >&2
        exit 1
      fi
      [ "$user" != root ] || exit 0
      set -- sudo -u "$user" launchctl ;;
    *) exit 0 ;;
  esac
  label=
  newline='
'
  if [ ! -L "$job" ];then
    label_record="$(pl_get "$job" Label && printf '.')" || label_record=
    case "$label_record" in *"$newline.") label=${label_record%"$newline."} ;; esac
  fi
  case "$label" in
    ''|*[[:space:]]*) echo "mavergreen: cannot read a launchd label from $job" >&2;exit 1 ;;
  esac
  # platform: guarded macOS-only call -- command selection above preserves the console user's launchctl context.
  unload_message="$("$@" unload -w "$job" 2>&1)" || :
  # spec: tests/policy-uninstall-launchd-test.sh -- on Mavericks a job removal error can accompany exit zero.
  # platform: guarded macOS-only call -- query job registration through the same launchctl selection.
  if ! jobs="$("$@" list 2>&1)";then
    echo "mavergreen: could not query launchd after unloading $job" >&2
    [ -z "$jobs" ] || printf '%s\n' "$jobs" >&2
    [ -z "$unload_message" ] || printf '%s\n' "$unload_message" >&2
    exit 1
  fi
  if printf '%s\n' "$jobs" | MAVERGREEN_UNLOAD_LABEL="$label" awk -F '\t' '
    NR==1 {if(NF!=3 || $1!="PID" || $2!="Status" || $3!="Label")bad=1;next}
    NF!=3 || $1!~/^(-|[0-9]+)$/ || $2!~/^(-|-?[0-9]+|[?][?][?])$/ || $3=="" {bad=1;next}
    $3==ENVIRON["MAVERGREEN_UNLOAD_LABEL"] {loaded=1}
    END {exit bad || !NR || loaded}
  ';then exit 0;fi
  echo "mavergreen: could not confirm that launchd unloaded $job ($label)" >&2
  [ -z "$unload_message" ] || printf '%s\n' "$unload_message" >&2
  exit 1
)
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
remove_outside() {
  _full="$R/$1"
  _pi=0; parent_in_root "$_full" || _pi=$?
  [ "$_pi" -ne 2 ] || return 0
  [ "$_pi" -eq 0 ] || { echo "mavergreen: refusing to remove $1 -- its parent directory resolves outside $ROOT" >&2; return 1; }
  if [ -L "$_full" ] || [ -f "$_full" ]; then
    _outside_status=0
    unload "$1" || _outside_status=1
    rm -f "$_full" || { echo "mavergreen: could not remove $1" >&2; return 1; }
    return "$_outside_status"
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
# spec: tests/policy-uninstall-path-types-test.sh -- preserve path bytes and process later valid array entries after an earlier type or removal error.
remove_listed() (
  _rl_tmp=$(mktemp -d "${TMPDIR:-/tmp}/mavergreen-uninstall.XXXXXX") || exit 1
  trap 'rm -rf "$_rl_tmp"' EXIT
  if ! cp "$(manifest "$1")" "$_rl_tmp/manifest"; then
    echo "mavergreen: cannot read the manifest's $2 entries" >&2
    exit 1
  fi
  if ! uninstall_path_types "$_rl_tmp/manifest" "$2" "$_rl_tmp/canonical" > "$_rl_tmp/types"; then
    echo "mavergreen: $2 must be an array in a readable product manifest" >&2
    exit 1
  fi
  _rl_rc=0
  _rl_index=0
  _rl_newline='
'
  while IFS= read -r _rl_type; do
    case "$_rl_type" in
      string)
        if _rl_value=$(pl_get "$_rl_tmp/manifest" "$2:$_rl_index" && printf '.') &&
           [ "${_rl_value%"$_rl_newline."}" != "$_rl_value" ]; then
          _o=${_rl_value%"$_rl_newline."}
          if outside_shape_ok "$_o"; then
            remove_outside "$_o" || _rl_rc=1
          else
            echo "mavergreen: refusing to remove unsafe $2 path '$_o'" >&2
            _rl_rc=1
          fi
        else
          echo "mavergreen: cannot read $2 entry $_rl_index as a path" >&2
          _rl_rc=1
        fi ;;
      *) echo "mavergreen: $2 entry $_rl_index is not a string" >&2;_rl_rc=1 ;;
    esac
    _rl_index=$((_rl_index + 1))
  done < "$_rl_tmp/types"
  exit "$_rl_rc"
)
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
  [ "$_puh_rc" -eq 0 ] || {
    if [ "$_puh_rc" -gt 128 ]; then
      die "$1's pre-uninstall hook ($_puh) was cancelled (status $_puh_rc); uninstall stopped, nothing removed" "$_puh_rc"
    else
      die "$1's pre-uninstall hook ($_puh) failed (status $_puh_rc); uninstall stopped, nothing removed" "$_puh_rc"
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
# spec: scripts/policy/explain/uninstall-dependents.md -- resolve link components even when the final payload path is missing.
volume_link_path() {
  case "$1" in
    "$2"|"$2/"*) printf '%s' "$1" ;;
    "$R") printf '%s' "$2" ;;
    "$R/"*) printf '%s/%s' "$2" "${1#"$R/"}" ;;
    *) printf '%s%s' "$2" "$1" ;;
  esac
}
dependent_link_target() (
  pending="$(readlink "$1")" || exit 1
  case "$pending" in
    /*) pending="$(volume_link_path "$pending" "$2")" ;;
    *) parent="$(CDPATH='' cd -P "$(dirname "$1")" && pwd -P)" || exit 1
       pending="$parent/$pending" ;;
  esac
  resolved=
  hops=0
  while [ -n "$pending" ]; do
    component="${pending%%/*}"
    case "$pending" in
      */*) pending="${pending#*/}" ;;
      *) pending= ;;
    esac
    case "$component" in
      ''|.) continue ;;
      ..) resolved="${resolved%/*}"; continue ;;
    esac
    next="$resolved/$component"
    if [ -L "$next" ]; then
      hops=$((hops + 1))
      [ "$hops" -le 40 ] || exit 1
      target="$(readlink "$next")" || exit 1
      case "$target" in
        /*) target="$(volume_link_path "$target" "$2")"; resolved= ;;
      esac
      pending="$target${pending:+/$pending}"
    else
      resolved="$next"
    fi
  done
  printf '%s' "${resolved:-/}"
)
links_into() {
  [ ! -L "$1" ] || return 1
  for _li_path in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    if [ -L "$_li_path" ]; then
      _li_target="$(dependent_link_target "$_li_path" "$3")" || continue
      case "$_li_target/" in "$2/"*) return 0 ;; esac
    elif [ -d "$_li_path" ] && links_into "$_li_path" "$2" "$3"; then
      return 0
    fi
  done
  return 1
}
refuse_if_depended_on() {
  _real="$(phys_path "$MG/$1")" || return 0
  _volume="$(CDPATH='' cd -P "$ROOT" && pwd -P)" || return 0
  _deps=""
  for _q in $(installed); do
    [ "$_q" != "$1" ] || continue
    if links_into "$MG/$_q" "$_real" "${_volume%/}"; then _deps="$_deps $_q"; fi
  done
  [ -z "$_deps" ] && return 0
  {
    echo "mavergreen: not uninstalling $1 -- other products link into it, and would be left dangling. Uninstall them first:"
    for _q in $_deps; do echo "sudo mavergreen uninstall $_q"; done
  } >&2
  exit 1
}
# spec: scripts/policy/explain/uninstall-complete.md -- forget every matching receipt on this volume even if one operation fails.
forget_receipts() {
  command -v pkgutil >/dev/null 2>&1 || return 0
  case "$1" in
    ''|[!A-Za-z0-9]*|*[!A-Za-z0-9._+-]*)
      echo "mavergreen: missing or invalid installed package identifier for receipt cleanup on $ROOT" >&2
      return 1;;
  esac
  # platform: guarded macOS-only call -- only where command -v finds pkgutil
  _receipts="$(pkgutil --volume "$ROOT" --pkgs)" || {
    echo "mavergreen: could not list package receipts on $ROOT" >&2
    return 1
  }
  _fr_failed=0
  while IFS= read -r _receipt; do
    case "$_receipt" in
      "$1") ;;
      "$1.part-"*)
        case "${_receipt#"$1.part-"}" in ''|*[!0-9]*|0*|1) continue ;; esac ;;
      *) continue ;;
    esac
    # platform: guarded macOS-only call -- only where command -v finds pkgutil
    pkgutil --volume "$ROOT" --forget "$_receipt" >/dev/null || {
      echo "mavergreen: could not forget package receipt $_receipt on $ROOT" >&2
      _fr_failed=1
    }
  done <<EOF
$_receipts
EOF
  return "$_fr_failed"
}
do_uninstall() {
  need_product "$1"
  refuse_if_depended_on "$1"
  run_pre_uninstall_hook "$1"
  if [ -f "$MG/var/system-replace/$1/.replaced" ]; then
    need_pb "uninstalling a system-replaced product"
    do_system_restore "$1" \
      || die "system-restore failed for $1; uninstall stopped before removing anything else -- fix it, then retry"
  fi
  _failed=0
  _uninstall_manifest=$(manifest "$1")
  _group_status=0
  _g=$(uninstall_string "$_uninstall_manifest" group) || _group_status=$?
  case "$_group_status" in 0|2) _g=${_g:-$1};; *) _g=;; esac
  if ! valid "$_g"; then
    echo "mavergreen: cannot reselect after uninstalling $1 because its manifest group is invalid" >&2
    _g=; _failed=1
  fi
  _id=
  if command -v pkgutil >/dev/null 2>&1; then _id=$(uninstall_string "$_uninstall_manifest" identifier) || _id=; fi
  unlink_product "$1" || _failed=1
  remove_listed "$1" outside || _failed=1
  remove_listed "$1" generated || _failed=1
  _marker="$MG/var/mavergreen/slimmed/$1"
  if [ -e "$_marker" ] || [ -L "$_marker" ]; then
    parent_in_root "$_marker" && rm -f "$_marker" || {
      echo "mavergreen: could not remove $_marker safely" >&2
      _failed=1
    }
  fi
  for _d in "$MG/$1" "$MG/var/$1"; do
    _pi=0; parent_in_root "$_d" || _pi=$?
    case "$_pi" in
      0) rm -rf "$_d" || { echo "mavergreen: could not remove $_d" >&2; _failed=1; } ;;
      2) ;;
      *) echo "mavergreen: refusing to remove $_d -- its parent directory resolves outside $ROOT" >&2; _failed=1 ;;
    esac
  done
  if [ -n "$_g" ] && [ "$(selection "$_g")" = "$1" ]; then
    _left="$(for _p in $(installed); do if [ "$(group_of "$_p")" = "$_g" ]; then echo "$_p"; fi; done)"
    if [ -n "$_left" ] && [ "$(printf '%s\n' "$_left" | wc -l | tr -d ' ')" -eq 1 ]; then
      if ! _plan="$(plan_links "$_left" bare)"; then
        rm -f "$SEL/$_g"; echo "mavergreen: $_left is left unselected" >&2; _failed=1
      else
        _bad="$(refusals "$_left" "$_plan")"
        if [ -n "$_bad" ]; then
          printf 'mavergreen: could not select %s:\n%s\n' "$_left" "$_bad" >&2
          _failed=1
        elif ! set_selection "$_g" "$_left" || ! place "$_left" "$_plan"; then
          echo "mavergreen: could not select $_left" >&2
          _failed=1
        fi
      fi
    else
      if ! valid "$_g" || ! writable_selection "$_g" || ! rm -f "$SEL/$_g";then
        echo "mavergreen: could not clear selection for $_g" >&2
        _failed=1
      fi
    fi
  fi
  forget_receipts "$_id" || _failed=1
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
# spec: scripts/policy/explain/slim-exclusions.md -- a matching magic prefix alone is insufficient to treat data as Mach-O.
slim_thin_arch() {
  _sth="$(slim_hex "$1" "$2" 32)"
  case "$_sth" in
    cffaedfe*) [ "${#_sth}" -eq 64 ] || return 1 ;;
    cefaedfe*) [ "${#_sth}" -ge 56 ] || return 1 ;;
    *) return 1 ;;
  esac
  _stcpu="$(printf '%s' "$_sth" | cut -c9-16)"
  printf '%s%s%s%s\n' "$(printf '%s' "$_stcpu" | cut -c7-8)" "$(printf '%s' "$_stcpu" | cut -c5-6)" \
    "$(printf '%s' "$_stcpu" | cut -c3-4)" "$(printf '%s' "$_stcpu" | cut -c1-2)"
}
slim_arches() {
  _am="$(slim_hex "$1" 0 4)"
  case "$_am" in
    cafebabe)
      _an_bytes="$(slim_hex "$1" 4 4)"
      [ "${#_an_bytes}" -eq 8 ] || return 1
      _an=$((0x$_an_bytes))
      [ "$_an" -ge 1 ] && [ "$_an" -le 30 ] || return 1
      _ah="$(slim_hex "$1" 8 $((20 * _an)))"
      [ "${#_ah}" -eq "$((40 * _an))" ] || return 1
      _ai=0; _al=""
      while [ "$_ai" -lt "$_an" ]; do
        _ac="$(printf '%s' "$_ah" | cut -c$((_ai * 40 + 1))-$((_ai * 40 + 8)))"
        _ao=$((0x$(printf '%s' "$_ah" | cut -c$((_ai * 40 + 17))-$((_ai * 40 + 24)))))
        [ "$_ao" -ge "$((8 + 20 * _an))" ] || return 1
        [ "$(slim_thin_arch "$1" "$_ao")" = "$_ac" ] || return 1
        _al="$_al $_ac"; _ai=$((_ai + 1))
      done
      printf '%s\n' "$_al" | tr ' ' '\n' | sed '/^$/d' | sort -u ;;
    cffaedfe|cefaedfe) slim_thin_arch "$1" 0 ;;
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
  _signed="$(find "$MG/$1" \( -type f -o -type l \) -path '*/_CodeSignature/CodeResources' 2>/dev/null \
    | while IFS= read -r _cr; do
        _bundle="${_cr#"$MG/$1/"}"
        case "$_bundle" in
          (_CodeSignature/CodeResources|Contents/_CodeSignature/CodeResources) _bundle=. ;;
          (*/Contents/_CodeSignature/CodeResources) _bundle="${_bundle%/Contents/_CodeSignature/CodeResources}" ;;
          (*.framework/Versions/*/_CodeSignature/CodeResources) _bundle="${_bundle%/Versions/*}" ;;
          (*) _bundle="${_bundle%/_CodeSignature/CodeResources}" ;;
        esac
        printf '%s\n' "$_bundle"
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
  _mk="$(slim_dir)/slimmed/$1"
  if [ "$_eff" = off ]; then writable_state "$1's slim marker" "$_mk" && rm -f "$_mk"; return; fi
  if [ -z "$(mf_array "$1" slim-host)" ]; then echo "mavergreen: $1 declares no host payload; nothing to slim"; return 0; fi
  [ ! -L "$MG/$1" ] && selected_volume_parent "$MG/$1" || die "refusing to slim $1 outside $ROOT"
  writable_state "$1's slim marker" "$_mk" || return 1
  _had=0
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
      writable_state "slim setting" "$(slim_dir)/slim" || return 1
      mkdir -p "$(slim_dir)"; printf 'on\n' > "$(slim_dir)/slim"
      pick_reader
      for _p in $(installed); do slim_apply "$_p" "$_ha"; done ;;
    off)
      writable_state "slim setting" "$(slim_dir)/slim" || return 1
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
  system-replace) [ $# -eq 1 ] || die "usage: mavergreen system-replace <product>" 2; do_system_replace "$1" ;;
  system-restore) [ $# -eq 1 ] || die "usage: mavergreen system-restore <product>" 2; do_system_restore "$1" ;;
  slim) do_slim "$@" ;;
  version) do_version ;;
  *) die "usage: mavergreen [--root VOLUME] link|unlink|select|list|check|uninstall|system-replace|system-restore|slim|version ..." 2 ;;
esac
