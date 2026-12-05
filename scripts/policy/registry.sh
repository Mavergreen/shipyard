#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-registry-test.sh -- registry structure and source coverage, never semantic certification.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
mode=${1:-}; [ $# -gt 0 ] && shift
registry="$SELF/registry.tsv"; ledger=; source=; snapshot=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || { echo 'policy-registry: option needs a value' >&2; exit 2; }
  case "$1" in
    --registry) registry=$2 ;;
    --ledger) ledger=$2 ;;
    --source) source=$2 ;;
    --checkout-snapshot) snapshot=$2 ;;
    *) echo "policy-registry: unknown option $1" >&2; exit 2 ;;
  esac
  shift 2
done
case "$mode" in
  validate|list) [ -z "$snapshot" ] || exit 2 ;;
  checkout-metadata) [ -n "$snapshot" ] && [ -z "$ledger$source" ] || exit 2 ;;
  *)
    echo 'usage: registry.sh validate|list [--registry FILE] [--ledger FILE --source FILE]' >&2
    echo '       registry.sh checkout-metadata --registry FILE --checkout-snapshot FILE' >&2
    exit 2 ;;
esac
[ -r "$registry" ] || { echo "policy-registry: cannot read $registry" >&2; exit 2; }
w="$(mktemp -d "${TMPDIR:-/tmp}/policy-registry.XXXXXX")"; trap 'rm -rf "$w"' EXIT
awk -F '\t' '
  /^[[:space:]]*#/ || NF==0 { next }
  function bad(s) { print "policy-registry: " FNR ": " s > "/dev/stderr"; errors=1 }
  {
    if(NF!=12) { bad("expected 12 fields"); next }
    if($1 !~ /^[a-z][a-z0-9-]*$/ || seen[$1]++) bad("invalid or duplicate id " $1)
    if($2 !~ /^(checkout|artifact|runtime|remote|workflow|operation|decision)$/) bad("unknown tier")
    if($8 !~ /^(planned|implemented)$/) bad("unknown state")
    if($8=="planned" && $4!="-") bad("planned rule cannot have an active runner")
    if($8=="implemented" && $4=="-") bad("implemented rule needs runner")
    if($7 !~ /^[a-z][a-z0-9-]*[.]md$/) bad("explanation must be a local named file")
    for(i=1;i<=NF;i++) if($i=="") bad("empty field")
    print $0
  }
  END { exit errors ? 2 : 0 }
' "$registry" > "$w/rows" || exit 2
[ -s "$w/rows" ] || { echo 'policy-registry: empty registry' >&2; exit 2; }
if [ "$mode" = checkout-metadata ];then
  sh "$SELF/format.sh" validate "$snapshot" || exit 2
  # spec: tests/policy-rule-metadata-test.sh -- check fixture and rule attachments against tracked source, without executing proposed runners.
  LC_ALL=C awk -F '\t' '
    BEGIN {empty_hash="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"}
    function safe(path) {return path!="" && path!~/^\/|(^|\/)\.\.?($|\/)|\/\/|\/$|\\/}
    function require_file(path,role,id, subject) {
      if(!safe(path)) {
        print "scripts/policy/registry.tsv\t" id " has an invalid " role " path"
        return
      }
      subject=path
      gsub(/%/,"%25",subject)
      if(!tracked[subject])print subject "\t" id " needs a nonempty tracked regular " role
    }
    FILENAME==ARGV[1] {
      if($1=="subject" && $3=="file" && $7=="tracked" &&
         $5!=empty_hash)tracked[$2]=1
      next
    }
    {
      require_file("scripts/policy/explain/" $7,"explanation",$1)
      if($8=="implemented") {
        if(!safe($4))print "scripts/policy/registry.tsv\t" $1 " has an invalid rule runner path"
        else require_file("scripts/policy/" $4,"runner",$1)
        require_file($12,"fixture suite",$1)
      }
    }
  ' "$snapshot" "$w/rows"
  exit "$?"
fi
registry_dir="$(dirname "$registry")"
tab="$(printf '\t')"
while IFS="$tab" read -r id tier applies runner subjects exceptions explain state operation trigger prereqs fixtures; do
  [ -s "$registry_dir/explain/$explain" ] || { echo "policy-registry: $id missing explanation $explain" >&2; exit 2; }
  if [ "$state" = implemented ]; then
    case "$runner" in /*|*..*) echo "policy-registry: $id unsafe runner" >&2; exit 2 ;; esac
    [ -r "$registry_dir/$runner" ] || { echo "policy-registry: $id missing runner $runner" >&2; exit 2; }
  fi
done < "$w/rows"
if [ "$mode" = list ]; then awk -F '\t' '{print $1 "\t" $8}' "$w/rows"; exit 0; fi
if [ -n "$ledger$source" ]; then
  [ -r "$ledger" ] && [ -r "$source" ] || { echo 'policy-registry: ledger and source must both be readable' >&2; exit 2; }
  awk -f "$SELF/source-units.awk" "$source" > "$w/units" || exit 2
  awk -F '\t' '$6=="prose-retired" {print $1}' "$ledger" > "$w/retired-keys"
  : > "$w/digests"
  while IFS="$tab" read -r key start end; do
    sed -n "${start},${end}p" "$source" > "$w/span" || exit 2
    shasum -a 256 "$w/span" > "$w/sha" || exit 2
    read -r digest rest < "$w/sha"
    marker=no
    if [ "$start" = "$end" ] && [ -s "$w/retired-keys" ] && grep -qxF -e "$key" "$w/retired-keys" &&
       grep -qxF -e "<!-- shipyard-policy retired $key -->" "$w/span";then marker=yes;fi
    printf '%s\t%s\t%s\n' "$key" "$digest" "$marker" >> "$w/digests"
  done < "$w/units"
  awk -F '\t' '
    FILENAME==ARGV[1] { rules[$1]=$8; next }
    FILENAME==ARGV[2] { hashes[$1]=$2; markers[$1]=$3; next }
    /^[[:space:]]*#/ || NF==0 { next }
    function bad(s) { print "policy-registry: " FNR ": " s > "/dev/stderr"; errors=1 }
    {
      if(NF!=8) { bad("expected eight ledger fields"); next }
      if(seen[$1]++) bad("duplicate source unit " $1)
      count++
      if($6=="prose-retired") {
        if(markers[$1]!="yes" || length($2)!=64 || $2~/[^a-f0-9]/)bad("invalid retirement marker or original digest for " $1)
        retired[$1]=1
      } else if(hashes[$1]!=$2)bad("missing or changed source unit " $1)
      if($3 !~ /^(action|philosophy|duplicate|superseded)$/) bad("unknown disposition")
      if($6 !~ /^(inventoried|implemented|verified|adopted|prose-retired)$/) bad("unknown migration state")
      disposition[$1]=$3
      if($3=="duplicate") duplicates[$1]=$4
      if($3=="action") {
        subjects[$1]=$4
        n=split($4, ids, ","); for(i=1;i<=n;i++) if(!rules[ids[i]]) bad("unknown rule " ids[i])
      }
      for(i=1;i<=NF;i++) if($i=="") bad("empty ledger field")
    }
    END { for(k in hashes) if(!seen[k]) bad("unaccounted source unit " k)
      for(k in duplicates) if(!seen[duplicates[k]] || duplicates[k]==k) bad("dangling canonical source " duplicates[k])
      for(k in retired) {
        target=k;distance=0
        while((target in duplicates) && distance<count){target=duplicates[target];distance++}
        if(distance==count || disposition[target]!="action") {bad("no unique actionable retirement source for " k);continue}
        n=split(subjects[target],ids,",")
        for(i=1;i<=n;i++)if(rules[ids[i]]!="implemented")bad("retired source " k " still requires " ids[i])
      }
      exit errors ? 2 : 0 }
  ' "$w/rows" "$w/digests" "$ledger" || exit 2
fi
printf 'policy-registry: structural validation passed; semantic review required\n'
