#!/bin/sh
# platform: host-agnostic
# spec: scripts/policy/prose-migration.sh -- classify source obligations against complete, reviewed contract mappings.
set -eu
here=$(CDPATH='' cd "$(dirname "$0")/.." && pwd -P)
w=$(mktemp -d "${TMPDIR:-/tmp}/policy-prose-migration.XXXXXX");trap 'rm -rf "$w"' EXIT
policy=$w/scripts/policy
skill=$w/claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md
mkdir -p "$policy/explain" "$(dirname "$skill")"
cat > "$skill" <<'MD'
# Example

- Apply the encoded check.
- Apply both encoded and pending checks.
- Repeat the encoded check.
- Repeat the composite.

| Check | Why |
|---|---|
| **8.** Apply the encoded check. | Its rationale. |
| **9.** This check remains documented. | Its rationale. |
| **40c.** Both checked rules apply. | Its rationale. |
| **5. (weak form)** Another numbered check. | Its rationale. |
MD
runner=$policy/check.sh
printf '%s\n' '#!/bin/sh' 'exit 0' > "$runner"
printf 'fixture explanation\n' > "$policy/explain/checked.md"
printf 'fixture explanation\n' > "$policy/explain/pending.md"
printf 'fixture explanation\n' > "$policy/explain/alternate.md"
printf 'checked\tcheckout\tfixture\tcheck.sh\ttyped\tnone\tchecked.md\timplemented\tcheck\tcheckout\tfixture\ttest-fixture\n' > "$policy/registry.tsv"
printf 'alternate\tcheckout\tfixture\tcheck.sh\ttyped\tnone\talternate.md\timplemented\tcheck\tcheckout\tfixture\ttest-fixture\n' >> "$policy/registry.tsv"
printf 'pending\tcheckout\tfixture\t-\ttyped\tnone\tpending.md\tplanned\tcheck\tcheckout\tfixture\tpending\n' >> "$policy/registry.tsv"
printf 'fixture review\n' > "$w/evidence"
awk -f "$here/scripts/policy/source-units.awk" "$skill" > "$w/units"
tab=$(printf '\t')
while IFS="$tab" read -r key start stop;do
 disposition=action;binding=checked
 case "$key" in
  example:1) disposition=philosophy;binding=-;;
  example:3) binding=checked,pending;;
  example:4) disposition=duplicate;binding=example:2;;
  example:5) disposition=duplicate;binding=example:3;;
  example:10) binding=checked,alternate;;
 esac
 hash=$(sed -n "${start},${stop}p" "$skill" | shasum -a 256 | awk '{print $1}')
 printf '%s\t%s\t%s\t%s\tcheckout\tinventoried\tfixture\tfixture requirement\n' "$key" "$hash" "$disposition" "$binding" > "$w/row"
 cat "$w/row" >> "$policy/obligations.tsv"
 map_hash=$(shasum -a 256 < "$w/row" | awk '{print $1}')
 printf '%s\t%s\t%s\taccepted\tevidence\n' "$key" "$hash" "$map_hash" >> "$policy/inventory-reviews.tsv"
done < "$w/units"
S=$here/scripts/policy/prose-migration.sh
sh "$S" --root "$w" > "$w/out"
sh "$here/scripts/policy/format.sh" validate "$w/out"
awk -F '\t' '
 $1=="identity" && $2=="execution-authority" && $3=="none" {authority++}
 $1=="result" && $2=="skill-prose-migration" {outcome[$4]=$3;reason[$4]=$5}
 END {exit !(authority==1 && outcome["example:1"]=="not-applicable" &&
             outcome["example:2"]=="pass" && outcome["example:3"]=="blocked" &&
             outcome["example:4"]=="pass" && outcome["example:5"]=="blocked" &&
             reason["example:5"]~/pending/)}
' "$w/out"
adopt() {
 key=$1
 awk -F '\t' -v key="$key" 'BEGIN{OFS="\t"} $1==key{$6="adopted"} {print}' "$policy/obligations.tsv" > "$w/adopted"
 mv "$w/adopted" "$policy/obligations.tsv"
 map_hash=$(awk -F '\t' -v key="$key" '$1==key' "$policy/obligations.tsv" | shasum -a 256 | awk '{print $1}')
 awk -F '\t' -v key="$key" -v hash="$map_hash" 'BEGIN{OFS="\t"} $1==key{$3=hash} {print}' "$policy/inventory-reviews.tsv" > "$w/accepted"
 mv "$w/accepted" "$policy/inventory-reviews.tsv"
}
cp "$skill" "$w/original"
adopt example:2
sh "$S" --root "$w" --stage "$w/staged" > "$w/stage.out"
cmp -s "$skill" "$w/original"
sed 's/^- Apply the encoded check[.]/<!-- shipyard-policy retired example:2 -->/' "$skill" > "$w/expected"
cmp -s "$w/staged/SKILL.md" "$w/expected"
sh "$here/scripts/policy/registry.sh" validate --registry "$policy/registry.tsv" \
 --source "$w/staged/SKILL.md" --ledger "$w/staged/obligations.tsv" > "$w/validated"
awk -F '\t' '$1=="example:2" && $4=="pending" {changed++} $1!="example:2" && $4!="accepted" {bad=1}
 END{exit !(changed==1 && !bad)}' "$w/staged/inventory-reviews.tsv"
# spec: scripts/policy/prose-migration.sh -- retiring a numbered row keeps the table and the exact explanation lookup.
adopt example:8
adopt example:10
sh "$S" --root "$w" --stage "$w/table" > "$w/table.out"
grep -Fx '| **8.** | `shipyard-check --explain checked` <!-- shipyard-policy retired example:8 --> |' "$w/table/SKILL.md"
grep -Fx '| **9.** This check remains documented. | Its rationale. |' "$w/table/SKILL.md"
grep -Fx '| **40c.** | `shipyard-check --explain checked`<br>`shipyard-check --explain alternate` <!-- shipyard-policy retired example:10 --> |' "$w/table/SKILL.md"
sed 's/^[|] [*][*]8[.][*][*]/| **7.**/' "$w/table/SKILL.md" > "$w/renumbered.md"
sed 's/^[|].*\(<!-- shipyard-policy retired example:8 -->\).*$/\1/' "$w/table/SKILL.md" > "$w/hidden-lookup.md"
for invalid in renumbered hidden-lookup;do
 if sh "$here/scripts/policy/registry.sh" validate --registry "$policy/registry.tsv" \
  --source "$w/$invalid.md" --ledger "$w/table/obligations.tsv" > "$w/refused" 2> "$w/error";then
  printf '%s\n' "FAIL: $invalid changed the recorded numbered lookup" >&2
  exit 1
 fi
done
sed 's/--explain checked/--explain pending/' "$w/table/SKILL.md" > "$w/wrong-lookup.md"
if sh "$here/scripts/policy/registry.sh" validate --registry "$policy/registry.tsv" \
 --source "$w/wrong-lookup.md" --ledger "$w/table/obligations.tsv" > "$w/refused" 2> "$w/error";then
 echo 'FAIL: the retired row points outside its bound policy';exit 1
fi
sed 's/<!-- shipyard-policy retired example:8 -->/Retain this instruction. &/' "$w/table/SKILL.md" > "$w/hidden-prose.md"
if sh "$here/scripts/policy/registry.sh" validate --registry "$policy/registry.tsv" \
 --source "$w/hidden-prose.md" --ledger "$w/table/obligations.tsv" > "$w/refused" 2> "$w/error";then
 echo 'FAIL: the retirement marker hid a remaining instruction';exit 1
fi
# spec: scripts/policy/prose-migration.sh -- a directory appearing at rename is preserved and never reported as our stage.
mkdir "$w/bin"
REAL_MV=$(command -v mv);export REAL_MV
cat > "$w/bin/mv" <<'SH'
#!/bin/sh
case "$2" in
 */race-stage)
   mkdir "$2" || exit 1
   printf '%s\n' occupant > "$2/keep" || exit 1 ;;
esac
exec "$REAL_MV" "$@"
SH
chmod +x "$w/bin/mv"
if PATH="$w/bin:$PATH" sh "$S" --root "$w" --stage "$w/race-stage" > "$w/refused" 2> "$w/error";then
 echo 'FAIL: an occupied destination was reported as our staged output';exit 1
fi
[ ! -s "$w/refused" ] && [ "$(cat "$w/race-stage/keep")" = occupant ]
find "$w/race-stage" -type d -print > "$w/race-dirs"
[ "$(cat "$w/race-dirs")" = "$w/race-stage" ]
adopt example:11
if sh "$S" --root "$w" --stage "$w/unsupported-table" > "$w/refused" 2> "$w/error" || [ -e "$w/unsupported-table" ];then
 echo 'FAIL: unsupported layout silently lost its numbered table row';exit 1
fi
adopt example:3
if sh "$S" --root "$w" --stage "$w/blocked" > "$w/refused" 2> "$w/error" || [ -e "$w/blocked" ];then
 echo 'FAIL: an adopted passage with an unimplemented contract was staged';exit 1
fi
printf '\nSource text changed after review.\n' >> "$skill"
if sh "$S" --root "$w" > "$w/refused" 2> "$w/error" || [ -s "$w/refused" ];then
 echo 'FAIL: stale source produced migration records';exit 1
fi
printf 'PASS: policy-prose-migration\n'
