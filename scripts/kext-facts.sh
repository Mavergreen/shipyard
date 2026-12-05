#!/bin/sh
# platform: host-agnostic -- stevedore reads each kext's Info.plist
#   usage: kext-facts.sh PKG [--root DIR] [--scripts DIR | --component DIR]...
#          Emits artifact-facts.sh's kext records for one pkg, read from what it ships:
#            kext <pkg> <path> <CFBundleIdentifier> boot|library   one per kext a payload installed at "/"
#                                                                   (DIR) carries, %20-encoded; library when
#                                                                   it declares OSBundleCompatibleVersion and
#                                                                   no IOKitPersonalities, so it loads only as
#                                                                   another kext's dependency
#            kext-exception <pkg> <id>                             one per id stage_product.sh --boot-kext's
#                                                                   generated postinstall lists
#            kext-script <pkg> <script>                           one per readable pre/postinstall scanned
#            excludelist-script <pkg> <script>                     a pre/postinstall that names
#                                                                   AppleKextExcludeList or
#                                                                   OSKextSigExceptionList other than through
#                                                                   that generated block
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "Kexts that load at boot"
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
. "$SELF/lib/kext-postinstall.sh"
pkg="${1:?kext-facts: pkg name required}"; shift
roots=""; scripts=""; components=""
nl='
'
while [ $# -gt 0 ]; do
  case "$1" in
    --root) [ $# -ge 2 ] || { echo "kext-facts: --root needs a value" >&2; exit 2; }; roots="$roots$2$nl"; shift 2 ;;
    --scripts) [ $# -ge 2 ] || { echo "kext-facts: --scripts needs a value" >&2; exit 2; }; scripts="$scripts$2$nl"; shift 2 ;;
    --component) [ $# -ge 2 ] || { echo "kext-facts: --component needs a value" >&2; exit 2; }; components="$components$2$nl"; shift 2 ;;
    *) echo "kext-facts: unknown option $1" >&2; exit 2 ;;
  esac
done
scratch=$(mktemp -d "${TMPDIR:-/tmp}/kext-facts.XXXXXX");trap 'rm -rf "$scratch"' EXIT
: > "$scratch/kexts"
enc() { sed -e 's/%/%25/g' -e 's/ /%20/g'; }
_ifs="$IFS"; IFS="$nl"
for r in $roots; do
  IFS="$_ifs"
  [ -n "$r" ] || continue
  if [ -z "${STEVEDORE:-}" ]; then STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")"; export STEVEDORE; fi
  ( cd "$r" && find . -type d -name '*.kext' ) > "$scratch/paths" || exit 1
  LC_ALL=C sort "$scratch/paths" > "$scratch/sorted" || exit 1
  while IFS= read -r k; do
    k=${k#./}
    ip="$r/$k/Contents/Info.plist"
    [ -f "$ip" ] || ip="$r/$k/Info.plist"
    id="$("$STEVEDORE" plist get "$ip" CFBundleIdentifier 2>/dev/null || echo none)"
    how=boot
    if "$STEVEDORE" plist has "$ip" OSBundleCompatibleVersion 2>/dev/null \
      && ! "$STEVEDORE" plist has "$ip" IOKitPersonalities 2>/dev/null; then how=library; fi
    id=$(printf '%s' "${id:-none}" | tr -s '[:space:]' '_')
    printf '%s %s\n' "$id" "$k" >> "$scratch/kexts"
    printf 'kext %s %s %s %s\n' "$pkg" "$(printf '%s' "$k" | enc)" "$id" "$how"
  done < "$scratch/sorted"
  IFS="$nl"
done
IFS="$_ifs"

generated_block() (
  IFS= read -r product < "$scratch/product" || exit 1
  [ -s "$scratch/entries" ] || exit 1
  while read -r id path; do
    case "$path" in
      ''|/*|*"'"*|*'"'*|*'$'*|*'`'*|*'\'*) exit 1;;
    esac
    case "/$path/" in *//*|*/./*|*/../*) exit 1;; esac
    if [ -n "$roots" ];then
      grep -qxF -e "$id $path" "$scratch/kexts" || exit 1
    fi
  done < "$scratch/entries"
  shipyard_kext_postinstall "$product" < "$scratch/entries" > "$scratch/expected" || exit 1
  cmp -s "$scratch/block" "$scratch/expected" || exit 1
  if [ -n "$roots" ]; then
    helper_count=0
    IFS="$nl"
    for root in $roots; do
      helper="$root/usr/local/mavergreen/$product/libexec/mavergreen/kext-sig-exception"
      if [ -e "$helper" ] || [ -L "$helper" ];then
        [ -f "$helper" ] && [ ! -L "$helper" ] && cmp -s "$helper" "$SELF/kext_sig_exception.sh" || exit 1
        helper_count=$((helper_count+1))
      fi
    done
    [ "$helper_count" -eq 1 ] || exit 1
  fi
)

scan_script() (
    s=$1; path=$2
    [ -f "$path" ] && [ ! -L "$path" ] || exit 1
    for f in product entries block touched;do : > "$scratch/$f";done
    LC_ALL=C awk -v script="$s" -v temp="$scratch" '
      script == "postinstall" && !seen && /^_kx="\$ROOT\/usr\/local\/mavergreen\/[a-z0-9-]+\/libexec\/mavergreen\/kext-sig-exception"$/ {
        split($0, parts, "/"); print parts[5] > (temp "/product"); in_block=seen=1
      }
      in_block {
        print > (temp "/block")
        if(/^  _kv=/) {
          path=$0
          sub(/^.* "\$ROOT\//,"",path)
          sub(/\/Contents\/Info\.plist" 2>.*$/,"",path)
        }
        if(/^  if \[ -n "\$_kv" \] && sh "\$_kx" add "\$_kl" [A-Za-z0-9._-]+ "\$_kv"; then /) {
          print $11, path > (temp "/entries"); path=""
        }
        if($0=="unset _kx _kl _kv _kx_added")in_block=0
        next
      }
      /AppleKextExcludeList|OSKextSigExceptionList/ {print 1 > (temp "/touched")}
    ' "$path" || exit 1
    if [ -s "$scratch/product" ];then
      if generated_block;then
        awk -v package="$pkg" '{print "kext-exception", package, $1}' "$scratch/entries" || exit 1
      else
        printf '1\n' > "$scratch/touched"
      fi
    fi
    printf 'kext-script %s %s\n' "$pkg" "$s"
    if [ -s "$scratch/touched" ];then printf 'excludelist-script %s %s\n' "$pkg" "$s";fi
)

scan_component() (
  component=$1
  if command -v python3 >/dev/null 2>&1;then xml_python=python3
  elif command -v python >/dev/null 2>&1;then xml_python=python
  else echo 'kext-facts: cannot read PackageInfo scripts without Python' >&2;exit 1;fi
  "$xml_python" "$SELF/policy/package-script-paths.py" "$component/PackageInfo" > "$scratch/script-paths" || exit 1
  [ -s "$scratch/script-paths" ] || exit 0
  directory=$component/Scripts
  [ ! -L "$directory" ] || exit 1
  if [ -f "$directory" ];then
    gzip -dc "$directory" > "$scratch/scripts.cpio" || exit 1
    directory=$(mktemp -d "$scratch/scripts.XXXXXX") || exit 1
    (cd "$directory" && cpio -id < "$scratch/scripts.cpio" 2>/dev/null) || exit 1
  fi
  directory=$(CDPATH='' cd -P "$directory" && pwd -P) || exit 1
  tab=$(printf '\t')
  while IFS="$tab" read -r phase relative;do
    script_path=$directory/$relative
    parent=$(CDPATH='' cd -P "$(dirname "$script_path")" && pwd -P) || exit 1
    case "$parent/" in "$directory/"*) ;; *) exit 1;; esac
    scan_script "$phase" "$script_path" || exit 1
  done < "$scratch/script-paths"
)

IFS="$nl"
for d in $scripts; do
  IFS="$_ifs"
  [ -n "$d" ] || continue
  for s in preinstall postinstall; do
    [ -e "$d/$s" ] || [ -L "$d/$s" ] || continue
    scan_script "$s" "$d/$s" || exit 1
  done
  IFS="$nl"
done
for component in $components;do
  IFS="$_ifs"
  scan_component "$component" || { echo "kext-facts: cannot read selected installer scripts in $component" >&2;exit 1; }
  IFS="$nl"
done
IFS="$_ifs"
exit 0
