# platform: host-agnostic
# spec: tests/policy-archive-source-order-test.sh -- prove the same archive, requirements, staged root and component flow through the shared helpers.
BEGIN {FS="\t"}
function reject(status,message) {print message > "/dev/stderr";exit status}
function find_option(id,opt,  i,found) {
 for(i=2;i<argc[id];i++)if(ARG[id,i]==opt){
  if(found)reject(1,"duplicate " opt " in the archive recipe")
  found=i
 }
 return found ? ARG[id,found+1] : ""
}
function requires(id,  i,result,word) {
 for(i=2;i<=argc[id];i++){
  word=ARG[id,i]
  if(word=="--requires") {
   if(i==argc[id])reject(1,"missing declared requirement")
   result=result " " ARG[id,++i]
  } else if(word=="$@") {
   if(index(source[at[id]],"\"$@\"")==0 || !req_set)
    reject(2,"requirements use unsupported positional arguments")
   result=result slots
  }
 }
 return result
}
function expected(position,number,message) {
 if(position!=number)reject(1,message)
}
FILENAME==ARGV[1] {
 if(!continued && ($0~/^[ \t]*#/ || $0~/^[ \t]*$/))next
 if(!continued)first=FNR
 logical_line[FNR]=first
 line=$0
 sub(/^[ \t]*/,"",line)
 continued=sub(/[ \t]*\\$/,"",line)
 source[first]=source[first] (first==FNR ? "" : " ") line
 if(!continued)order[++lines]=first
 next
}
$1=="start" {
 pos=logical_line[$3];call[$2]=$4;at[$2]=pos;current[pos]=$2;calls[pos]++;next
}
$1=="arg" {ARG[$2,++argc[$2]]=$3;next}
$1=="write" {
 if($3!="2")unexpected_write[$2]=1
 next
}
END {
 if(continued)reject(2,"the package recipe ends during a shell continuation")
 package_root="$work/root"
 archives="$work/$archive"
 short_list="$repo/packaging/" product ".standalone-bundled"
 for(l=1;l<=lines;l++) {
  pos=order[l];line=source[pos];id=current[pos]
  if(line=="set -eu" && l==1){strict=1;continue}
  if(!strict)reject(2,"the package recipe must use strict sequential shell execution")
  if(stage==0) {
   if(line=="app=$1 prefix=$2 version=$3 out=$4" && !args_ready){args_ready=1;continue}
   if(line=="repo=$(cd \"$(dirname \"$0\")/..\" && pwd)" && !rooted){rooted=1;continue}
   if(line==". \"$repo/build/msc.sh\"" && rooted && !locator){locator=1;continue}
   if(line=="work=$(mktemp -d \"$out/." product "-pkg.XXXXXX\")" &&
      args_ready && rooted && locator && !work){work=1;continue}
   if(line=="archive=\"" product "-$version-macos-x86_64.tar.gz\"" && work){stage=1;continue}
   if(line~/^\[ "\$#" = 4 \] [|][|] \{ echo 'usage:[A-Za-z0-9 ._-]+' >&2; exit 2; \}$/ ||
      line~/^test -(x|s) "\$(app|prefix)\/[A-Za-z0-9._\/-]+"$/ ||
      line=="sh \"$repo/build/gate.sh\" \"$prefix\" >&2" || line=="mkdir -p \"$out\"" ||
      line=="trap 'rm -rf \"$work\"' EXIT" || line=="tree=\"$work/stage/usr/local/mavergreen/" product "\"" ||
      line=="mkdir -p \"$tree/share/doc/" product "\"" || line=="COPYFILE_DISABLE=1; export COPYFILE_DISABLE" ||
      line=="cp -pRP \"$prefix/.\" \"$tree/\"" || line=="cp \"$repo/README.md\" \"$tree/share/doc/" product "/\"")continue
   reject(2,"unresolved shell flow before the selected archive path")
  }
  if(stage>=1 && stage<6 && call[id]=="sh" && !unexpected_write[id] && calls[pos]==1 &&
     line~/^sh "\$SHIPYARD\/[a-z_]+[.]sh" .* >&2$/) {
   role=ARG[id,1]
   if(role=="$SHIPYARD/stage_standalone.sh") {
    expected(stage,1,"the standalone archive must be created first")
    if(argc[id]!=6 || ARG[id,2]!="$work/stage" || ARG[id,3]!=product || ARG[id,4]!="$version" ||
       ARG[id,5]!="x86_64" || ARG[id,6]!=archives)reject(1,"standalone staging writes a different archive")
    stage=2;continue
   }
   if(role=="$SHIPYARD/stage_pkg_from_archive.sh") {
    expected(stage,2,"package staging must follow standalone archive creation")
    if(ARG[id,argc[id]-2]!=archives || ARG[id,argc[id]-1]!=short_list || ARG[id,argc[id]]!=package_root ||
       find_option(id,"--repo")!="$repo")reject(1,"package staging must read that archive and its rooted bundled list")
    stage_requires=requires(id)
    stage=3;continue
   }
   if(role=="$SHIPYARD/stage_product.sh") {
    expected(stage,3,"the manifest must follow archive-derived staging")
    if(find_option(id,"--stage")!=package_root || find_option(id,"--product")!=product ||
       find_option(id,"--scripts-out")!="$work/scripts" || find_option(id,"--version")!="$version" ||
       requires(id)!=stage_requires)reject(1,"manifest staging must reuse the derived root and identical requires")
    stage=4;continue
   }
   if(role=="$SHIPYARD/build_component_pkg.sh") {
    expected(stage,4,"the package component must follow manifest staging")
    if(find_option(id,"--root")!=package_root || find_option(id,"--scripts")!="$work/scripts" ||
       find_option(id,"--version")!="$version" || find_option(id,"--out")!="$work/component.pkg")
     reject(1,"the component must package the archive-derived root and scripts")
    stage=5;continue
   }
   if(role=="$SHIPYARD/set_install_floor.sh") {
    expected(stage,5,"the final package must follow the derived component")
    if(!pkg || find_option(id,"--component")!="$work/component.pkg" ||
       find_option(id,"--out")!="$work/$pkg")reject(1,"the release package must wrap the component produced from that root")
    stage=6;continue
   }
  }
  if(stage==2 && line~/^ln -s [\.\/a-z0-9_-]+ "\$work\/[A-Za-z0-9_.-]+"$/)continue
  if(stage==2 && line~/^set -- --requires / && call[id]=="set" && calls[pos]==1 && !req_set) {
   for(i=2;i<=argc[id];i+=2) {
    if(ARG[id,i]!="--requires" || ARG[id,i+1]!~/^[a-z][a-z0-9-]*(>=[A-Za-z0-9_.+-]+)?$/)
     reject(2,"unresolved requires arguments in the package recipe")
    slots=slots " " ARG[id,i+1]
   }
   req_set=1;continue
  }
  if(stage==2 && line=="requires=\"libcxx22>=$(cat \"$repo/components/libcxx22/version\")\"" && !direct_pin) {
   direct_pin=1;continue
  }
  if(stage==5 && !pkg && line=="pkg=\"" product "-$version.pkg\""){pkg=1;continue}
  if(stage==6 && line~/^set -- variant=release arch=x86_64 prefix=\/usr\/local\/mavergreen\/[a-z0-9-]+ pkg="\$pkg" identifier=dev[.]mavergreen[.][a-z0-9_-]+( [a-zA-Z0-9_-]+="\$\(cat "\$repo\/[A-Za-z0-9_.\/-]+"\)")*$/ && !info) {
   info=1;continue
  }
  if(stage==6 && info && line~/^for tools in ("\$prefix\/build-tools[.]txt"|"\$\(dirname "\$prefix"\)\/build-tools[.]txt") "\$\(dirname "\$app"\)\/build-tools[.]txt"; do$/) {
   info=2;continue
  }
  if(stage==6 && info==2 && line=="while IFS= read -r line; do set -- \"$@\" \"$line\"; done < \"$tools\""){info=3;continue}
  if(stage==6 && info==3 && line=="done"){info=4;continue}
  if(stage==6 && info==4 && line=="sh \"$SHIPYARD/build-info.sh\" \"$work/build-info-release.txt\" \"$@\""){info=5;continue}
  if(stage==6 && info==5 && line=="mv \"$work/build-info-release.txt\" \"$out/build-info-release.txt\""){info=6;continue}
  if(stage==6 && (info==0 || info==6) && line=="mv \"$work/$archive\" \"$out/$archive\""){stage=7;continue}
  if(stage==7 && line=="mv \"$work/$pkg\" \"$out/$pkg\""){stage=8;continue}
  if(stage==8 && l==lines && line=="printf '%s\\n' \"$out/$pkg\""){stage=9;continue}
  reject(2,"unresolved shell flow at recipe line " pos)
 }
 if(stage!=9)reject(1,"the selected recipe does not emit its derived archive and package together")
 if(index(stage_requires,"$requires") && !direct_pin)reject(2,"the exact package requirement is unresolved")
 print product "-{version}-macos-x86_64.tar.gz\t" product "-{version}.pkg"
}
