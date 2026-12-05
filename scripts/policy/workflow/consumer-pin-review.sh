#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-consumer-pin-review-test.sh -- inspect one exact temporary patch transition and a cited published release without execution authority.
set -eu
LC_ALL=C;export LC_ALL
P=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
[ "$#" = 6 ] || exit 2
root=$1;snapshot=$2;base=$3;revision=$4;evidence=$5;now=$6
w=$(mktemp -d "${TMPDIR:-/tmp}/consumer-pin-review.XXXXXX");trap 'rm -rf "$w"' EXIT
for name in intent.tsv release.json ref.json;do
 source=$evidence/$name
 [ -f "$source" ] && [ ! -L "$source" ] || exit 2
 cp "$source" "$w/$name" || exit 2
done
tr -d '\000' < "$w/intent.tsv" > "$w/no-nul";cmp -s "$w/intent.tsv" "$w/no-nul" || exit 2
awk -v mode=intent -v base="$base" -v revision="$revision" -v now="$now" \
 -f "$P/workflow/consumer-pin-review.awk" "$w/intent.tsv" > "$w/intent"
tab=$(printf '\t')
IFS="$tab" read -r path uses tag commit reason leave < "$w/intent" || exit 2
sh "$P/git-read.sh" "$root" ls-tree "$base" -- "$path" > "$w/base-tree" || exit 2
awk -F '\t' -v path="$path" '$1~/^100(644|755) blob [0-9a-f]+$/ && $2==path {n++} END{exit !(NR==1 && n==1)}' "$w/base-tree" || exit 2
sh "$P/git-read.sh" "$root" show "$base:$path" > "$w/previous.yml" || exit 2
sh "$P/freeze-input.sh" "$root" "$snapshot" "$path" "$w/proposed.yml" || exit 2
for phase in previous proposed;do
 sh "$P/workflow/model.sh" read "$w/$phase.yml" --out "$w/$phase" || exit 2
done
awk -v mode=workflow -v usage="$uses" -v tag="$tag" -f "$P/workflow/consumer-pin-review.awk" "$w/previous" "$w/proposed"
for name in release ref;do
 sh "$P/structured/read.sh" read-json "$w/$name.json" --out "$w/$name" || exit 2
done
awk -v mode=evidence -v tag="$tag" -v commit="$commit" -f "$P/workflow/consumer-pin-review.awk" "$w/release" "$w/ref" > "$w/identity"
IFS="$tab" read -r release_id provider_immutable < "$w/identity" || exit 2
evidence_hash() {
 shasum -a 256 < "$1" > "$w/hash" || return 2
 read -r digest unused < "$w/hash" || return 2
 printf '%s\n' "$digest"
}
intent_hash=$(evidence_hash "$w/intent.tsv") || exit 2
release_hash=$(evidence_hash "$w/release.json") || exit 2
ref_hash=$(evidence_hash "$w/ref.json") || exit 2
printf '%s\t%s\t%s\n' "$path" \
 "Observed published release $tag ($release_id) at $commit; GitHub immutable=$provider_immutable; reason: $reason; intent/release/ref SHA-256: $intent_hash/$release_hash/$ref_hash" "$leave"
