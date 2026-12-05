#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/registry.sh and scripts/policy/format.sh public contracts.
set -eu
here="$(CDPATH='' cd "$(dirname "$0")/.." && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-registry.XXXXXX")"
trap 'rm -rf "$w"' EXIT
fail() { printf 'FAIL: policy-registry: %s\n' "$*" >&2; exit 1; }
expect() {
  wanted=$1; shift
  actual=0; "$@" > "$w/out" 2> "$w/err" || actual=$?
  [ "$actual" = "$wanted" ] || fail "exit $actual, wanted $wanted: $(cat "$w/out" "$w/err")"
}
F="$here/scripts/policy/format.sh"
R="$here/scripts/policy/registry.sh"
expect 0 sh "$R" validate
mkdir -p "$w/explain"
printf 'Why this rule exists.\n' > "$w/explain/example-rule.md"
printf 'example-rule\tcheckout\tall\t-\tpath\tnone\texample-rule.md\tplanned\tcheck\tcheckout\t-\tfixture\n' > "$w/registry.tsv"
printf 'schema\tshipyard-policy/v1\nresult\texample-rule\tfail\ta file\tmissing\tadd it\nend\t1\n' > "$w/valid"
expect 0 sh "$F" validate "$w/valid"
printf 'schema\tshipyard-policy/v1\nresult\texample-rule\tfail\ta file\tmissing\tadd it\n' > "$w/truncated"
expect 2 sh "$F" validate "$w/truncated"
printf 'schema\tshipyard-policy/v1\nresult\texample-rule\tpass\ta%%ZZ\t-\t-\nend\t1\n' > "$w/escape"
expect 2 sh "$F" validate "$w/escape"
printf 'schema\tshipyard-policy/v1\nend\t0\nend\t0\n' > "$w/trailing"
expect 2 sh "$F" validate "$w/trailing"
expect 0 sh "$R" validate --registry "$w/registry.tsv"
cat "$w/registry.tsv" "$w/registry.tsv" > "$w/duplicate.tsv"
expect 2 sh "$R" validate --registry "$w/duplicate.tsv"
rm "$w/explain/example-rule.md"
expect 2 sh "$R" validate --registry "$w/registry.tsv"
printf 'Why this rule exists.\n' > "$w/explain/example-rule.md"
expect 0 sh "$R" list --registry "$w/registry.tsv"
[ "$(cat "$w/out")" = 'example-rule	planned' ] || fail 'a planned rule must be listed as planned, never pass'
cat > "$w/source.md" <<'SOURCE'
# Example

Do X.

Philosophy. Always do Y.

```sh
do_it
```
SOURCE
awk -f "$here/scripts/policy/source-units.awk" "$w/source.md" > "$w/units"
printf 'example:1\t1\t1\nexample:2\t3\t3\nexample:3\t5\t5\nexample:4\t7\t9\n' > "$w/want"
cmp -s "$w/units" "$w/want" || fail "source spans changed: $(cat "$w/units")"
: > "$w/ledger.tsv"
while IFS="$(printf '\t')" read -r key start end; do
  digest="$(sed -n "${start},${end}p" "$w/source.md" | shasum -a 256 | cut -d' ' -f1)"
  printf '%s\t%s\taction\texample-rule\tcheckout\tinventoried\tscripts/example.sh\tRequires semantic review\n' "$key" "$digest" >> "$w/ledger.tsv"
done < "$w/want"
expect 0 sh "$R" validate --registry "$w/registry.tsv" --ledger "$w/ledger.tsv" --source "$w/source.md"
grep -q 'semantic review required' "$w/out" || fail 'structural coverage must not certify semantic extraction'
sed 's/Do X./Do Z./' "$w/source.md" > "$w/changed.md"
expect 2 sh "$R" validate --registry "$w/registry.tsv" --ledger "$w/ledger.tsv" --source "$w/changed.md"
sed '2d' "$w/ledger.tsv" > "$w/missing.tsv"
expect 2 sh "$R" validate --registry "$w/registry.tsv" --ledger "$w/missing.tsv" --source "$w/source.md"
awk -F '\t' 'BEGIN{OFS="\t"} $1=="example:2" {$6="prose-retired"} {print}' "$w/ledger.tsv" > "$w/retired.tsv"
sed 's/Do X[.]/<!-- shipyard-policy retired example:2 -->/' "$w/source.md" > "$w/retired.md"
expect 2 sh "$R" validate --registry "$w/registry.tsv" --ledger "$w/retired.tsv" --source "$w/retired.md"
printf '#!/bin/sh\nexit 0\n' > "$w/check.sh"
awk -F '\t' 'BEGIN{OFS="\t"} {$4="check.sh";$8="implemented";print}' "$w/registry.tsv" > "$w/implemented.tsv"
expect 0 sh "$R" validate --registry "$w/implemented.tsv" --ledger "$w/retired.tsv" --source "$w/retired.md"
expect 2 sh "$R" validate --registry "$w/implemented.tsv" --ledger "$w/retired.tsv" --source "$w/source.md"
sed 's/retired example:2/retired example:3/' "$w/retired.md" > "$w/wrong-marker.md"
expect 2 sh "$R" validate --registry "$w/implemented.tsv" --ledger "$w/retired.tsv" --source "$w/wrong-marker.md"
printf 'schema\tshipyard-policy/v1\nresult\texample-rule\tpass\ta\t-\t-\nend\t4\n' > "$w/count"
expect 2 sh "$F" validate "$w/count"
printf '100%%\tfield\nnext\r' > "$w/raw"
sh "$F" encode < "$w/raw" > "$w/encoded"
[ "$(cat "$w/encoded")" = '100%25%09field%0Anext%0D' ] || fail 'codec must escape once and preserve spaces'
sh "$F" decode < "$w/encoded" > "$w/decoded"
cmp -s "$w/raw" "$w/decoded" || fail 'codec must round-trip bytes'
awk 'BEGIN { FS=OFS="\t" } NR==1 {$3="duplicate"; $4="absent:1"} {print}' "$w/ledger.tsv" > "$w/dangling.tsv"
expect 2 sh "$R" validate --registry "$w/registry.tsv" --ledger "$w/dangling.tsv" --source "$w/source.md"
printf 'line\n' > "$w/raw"
sh "$F" encode < "$w/raw" > "$w/encoded"
[ "$(cat "$w/encoded")" = 'line%0A' ] || fail 'codec must preserve a terminal newline'
printf '# Nested\n\n  ```sh\n  - example\n  ```\n' > "$w/nested.md"
awk -f "$here/scripts/policy/source-units.awk" "$w/nested.md" > "$w/nested.units"
printf 'nested:1\t1\t1\nnested:2\t3\t5\n' > "$w/nested.want"
cmp -s "$w/nested.units" "$w/nested.want" || fail 'indented code fences must stay one complete source unit'
printf 'schema\tshipyard-policy/v1\nresult\texample-rule\tpass\t.\tok\tfix\000hidden\nend\t1\n' > "$w/nul-stream"
expect 2 sh "$F" validate "$w/nul-stream"
# spec: scripts/policy/inventory-digests.sh -- hash the final source unit's actual bytes on both BSD and GNU hosts.
cp "$w/source.md" "$w/unterminated.md"
printf '\nLast source unit.' >> "$w/unterminated.md"
digest="$(printf 'Last source unit.' | shasum -a 256 | cut -d' ' -f1)"
cp "$w/ledger.tsv" "$w/unterminated.tsv"
printf 'example:5\t%s\taction\texample-rule\tcheckout\tinventoried\tscripts/example.sh\tActual terminal bytes\n' "$digest" >> "$w/unterminated.tsv"
expect 0 sh "$R" validate --registry "$w/registry.tsv" --ledger "$w/unterminated.tsv" --source "$w/unterminated.md"
printf 'PASS: policy-registry\n'
