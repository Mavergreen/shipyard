#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-self-policy-test.sh -- apply same-source checkout gate evidence when evaluating Shipyard itself.
set -eu
LC_ALL=C;export LC_ALL
SELF=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "${1-}" = self-policy-tested ] || exit 2
shift
root=;snapshot=
while [ "$#" -gt 0 ];do
 [ "$#" -ge 2 ] || exit 2
 case "$1" in --root)root=$2;;--snapshot)snapshot=$2;;--kind):;;*)exit 2;;esac
 shift 2
done
[ -d "$root" ] && [ -f "$snapshot" ] || exit 2
root=$(CDPATH='' cd "$root" && pwd -P)
sh "$SELF/format.sh" validate "$snapshot" || exit 2
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-self-checkout.XXXXXX");trap 'rm -rf "$w"' EXIT
field() { printf '%s' "$1" | sh "$SELF/format.sh" encode; }
result() {
 printf 'schema\tshipyard-policy/v1\nresult\tself-policy-tested\t%s\t%s\t%s\t%s\nend\t1\n' \
  "$1" "$(field "$2")" "$(field "$3")" "$(field "$4")"
}
policy_root=$(CDPATH='' cd "$SELF/../.." && pwd -P)
if [ "$root" != "$policy_root" ] &&
   ! { sh "$SELF/git-read.sh" "$root" github-repository > "$w/origin" 2>/dev/null &&
       grep -ixq 'Mavergreen/shipyard' "$w/origin"; };then
 result not-applicable . 'this contract applies to Shipyard checkout source' -
 exit 0
fi
for gate in policy-check.sh check-family-conventions.sh;do
 if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" "scripts/$gate" "$w/$gate";then
  result blocked "scripts/$gate" 'the required same-tree checkout gate is unavailable' 'restore the tracked checkout gate'
  exit 0
 fi
done
if ! sh "$SELF/freeze-input.sh" "$root" "$snapshot" .github/workflows/release.yml "$w/release";then
 result blocked .github/workflows/release.yml 'Shipyard release workflow is unavailable' 'restore the tracked release workflow'
 exit 0
fi
status=0
sh "$SELF/workflow/self-tooling.sh" --contract self-policy-tested --snapshot "$snapshot" --root "$root" --out "$w/proof" || status=$?
if [ "$status" -gt 2 ] || [ ! -f "$w/proof" ] || ! sh "$SELF/format.sh" validate "$w/proof";then
 result blocked . 'the same-source checkout gate proof is unavailable' 'restore the native release workflow verifier'
 exit 0
fi
shasum -a 256 < "$snapshot" > "$w/hash"
read -r digest rest < "$w/hash"
if ! awk -F '\t' -v digest="$digest" '
 $1=="identity" && $2=="source-snapshot-sha256" && $3==digest {bound++}
 $1=="result" && $2=="self-policy-tested" && $3~/^(pass|fail|blocked)$/ {results++}
 END{exit bound!=1 || results<1}
' "$w/proof";then
 result blocked . 'the checkout gate proof could not be bound to the original snapshot' 'restore complete unchanged release workflow source'
else
 awk -F '\t' '$1=="schema" || $1=="result" {print;if($1=="result")n++} END{print "end\t" n}' "$w/proof"
fi
