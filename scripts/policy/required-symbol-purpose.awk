# platform: host-agnostic
# spec: tests/policy-required-symbol-purpose-test.sh -- tie the literal caller and linked code to the measured x86_64 archive member.
function reject(status,message) {bad=status;print message > "/dev/stderr";exit status}
function hex(digits,    i,d,result) {
 sub(/^0+/,"",digits)
 if(length(digits)>12)reject(2,"unsupported Mach-O address")
 for(i=1;i<=length(digits);i++){
  d=index("0123456789abcdef",tolower(substr(digits,i,1)))-1
  if(d<0)reject(2,"invalid hex in the LLVM measurement")
  result=result*16+d
 }
 return result+0
}
function cstrings(stream,    address,content,i) {
 if(FNR==1)section=""
 if($0=="Contents of section __TEXT,__cstring:"){section="cstring";return}
 if(section!="cstring" || $0!~/^[ \t]+[0-9a-fA-F]+[ \t]+/)return
 address=hex($1)
 content=$0;sub(/^[ \t]+[0-9a-fA-F]+[ \t]+/,"",content)
 sub(/  +.*$/,"",content);gsub(/[ \t]/,"",content)
 if(content!~/^[0-9a-fA-F]+$/ || length(content)%2)reject(2,"incomplete cstring bytes")
 for(i=1;i<=length(content);i+=2)strings[stream,address+(i-1)/2]=tolower(substr(content,i,2))
}
function read_code(stream,symbol,    i,addr,base,count,part) {
 if(FNR==1)section=""
 if($0~/file format mach-o 64-bit x86-64$/)architecture[stream]++
 if($0~/^Disassembly of section /){
  section=($0=="Disassembly of section __TEXT,__text:" ? "text" : "")
  return
 }
 if(section!="text")return
 if($2=="<" symbol ">:"){
  if($1!~/^[0-9a-fA-F]+$/ || ++labels[stream]!=1)reject(2,"ambiguous symbol body")
  start[stream]=hex($1)
  return
 }
 if($1!~/^[0-9a-fA-F]+:$/ || !labels[stream])return
 addr=$1;sub(/:$/,"",addr)
 base=hex(addr)-start[stream]
 if(base!=lengths[stream])reject(2,"noncontiguous measured instructions for " symbol)
 for(i=2;i<=NF && $i~/^[0-9a-fA-F][0-9a-fA-F]$/;i++) {
  part=base+i-2
  bytes[stream,part]=tolower($i)
  inst_start[stream,part]=base
 }
 count=i-2
 if(!count || i>NF)reject(2,"unreadable instruction in " symbol)
 lengths[stream]+=count
 inst_end[stream,base]=base+count
 body[stream,base]=$0
 if(stream=="caller" && count==5 && bytes[stream,base]=="e8" &&
    $i=="callq" && $(i+1)=="<" required ">" && i+1==NF)calls++
}
function signed_target(stream,offset,basis,    i,disp) {
 for(i=3;i>=0;i--)
  disp=disp*256+hex(bytes[stream,offset+i])
 if(disp>=2147483648)disp-=4294967296
 return start[stream]+basis+disp
}
function same_cstring(source_address,linked_address,    i,a,b) {
 for(i=0;i<4096;i++) {
  a=strings["member",source_address+i]
  b=strings["linked",linked_address+i]
  if(a=="" || a!=b)return 0
  if(a=="00")return 1
 }
 return 0
}
FILENAME==ARGV[1] {read_code("caller",caller);next}
FILENAME==ARGV[2] {read_code("linked",required);next}
FILENAME==ARGV[3] {read_code("member",required);next}
FILENAME==ARGV[4] {
 if(FNR==1)section=""
 if($0~/^Relocation information /) {
  section=($0~/^Relocation information \(__TEXT,__text\) [0-9]+ entries$/)
  if(section){
   if(++text_reloc_sections!=1)reject(2,"duplicate text relocation table")
   expected_relocs=$(NF-1)+0
  }
  next
 }
 if(!section || $1=="address" || !NF)next
 if($1!~/^[0-9a-fA-F]+$/ || $2!="True" || $3!="long" || $6!="False" ||
    $5!~/^(SIGNED|SIGNED1|SIGNED2|SIGNED4|BRANCH)$/)
  reject(2,"unsupported provider text relocation")
 position=hex($1)
 if(position in reloc)reject(2,"overlapping provider text relocations")
 if($4=="True" && NF==7 && $7~/^_[a-zA-Z0-9_.$]+$/)reloc[position]=$7
 else if($4=="False" && $5=="SIGNED" && NF==8 && $7~/^[0-9]+$/ && $8=="(__TEXT,__cstring)")reloc[position]="cstring"
 else reject(2,"unsupported provider relocation target")
 observed_relocs++
 next
}
FILENAME==ARGV[5] {cstrings("member");next}
FILENAME==ARGV[6] {cstrings("linked");next}
FILENAME==ARGV[7] && $2=="__text" && $4~/^0+$/ && $5=="TEXT" {text_size=hex($3);sections++}
END {
 if(bad)exit bad
 if(architecture["caller"]!=1 || architecture["linked"]!=1 || architecture["member"]!=1)
  reject(2,"expected one x86_64 Mach-O in each LLVM measurement")
 if(labels["caller"]!=1 || lengths["caller"]<1)reject(2,"the requested caller could not be disassembled")
 if(calls==0)reject(1,caller " has no direct call to " required)
 if(labels["linked"]!=1 || lengths["linked"]<1)reject(1,"the selected executable does not define " required)
 if(labels["member"]!=1 || start["member"]!=0 || sections!=1 || text_size!=lengths["member"])
  reject(2,"the provider member must measure one complete zero-based text body")
 if(text_size<1 || lengths["linked"]<text_size)reject(1,"the linked definition differs from the selected provider")
 if(observed_relocs+0!=expected_relocs+0)reject(2,"incomplete provider text relocation measurements")
 for(position in reloc) {
  off=position+0
  inst=inst_start["member",off]
  end=inst_end["member",inst]
  if(!( ("member" SUBSEP off) in bytes) || off<=inst || off+4>end ||
     inst_start["linked",off]!=inst || inst_end["linked",inst]!=end)
   reject(2,"a provider relocation is outside an equivalent complete instruction")
  for(i=off;i<off+4;i++) {
   if(masked[i]++)reject(2,"overlapping provider text relocation bytes")
  }
  target=reloc[position]
  if(target=="cstring"){
   if(!same_cstring(signed_target("member",off,end),signed_target("linked",off,end)))
    reject(1,"the relocated provider string differs from the selected archive member")
  } else if(!index(body["linked",inst],"<" target ">"))
   reject(1,"the linked provider resolves a different relocation than " target)
 }
 for(i=0;i<text_size;i++)
  if(!masked[i] && bytes["member",i]!=bytes["linked",i])
   reject(1,"the linked definition differs from the selected provider at code byte " i)
 print caller " directly calls " required "; its linked definition matches the selected archive member"
}
