# platform: host-agnostic
# spec: tests/policy-derived-upstream-test.sh -- identify actual root pin writers, derivation calls and configure invocations.
BEGIN {FS="\t"}
function derive_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function derive_leaf(text) {sub(/.*\//,"",text);return text}
function derive_program(frame, command,base,first,i,arg) {
 command=names[frame];base=derive_leaf(command);first=1
 if(base~/^(sh|bash|dash|ksh|zsh|source|[.])$/) {
  for(i=1;i<=sizes[frame];i++) {
   arg=args[frame,i]
   if(arg~/^-[A-Za-z]*c[A-Za-z]*$/) {
    if(mode=="run" && args[frame,i+1]~/(^|[[:space:]\/])(cmake|shipyard-cmake)([[:space:]]|$)/)
     print "unresolved\t" lines[frame]
    return
   }
   if(arg=="--" || arg~/^-[A-Za-z]+$/)continue
   command=arg;base=derive_leaf(command);first=i+1;break
  }
 }
 if(mode=="hook") {
  if(roots[frame]!="") {
   if(base~/^(printf|echo)$/)print "writer\t" lines[frame] "\t" roots[frame]
   else if(command~/^[A-Za-z_][A-Za-z0-9_]*$/ && sizes[frame]==1 && args[frame,1]~/^[$][A-Za-z_][A-Za-z0-9_]*$/)
    print "writer\t" lines[frame] "\t" roots[frame] "\t" command
   else print "unresolved\t" lines[frame]
  }
  if(base=="eval")print "unresolved\t" lines[frame]
  return
 }
 sub(/^[.]\//,"",command)
 sub(/^[$](GITHUB_WORKSPACE|[{]GITHUB_WORKSPACE[}])\//,"",command)
 if(command==hook) {
  if(first>sizes[frame])print "derive\t" lines[frame]
  return
 } else if(command~/^([A-Za-z0-9_.-]+\/)*[A-Za-z0-9_.-]+[.]sh$/ &&
         command!~/(^|\/)\.\.?\// && command!~/^[.]shipyard\//)
  print "wrapper\t" lines[frame] "\t" command
 if(base~/^(cd|pushd|popd)$/)print "move\t" lines[frame]
 if(base!~/^(cmake|shipyard-cmake)$/)return
 for(i=first;i<=sizes[frame];i++) {
  arg=args[frame,i]
  if(arg~/^(-E|-P|--build|--install|--workflow|--open|--version|--help|--list-presets|--find-package)(=|$)/)return
 }
 print "configure\t" lines[frame]
}
$1=="start" && NF==4 && $2~/^[0-9]+$/ && $3~/^[0-9]+$/ {
 if($2 in names)invalid=1
 names[$2]=derive_decode($4);lines[$2]=$3;next
}
$1=="arg" && NF==3 && ($2 in names) {args[$2,++sizes[$2]]=derive_decode($3);next}
$1=="write" && NF==3 && ($2 in names) {
 target=derive_decode($3)
 if(target=="UPSTREAM_VERSION" || target=="./UPSTREAM_VERSION")roots[$2]="."
 else if(target~/^[$]([A-Za-z_][A-Za-z_0-9]*|[{][A-Za-z_][A-Za-z_0-9]*[}])\/UPSTREAM_VERSION$/) {
  sub(/\/UPSTREAM_VERSION$/,"",target);gsub(/[$}{]/,"",target);roots[$2]=target
 }
 next
}
$1=="end" && NF==2 && ($2 in names) {
 derive_program($2)
 for(i=1;i<=sizes[$2];i++)delete args[$2,i]
 delete sizes[$2];delete names[$2];delete lines[$2];delete roots[$2];next
}
{invalid=1}
END {for(frame in names)invalid=1;exit invalid?2:0}
