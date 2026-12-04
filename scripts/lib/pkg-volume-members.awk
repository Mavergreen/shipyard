# platform: host-agnostic
# spec: tests/policy-pkg-volume-test.sh -- interpret only native payload listing fields and existing component install-locations; names must agree with native nonverbose listing first.
function safe(p) {return p!~/^\// && p!~/(^|\/)\.\.?($|\/)/ && p!~/\/\/|["\\\001-\037\177]/}
function parents(p) {while(p!="") {print p >> locations;if(p!~/\//)break;sub(/\/[^\/]*$/,"",p)}}
BEGIN {
 original_location=location
 if(location!~/^\// || location~/&[^;]*;/)bad=1
 sub(/^\//,"",location);sub(/\/$/,"",location)
 if(location!="" && !safe(location))bad=1
 print "." >> locations;parents(location)
}
FILENAME==ARGV[1] {if(NF!=2 || $1 in links || $2=="" || $2~/["\\\001-\037\177]/)bad=1;links[$1]=$2;next}
{
 if(NF!=4 || seen[$1]++ || $3!~/^[0-9]+$/ || $4!~/^[0-9]+$/)bad=1
 p=$1;sub(/^[.]\//,"",p)
 if(p==".")p=""
 mode=$2;kind=""
 if(length(mode)>=4 && substr(mode,length(mode)-3,1)!="0")bad=1
 if(mode~/^10[0-7][0-7][0-7][0-7]$/){kind="file";permission=substr(mode,3)}
 else if(mode~/^4[0-7][0-7][0-7][0-7]$/){kind="dir";permission=substr(mode,2)}
 else if(mode~/^12[0-7][0-7][0-7][0-7]$/){kind="symlink";permission="-"}
 else bad=1
 if(kind=="dir")sub(/\/$/,"",p)
 if((p!="" && !safe(p)) || (p=="" && kind!="dir"))bad=1
 if(p=="")root++
 target="-"
 if(kind=="symlink") {if(!($1 in links))bad=1;target=links[$1];used[$1]=1}
 if(kind!="symlink"){sub(/^0+/,"",permission);if(permission=="")permission="0"}
 if(location!="")p=location (p!="" ? "/" p : "")
 if(p=="")p="."
 if(manifest_origins!="" && p~/^usr\/local\/mavergreen\/[^\/]+\/mavergreen[.]plist$/)
  print "origin\t" p "\t" component_id "\t" original_location "\t" kind >> manifest_origins
 print p "\t" kind "\t" permission "\t" target
}
END {for(p in links)if(!used[p])bad=1;exit bad || root!=1 ? 1 : 0}
