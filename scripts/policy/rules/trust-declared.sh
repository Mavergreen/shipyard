#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-trust-declared-test.sh -- a product declares its trust model in exactly one attested line.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1:-}" = trust-declared ] || exit 2
shift
root=;snapshot=;kind=auto
while [ "$#" -gt 0 ]; do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind)kind=$2;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -r "$snapshot" ] || exit 2
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-trust-declared.XXXXXX");trap 'rm -rf "$w"' EXIT
result() {
 printf 'schema\tshipyard-policy/v1\nresult\ttrust-declared\t%s\tINGREDIENTS.md\t%s\t%s\nend\t1\n' "$@"
}
fix='declare one "- trust: keychain-union: <tracked test>", "- trust: none: <reason>" or "- trust: deviates: <tracked gap>" outside the conformance deviations'
product() {
 [ "$kind" != non-product ] || return 1
 repository=$(sh "$SELF/git-read.sh" "$root" github-repository 2>/dev/null) || return 1
 repository=$(printf '%s\n' "$repository" | tr '[:upper:]' '[:lower:]')
 case "$repository" in mavergreen/*);;*)return 1;;esac
 MAVERGREEN_PRODUCT_NAMES=$SELF/../product-names sh "$SELF/../product-name.sh" shorts "${repository#*/}" > /dev/null 2>&1
}
if ! product;then
 result not-applicable 'no registered product checkout' -
elif ! awk -F '\t' '$1=="subject" && $2=="INGREDIENTS.md" && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
 result fail 'the product tracks no ingredient declarations' "$fix"
elif ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" INGREDIENTS.md "$w/INGREDIENTS.md";then
 result blocked 'ingredient declarations cannot be frozen' 'restore the regular tracked declaration file'
else
 awk '
  /^## / {deviations = ($0 ~ /^## Conformance deviations/)}
  !deviations && /^- *trust *:/ {
   line = $0; sub(/^- *trust *: */, "", line)
   i = index(line, ":"); if (!i) {print "malformed"; next}
   k = substr(line, 1, i - 1); v = substr(line, i + 1)
   sub(/^ +/, "", v); sub(/ +$/, "", v); sub(/ +$/, "", k)
   print k "\t" v
  }' "$w/INGREDIENTS.md" > "$w/declared"
 count=$(awk 'END{print NR}' "$w/declared")
 IFS='	' read -r tkind targ < "$w/declared" || { tkind=;targ=; }
 if [ "$count" = 0 ];then result fail 'the product declares no trust model' "$fix"
 elif [ "$count" != 1 ];then result fail 'the product declares more than one trust model' "$fix"
 elif ! printf '%s\n' "$targ" | grep -q '[A-Za-z0-9]';then result fail 'the trust declaration has no reason or locator' "$fix"
 else
  case "$tkind" in
   none|deviates)result pass "the product attests trust model $tkind" -;;
   keychain-union)
    case "$targ" in /*|../*|*/../*|*/..|*' '*)result fail 'the keychain-union test must be a tracked path in the checkout' "$fix";;
     *)
      if awk -F '\t' -v p="$targ" '$1=="subject" && $2==p && $3=="file" && $7=="tracked" {found=1} END{exit !found}' "$snapshot";then
       result pass "the product attests keychain-union behaviour in $targ" -
      else
       result fail "the keychain-union test $targ is not a tracked file" "$fix"
      fi;;
    esac;;
   *)result fail "the trust model $tkind is not keychain-union, none or deviates" "$fix";;
  esac
 fi
fi
