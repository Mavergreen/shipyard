#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-decisions-test.sh -- explicit scoped decisions, not inferred architectural correctness.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
wrapped=0
if [ "${1:-}" = local-compat-decision ]; then wrapped=1; shift; fi
ROOT=.; SNAPSHOT=; OUT=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --root) ROOT=$2 ;; --snapshot) SNAPSHOT=$2 ;; --out) OUT=$2 ;; --kind) : ;; *) exit 2 ;; esac
  shift 2
done
[ -r "$SNAPSHOT" ] || exit 2
sh "$SELF/format.sh" validate "$SNAPSHOT" || exit 2
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-decisions.XXXXXX")"
trap 'st=$?; rm -rf "$w"; if [ "$st" = 0 ] && [ "${finished:-}" != 1 ]; then exit 2; fi' EXIT
DATA="$ROOT/compatibility-decisions.tsv"
input_issue=; input_location=compatibility-decisions.tsv; input_remedy='include the unchanged decision input in the source snapshot'
if ! sh "$SELF/source-scope.sh" "$ROOT" "$SNAPSHOT" --out "$w/authored-snapshot"; then
  input_issue='authored-source ownership is unavailable'; input_location=.
  input_remedy='restore matching tracked vendored tree pins and supported ownership evidence; keep existing gates'
elif [ -e "$DATA" ] || [ -L "$DATA" ]; then
  expected="$(awk -F '\t' '$1=="subject" && $2=="compatibility-decisions.tsv" && $3=="file" {print $5}' "$SNAPSHOT")"
  if [ -z "$expected" ] || [ ! -f "$DATA" ] || [ ! -r "$DATA" ]; then
    input_issue='decision input is absent from the complete snapshot or is not a readable regular file'
  else
    cp "$DATA" "$w/decision-input" || exit 2
    DATA="$w/decision-input"
    shasum -a 256 "$DATA" > "$w/data-hash" || exit 2
    read -r actual remainder < "$w/data-hash" || exit 2
    [ "$expected" = "$actual" ] || input_issue='decision input changed after snapshot collection'
  fi
else DATA="$w/empty"; : > "$DATA"; fi
rc=0
if [ -n "$input_issue" ]; then
  printf 'result\tlocal-compat-decision\tblocked\t%s\t%s\t%s\n' "$input_location" "$input_issue" "$input_remedy" > "$w/rows"
  rc=2
else
LC_ALL=C awk -F '\t' '
  function result(status,path,observed,fix) {
    print "result\tlocal-compat-decision\t" status "\t" path "\t" observed "\t" fix
    if(status=="fail" && code<1)code=1
    if(status=="blocked")code=2
    results++
  }
  function field(s,t) { t=s; gsub(/%25|%09|%0A|%0D/,"",t); return t !~ /%|[\r\001-\010\013\014\016-\037]/ }
  FILENAME==ARGV[1] {
    if($1=="subject") {
      hashes[$2]=$5; kinds[$2]=$3
      if($2 ~ /(^|\/)patches[^\/]*\/.*[.]patch$/) required[$2]=1
    }
    next
  }
  /^#/ || NF==0 {next}
  {
    if(NF!=8) {result("blocked","compatibility-decisions.tsv","malformed decision row","write eight encoded fields"); next}
    for(i=1;i<=NF;i++) if(!field($i) || $i=="") {result("blocked",$1,"invalid decision field","encode fields and replace empty values with -"); next}
    subject=$1; covered[subject]++
    if(covered[subject]>1) result("fail",subject,"duplicate decision","keep one scoped decision per subject")
    if(!(subject in hashes) || kinds[subject]!="file") {result("fail",subject,"decision names no source file","name an actual snapshot file"); next}
    if(length($2)!=64 || $2 ~ /[^a-f0-9]/ || $2!=hashes[subject]) result("fail",subject,"decision digest is stale or invalid","review the changed subject and bind its digest")
    if($3 !~ /^(product-specific|shared|temporary-local)$/) result("fail",subject,"unknown decision kind","choose product-specific shared or temporary-local")
    if($4=="-" || $6=="-") result("fail",subject,"missing reason or revisit condition","record why and when to reconsider")
    if(!($5 in hashes) || kinds[$5]!="file") result("blocked",subject,"evidence file cannot be examined","include a real evidence file in the snapshot")
    if($3=="temporary-local" && ($7=="-" || $8=="-" || $8 !~ /^[a-z][a-z0-9-]*$/)) result("fail",subject,"temporary decision lacks destination or stable exit task","name the shared destination and stable exit task")
    if($3!="temporary-local" && ($7!="-" || $8!="-")) result("fail",subject,"unexpected temporary-only fields","use - for inapplicable destination and exit task")
  }
  END {
    for(p in required) if(!covered[p]) result("fail",p,"unclassified local patch","record a scoped compatibility decision with evidence")
    if(!results) result("pass","compatibility-decisions.tsv","decisions structurally valid; live task existence not verified","-")
    exit code
  }
' "$w/authored-snapshot" "$DATA" > "$w/rows" || rc=$?
fi
printf 'schema\tshipyard-policy/v1\n' > "$w/report"
cat "$w/rows" >> "$w/report"
printf 'end\t%s\n' "$(wc -l < "$w/rows" | tr -d ' ')" >> "$w/report"
sh "$SELF/format.sh" validate "$w/report" || exit 2
if [ -n "$OUT" ]; then cp "$w/report" "$OUT"; else cat "$w/report"; fi
finished=1
[ "$wrapped" = 0 ] || exit 0
exit "$rc"
