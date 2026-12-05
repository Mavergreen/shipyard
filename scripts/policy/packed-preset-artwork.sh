#!/bin/sh
# platform: host-agnostic
#   usage: packed-preset-artwork.sh VOLUME PRODUCT CONFIG DEVIATION_FACTS
# spec: tests/policy-artifact-preset-source-test.sh -- resolve preset artwork by measured bytes and declared source rather than its name.
set -eu
[ "$#" -eq 4 ] || exit 2
volume=$1;product=$2;config=$3;deviations=$4
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
. "$SELF/deviation-reason.sh"
die() { printf 'packed-preset-artwork: %s\n' "$1" >&2;exit "$2"; }
declaration() {
  LC_ALL=C awk -v key="$1" '
    index($0,key "=")==1 {
      n++;v=substr($0,length(key)+2);sub(/\r$/,"",v);sub(/^[ \t]+/,"",v)
      quote=substr(v,1,1)
      if(quote=="\047" || quote=="\"") {
        v=substr(v,2);end=index(v,quote)
        if(!end || substr(v,end+1)!~/^[ \t]*(#.*)?$/)bad=1
        v=substr(v,1,end-1)
      } else {sub(/[ \t]+#.*/,"",v);sub(/[ \t]+$/,"",v);if(v~/[ \t]/)bad=1}
    }
    END{if(bad || n>1)exit 2;print v}
  ' "$config"
}
vendor_path=$(declaration ICON_GLOB) || die 'cannot read a literal vendor ICON_GLOB' 2
case "$vendor_path" in /*);;*)die 'the vendor ICON_GLOB needs an absolute package path' 2;;esac
fingerprint=$(declaration ICON_URL_FINGERPRINT) || die 'cannot read the recorded vendor image digest' 2
vendor_sha=${fingerprint%% *}
case "$vendor_sha" in sha256:*)vendor_sha=${vendor_sha#sha256:};;*)vendor_sha=;;esac
case "$vendor_sha" in *[!0-9a-f]*)vendor_sha=;;esac
[ "${#vendor_sha}" -eq 64 ] || vendor_sha=
updater=$(sh "$SELF/product-name.sh" updater-app "$product" 2>/dev/null) || updater=
generic=${updater#/}/Contents/Frameworks/Sparkle.framework/Versions/A/Resources/Autoupdate.app/Contents/Resources/AppIcon.icns
w=$(mktemp -d "${TMPDIR:-/tmp}/packed-preset-artwork.XXXXXX")
trap 'rm -rf "$w"' EXIT
find "$volume" \( -type f -o -type l \) -print > "$w/files" || die 'cannot enumerate packaged files' 2
depth() { printf '%s' "$1" | tr -cd / | wc -c | tr -d ' '; }
vendor_depth=$(depth "$vendor_path")
vendor_location() {
  case "$1" in $vendor_path) [ "$(depth "$1")" = "$vendor_depth" ];;*)return 1;;esac
}
unresolved=
while IFS= read -r file;do
  path=${file#"$volume/"}
  product_path=${path#"usr/local/mavergreen/$product/"}
  if vendor_location "/$path" || vendor_location "/$product_path";then
    die "$path ships the declared vendor icon path $vendor_path" 1
  fi
  [ -L "$file" ] && continue
  mime=$(LC_ALL=C file -b --mime-type "$file") || die "cannot identify packaged file $path" 2
  case "$mime" in
    *[!A-Za-z0-9_./+-]*)die "cannot identify packaged file $path" 2;;
    image/*);;
    [a-z]*/*)continue;;
    *)die "cannot identify packaged file $path" 2;;
  esac
  checksum=$(shasum -a 256 < "$file") || die "cannot hash packaged artwork $path" 2
  checksum=${checksum%% *}
  if [ "$checksum" = "$vendor_sha" ];then die "$path ships the measured vendor PNG bytes" 1;fi
  case "$mime" in
    image/x-icns|image/icns)
      [ -z "$updater" ] || [ "$path" != "$generic" ] || continue;;
  esac
  if [ -f "$deviations" ] && shipyard_deviation_reasons "$deviations" preset-authored-art "$path" |
     LC_ALL=C awk -v hash="sha256:$checksum" '
       $1==hash {sub(/^[^ ]+ +/, "");if($0~/[[:alnum:]]/)known=1}
       END{exit !known}
     ';then continue;fi
  [ -n "$unresolved" ] || unresolved=$path
done < "$w/files"
[ -z "$unresolved" ] || die "unresolved preset artwork provenance for $unresolved" 2
