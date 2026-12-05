# platform: host-agnostic
# spec: tests/policy-arm64-eligibility-test.sh -- only explicit configure and build commands after the family CMake installation qualify.
BEGIN {FS="\t"}
FILENAME==ARGV[1] {
 if($0~/^arm64 usr\/local\/mavergreen\/cmake\/bin\/\* /) declarations++
 next
}
FILENAME==ARGV[2] && $1=="scalar" {
 preset[$2]=$4
 if($2~/^[$]\/include\/[0-9]+$/ &&
    $4=="/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/mavericks-presets.json") includes++
 if($4=="x86_64" && $2~/^[$]\/(configure|build)Presets\/[0-9]+\/name$/) {
  group=$2;sub(/\/name$/,"",group)
  if(group~/configurePresets/){config=group;configs++}
  else {build=group;builds++}
 }
 next
}
FILENAME==ARGV[3] && $1=="scalar" {flow[$2]=$4}
FILENAME==ARGV[3] && $1=="map" && $2~/^[$]\/jobs\/[A-Za-z0-9_-]+\/steps\/[0-9]+$/ {
 split($2,p,"/");steps[p[3],++count[p[3]]]=$2
}
function active(step) {
 return (flow[step "/if"]=="" || flow[step "/if"]=="success()") &&
        (flow[step "/continue-on-error"]=="" || flow[step "/continue-on-error"]=="false") &&
        flow[step "/working-directory"]=="" &&
        (flow[step "/shell"]=="" || flow[step "/shell"]~/^(sh|bash)$/)
}
END {
 if(declarations!=1 || includes!=1 || configs!=1 || builds!=1 ||
    preset[config "/inherits"]!="mavericks-x86_64" ||
    preset[build "/configurePreset"]!="x86_64")exit 1
 for(k in preset)if(index(k,config "/cacheVariables/")==1 || k==config "/toolchainFile")exit 1
 for(job in count) {
  prefix="$/jobs/" job
  if(flow[prefix "/runs-on"]!="macos-26" || !active(prefix) ||
     !active(prefix "/defaults/run") || !active("$/defaults/run"))continue
  checked_out=0;installed=0;configured=0
  for(i=1;i<=count[job];i++) {
   step=steps[job,i]
   if(!active(step))continue
   if(tolower(flow[step "/uses"])~/^actions\/checkout@v[0-9]+$/ &&
      flow[step "/with/repository"]=="" && flow[step "/with/ref"]=="" &&
      flow[step "/with/path"]=="")checked_out=1
   if(checked_out && flow[step "/uses"]~/^Mavergreen\/shipyard\/[.]github\/actions\/install@v1([.][0-9]+[.][0-9]+)?$/) installed=1
   if(!installed)continue
   body=flow[step "/run"]
   if(body~/^shipyard-cmake --preset x86_64( -D[A-Za-z_][A-Za-z0-9_]*=[A-Za-z0-9_.-]+)*$/)configured=1
   if(configured && body=="shipyard-cmake --build --preset x86_64") {
    if(found!="" && found!=job)exit 1
    found=job
   }
  }
 }
 if(found=="")exit 1
 print found
}
