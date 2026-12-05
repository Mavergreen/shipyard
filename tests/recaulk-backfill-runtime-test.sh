#!/bin/sh
# platform: macOS-only -- exercises the pre-system-implementation branches on stock Mavericks
# spec: scripts/policy/explain/backfill-api-behavior.md -- behavior must survive both published library forms.
set -eu
here="$(cd "$(dirname "$0")" && pwd -P)"
case "$(uname -s):$(uname -r)" in
  Darwin:13.*) ;;
  *) echo 'SKIP: Recaulk backfill behavior fixture needs Mavericks'; exit 77 ;;
esac

scripts="$here/../scripts"
w="$(mktemp -d "${TMPDIR:-/tmp}/recaulk-backfill-runtime.XXXXXX")"; trap 'rm -rf "$w"' EXIT
w="$(cd -P "$w" && pwd)"
pin="$(sed -n 's/^RECAULK_VERSION=//p' "$scripts/recaulk.pin")"
[ -n "$pin" ] || exit 1
sh "$scripts/fetch_product_pkg.sh" recaulk "$pin" "$w/product"
repo=$(sh "$scripts/product-name.sh" repo recaulk)
read -r product_identifier product_version package_sha < "$w/product.stamp"
[ "$product_identifier" = dev.mavergreen.recaulk ] && [ "$product_version" = "$pin" ] || exit 1
package="${MAVERGREEN_PKG_CACHE:-$HOME/Library/Caches/mavergreen-pkgs}/$repo/$pin/recaulk-$pin.pkg"
observer=$scripts/policy/recaulk-backfill-behavior.sh
sh "$observer" "$package" "$package_sha" "$w/evidence.tsv"
sh "$scripts/policy/format.sh" validate "$w/evidence.tsv"
awk -F '\t' -v sha="$package_sha" '
  $1=="identity" && $2=="package-sha256" && $3==sha {package++}
  $1=="result" && $2=="backfill-api-behavior" && $3=="pass" {link[$4]++}
  END{exit !(package==1 && link["static"]==1 && link["dylib"]==1)}
' "$w/evidence.tsv"
status=0
sh "$observer" "$package" "$(printf '%064d' 0)" "$w/wrong.tsv" > "$w/wrong.log" 2>&1 || status=$?
[ "$status" = 2 ] && [ ! -e "$w/wrong.tsv" ] && grep -Fq 'package SHA-256 differs' "$w/wrong.log"
echo 'PASS: packaged Recaulk backfills on Mavericks'
