#!/bin/sh
# platform: host-agnostic
# spec: scripts/shipyard-scaffold.sh -- stage this product with the declared group and a line derived from the root upstream pin.
set -eu
SELF=$(CDPATH='' cd "$(dirname "$0")" && pwd -P)
ROOT=$(CDPATH='' cd "$SELF/.." && pwd -P)
. "$SELF/msc.sh"
for arg in "$@"; do
 case "$arg" in --product|--group|--line|--end)
  echo 'stage-product: the scaffold owns --product, --group and --line' >&2
  exit 2;;
 esac
done
bindings=$(sh "$SHIPYARD/shipyard-scaffold.sh" --line-bindings "$ROOT") || exit 2
IFS=$(printf '\t') read -r product group line repository cap <<EOF
$bindings
EOF
registered_repo=$(sh "$SHIPYARD/product-name.sh" repo "$product") || exit 2
[ "Mavergreen/$registered_repo" = "$repository" ] || {
 echo "stage-product: $product is not registered to $repository" >&2
 exit 2
}
exec sh "$SHIPYARD/stage_product.sh" "$@" --product "$product" --group "$group" --line "$line"
