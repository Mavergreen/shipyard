# platform: host-agnostic
# spec: tests/policy-recaulk-sdk-archive-test.sh -- interpret the tagged source's hidden exceptions separately from package disclosures.
BEGIN {OFS="\t"; rule="recaulk-no-sdk-symbol"}
function pair(member,symbol) {
  return member~/^[A-Za-z0-9._+-]+[.]o$/ && symbol~/^[!-~]+$/
}
function finding(key,verdict,message,   subject,parts,next_step) {
  split(key,parts,SUBSEP)
  subject=parts[1] ":" parts[2]
  next_step="-"
  if(verdict=="fail") {failures++; next_step="inspect the named archive member and its source declaration"}
  print "result",rule,verdict,subject,message,next_step
}
FILENAME==ARGV[1] {
  if(NF!=1 || $1!~/^[!-~]+$/ || sdk[$1]++)bad=1
  sdk_count++
  next
}
FILENAME==ARGV[2] {
  if($0~/^[[:space:]]*#/ || !NF)next
  key=$1 SUBSEP $2
  if(NF<3 || !pair($1,$2) || shadows[key]++)bad=1
  declared[key]=1
  next
}
FILENAME==ARGV[3] {
  if($0~/^[[:space:]]*#/ || !NF)next
  key=$1 SUBSEP $2
  if(NF!=2 || !pair($1,$2) || packaged[key]++)bad=1
  declared[key]=1
  next
}
FILENAME==ARGV[4] {
  if(!NF)next
  if($1!~/^librecaulk[.]a:[A-Za-z0-9._+-]+[.]o:$/ || $2!~/^[0-9A-Fa-f]+$/ ||
     $0!~/[[:space:]]external[[:space:]]/ || $NF!~/^[!-~]+$/) {bad=1;next}
  defined++
  symbol=$NF
  if(symbol~/[.]eh$/ || !(symbol in sdk))next
  member=$1;sub(/^librecaulk[.]a:/,"",member);sub(/:$/,"",member)
  key=member SUBSEP symbol
  if(key in overlaps)bad=1
  overlaps[key]=($0~/[[:space:]]private external[[:space:]]/ ? "hidden" : "visible")
  next
}
END {
  if(bad || !sdk_count || !defined)exit 2
  for(key in overlaps) {
    if(overlaps[key]=="hidden" && shadows[key] && packaged[key]) {
      accepted++;finding(key,"exempt-with-record","reviewed source declares this exact hidden image-local SDK overlap")
    } else {
      disclosure=(packaged[key] ? "named in packaged system-overrides" : "absent from packaged system-overrides")
      lack=(shadows[key] ? "source exception applies only to a declared hidden overlap" : "no accepted source exception")
      finding(key,"fail",overlaps[key] " SDK overlap, " disclosure ", " lack)
    }
  }
  for(key in declared)if(!(key in overlaps))finding(key,"fail","no current SDK overlap matches the declared archive member and symbol")
  printf "identity\tsdk-export-names\t%d\nidentity\taccepted-hidden-overlaps\t%d\nidentity\trejected-overlaps-or-declarations\t%d\n", sdk_count,accepted,failures
  if(failures)exit 1
}
