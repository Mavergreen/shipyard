# platform: host-agnostic
# spec: tests/policy-recaulk-forwarding-test.sh -- correlate every expected trampoline with the archive member, fallback, storage, and branch relocations.
function reject(message) {print "recaulk-forwarding: " message > "/dev/stderr";bad=1}
FILENAME==ARGV[1] {
 if(NF!=1 || $1!~/^_[A-Za-z0-9_.$]+$/ || symbols[$1]++)reject("invalid or duplicate generated forwarding name: " $0)
 member="fwd-" FNR ".o"
 forwarded[member]=$1
 implementation[member]="___recaulk_impl_" substr($1,2)
 slot[member]="___recaulk_slot_" substr($1,2)
 implementations[implementation[member]]=1
 next
}
FILENAME==ARGV[2] {
 if($1~/^#/ || NF==0)next
 if(!($1 in symbols) || hidden[$1]++)reject("invalid private forwarding declaration: " $1)
 next
}
FILENAME==ARGV[3] {
 if($0~/^fwd-/) {
  if(!($0 in forwarded) && $0!="fwd-resolve.o")reject("unexpected forwarding member " $0)
  if(members[$0]++)reject("duplicate forwarding member " $0)
 }
 next
}
FILENAME==ARGV[4] {
 if($0~/^[A-Za-z0-9_.+-]+[.]o:$/) {
  member=substr($0,1,length($0)-1)
  if(member in members)headers[member]++
  next
 }
 if($2=="(__TEXT,__text)" && ($3=="external" || ($3=="private" && $4=="external")) && $NF in implementations)fallback_definitions[$NF]++
 if(member=="fwd-resolve.o" && $2=="(__TEXT,__text)" && $NF=="___recaulk_resolve" && NF==5 && $3=="private" && $4=="external")resolver++
 if(!(member in forwarded))next
 if($1=="(undefined)" && $2=="external" && NF==3) {
  if($3==implementation[member])fallback_refs[member]++
  if($3=="___recaulk_resolve")resolver_refs[member]++
 } else if($2=="(__DATA,__data)" && NF==5 && $3=="private" && $4=="external" && $NF==slot[member])slots[member]++
 else if($2=="(__TEXT,__text)" && $NF==forwarded[member]) {
  if((forwarded[member] in hidden) ? (NF==5 && $3=="private" && $4=="external") : (NF==4 && $3=="external"))define[member]++
 }
 next
}
FILENAME==ARGV[5] {
 if(index($0,archive "(")==1 && $0~/[.]o[)]:$/) {
  member=substr($0,length(archive)+2)
  sub(/[)]:$/,"",member)
  if(member in members)reloc_headers[member]++
  text=0;next
 }
 if($0~/^Relocation information /) {text=($3=="(__TEXT,__text)");next}
 if(!text || $1!~/^[a-fA-F0-9]+$/ || $2!="True" || $3!="long" || $4!="True" || $6!="False" || NF!=7)next
 if(member=="fwd-resolve.o" && $5=="BRANCH")resolver_branch[$7]++
 if(!(member in forwarded))next
 if($5=="BRANCH" && $7=="___recaulk_resolve")call_relocs[member]++
 if($5=="SIGNED" && $7==implementation[member])fallback_relocs[member]++
 if($5~/^SIGNED1?$/ && $7==slot[member])slot_relocs[member]++
}
END {
 for (member in forwarded) {
  if(members[member]!=1 || headers[member]!=1 || reloc_headers[member]!=1 || define[member]!=1 ||
     fallback_definitions[implementation[member]]!=1 || fallback_refs[member]!=1 || resolver_refs[member]!=1 || slots[member]!=1 ||
     call_relocs[member]!=1 || fallback_relocs[member]!=1 || slot_relocs[member]!=4)
   reject("incomplete forwarding definition or linkage for " member " " forwarded[member])
  else if(forwarded[member] in hidden)private_count++
  else public_count++
 }
 if(members["fwd-resolve.o"]!=1 || headers["fwd-resolve.o"]!=1 || reloc_headers["fwd-resolve.o"]!=1 ||
    resolver!=1 || resolver_branch["_dlsym"]!=1 || resolver_branch["_dlerror"]!=1 ||
    resolver_branch["_NSVersionOfRunTimeLibrary"]!=1)reject("incomplete forwarding resolver")
 if(!public_count || bad)exit 1
 print public_count,private_count+0
}
