#!/bin/sh
# platform: host-agnostic
# spec: tests/policy-registry-test.sh -- encoded fields and complete typed policy streams.
set -eu
case "${1:-}" in
encode)
  w="$(mktemp "${TMPDIR:-/tmp}/policy-codec.XXXXXX")"; trap 'rm -f "$w"' EXIT
  LC_ALL=C od -An -v -tu1 > "$w" || exit 2
  LC_ALL=C awk 'BEGIN { ORS="" }
    { for(i=1;i<=NF;i++) {
        n=$i+0
        if(n==0) { bad=1; exit }
        if(n==37) printf "%%25"
        else if(n==9) printf "%%09"
        else if(n==10) printf "%%0A"
        else if(n==13) printf "%%0D"
        else printf "%c",n
      }
    } END { exit bad ? 2 : 0 }' "$w"
  ;;
decode)
  LC_ALL=C awk '
    { if (NR>1) { bad=1; exit }; s=$0
      for(i=1;i<=length(s);i++) {
        c=substr(s,i,1)
        if(c!="%") { printf "%s",c; continue }
        e=substr(s,i,3); i+=2
        if(e=="%25") printf "%%"
        else if(e=="%09") printf "\t"
        else if(e=="%0A") printf "\n"
        else if(e=="%0D") printf "\r"
        else { bad=1; exit }
      }
    } END { exit bad ? 2 : 0 }'
  ;;
validate)
  [ $# = 2 ] && [ -r "$2" ] || { echo 'policy-format: needs a readable stream' >&2; exit 2; }
  stream=$2; case "$stream" in /*) ;; *) stream="$PWD/$stream" ;; esac
  filtered="$(mktemp "${TMPDIR:-/tmp}/policy-stream.XXXXXX")"; trap 'rm -f "$filtered"' EXIT
  LC_ALL=C tr -d '\000' < "$stream" > "$filtered" || exit 2
  cmp -s "$stream" "$filtered" || { echo 'policy-format: NUL bytes or unreadable stream' >&2; exit 2; }
  LC_ALL=C awk -F '\t' '
    function fail(s) { print "policy-format: " FNR ": " s > "/dev/stderr"; bad=1 }
    function field(s, t) { t=s; gsub(/%25|%09|%0A|%0D/, "", t); return t !~ /%|[\r\001-\010\013\014\016-\037]/ }
    NR==1 { if(NF!=2 || $1!="schema" || $2!="shipyard-policy/v1") fail("unsupported schema"); next }
    {
      if(done) { fail("data after completion"); next }
      if($1=="end") { if(NF!=2 || $2 !~ /^[0-9]+$/ || $2+0!=count) fail("wrong completion count"); done=1; next }
      count++
      for(i=1;i<=NF;i++) if(!field($i)) fail("invalid field encoding")
      if($1=="result") {
        if(NF!=6 || $2 !~ /^[a-z][a-z0-9-]*$/ || $3 !~ /^(pass|fail|exempt-with-record|not-applicable|blocked)$/) fail("malformed result")
      } else if($1=="subject") { if(NF!=7) fail("malformed subject") }
      else if($1=="index-diff") { if(NF!=3) fail("malformed index-diff") }
      else if($1=="summary") { if(NF!=10) fail("malformed summary") }
      else if($1=="deferred") { if(NF!=3) fail("malformed deferred") }
      else if($1=="identity") { if(NF!=3) fail("malformed identity") }
      else fail("unknown record " $1)
    }
    END { if(NR==0 || !done) fail("missing completion"); exit bad ? 2 : 0 }
  ' "$filtered"
  ;;
*) echo 'usage: format.sh encode|decode|validate FILE' >&2; exit 2 ;;
esac
