# platform: host-agnostic
# spec: tests/policy-artifact-test.sh -- expected file membership and expected content observations are distinct obligations; a complete list of names cannot stand in for package/archive/feed measurements.
!go_trimpath_only && FILENAME==ARGV[1] {
 if($1=="artifact") {expected[$4]=$3;digest[$4]=$7;n++}
 next
}
# spec: tests/policy-artifact-go-trimpath-test.sh -- ordinary streams with a completion marker use the same path and slice coverage as inventory-bound streams.
$1=="go-trimpath-scans-complete" {
 if(NF!=1 || ++go_complete>1)bad=1
 next
}
$1=="go-trimpath-scan" {
 key=$2 SUBSEP $3
 if((NF!=3 && NF!=4) || (NF==4 && $4!~/^[0-9]+$/) ||
    (!go_trimpath_only && !($2 in expected)) || go_scan[key]++)bad=1
 if(NF==4)go_expected[key]=$4+0
 next
}
$1=="go-trimpath" {
 if(NF!=5 || (!go_trimpath_only && !($2 in expected)) || $5!~/^(yes|no|unreadable)$/ ||
    go_slice[$2 SUBSEP $3 SUBSEP $4]++)bad=1
 go_results[$2 SUBSEP $3]++
 next
}
$1=="macho" {
 if((!go_trimpath_only && !($2 in expected)) || NF!=8 || length($8)!=64 || $8~/[^a-f0-9]/)bad=1
 macho_path[$2 SUBSEP $3]=1
 macho_slice[$2 SUBSEP $3 SUBSEP $4]=1
 if(!go_trimpath_only && expected[$2]=="program") {
  if($3!=$2 || $8!=digest[$2] || slices[$2 SUBSEP $4]++)bad=1
  typed[$2]++
 }
 next
}
go_trimpath_only {next}
$1=="asset" {
 if(NF!=3 || !($2 in expected) || assets[$2]++ || $3!~/^[0-9]+$/)bad=1
 next
}
$1~/^(pkg|standalone|appcast|notes-render|build-info)$/ {
 kind=($1=="pkg" ? "package" : ($1=="appcast" ? "feed" : ($1=="notes-render" ? "notes" : $1)))
 if(!($2 in expected) || expected[$2]!=kind)bad=1
 if(($1=="pkg" && (NF!=5 || $3=="unreadable")) || ($1=="standalone" && (NF<3 || $3!~/^(ok|fail)$/)) || ($1=="appcast" && NF!=6) || ($1=="notes-render" && (NF!=3 || length($3)!=64 || $3~/[^a-f0-9]/)) || ($1=="build-info" && NF<4))bad=1
 if($1=="pkg" && $5~/^dev[.]mavergreen[.].*[.]part-/)multipart_selected[$2]=1
 if($1=="standalone") standalone[$2]=$3
 typed[$2]++
 next
}
$1~/^(standalone-derivation|bundled-requires|archive-primary)$/ {
 paired=$2
 if(!sub(/-macos-(universal|x86_64|arm64)[.]tar[.]gz$/, ".pkg", paired) || paired!=$4 ||
    expected[$2]!="standalone" || expected[$4]!="package" || NF!=5 || binding[$1 SUBSEP $2]++ ||
    $3!~/^(pass|fail)$/ || ($3=="pass" && $5!="-"))bad=1
 if($1=="standalone-derivation")derivation[$2]=$3
 else if($1=="bundled-requires")bundled[$2]=$3
 else archive_route[$2]=$3
 next
}
$1=="standalone-checks" {
 if(expected[$2]!="standalone" || NF!=6 || $3!~/^(pass|fail)$/ ||
    $4!~/^(pass|fail|not-applicable|exempt-with-record)$/ ||
    $5!~/^(pass|fail|not-applicable|exempt-with-record)$/ ||
    $6!~/^(pass|fail|not-applicable|exempt-with-record)$/ || standalone_checks[$2]++ ||
    ($3=="pass" && $4=="not-applicable"))bad=1
 standalone_shape[$2]=$3
 if($4=="fail" || $5=="fail")relocation_failed[$2]=1
 if($3=="fail" || $4=="fail" || $5=="fail" || $6=="fail") standalone_failure[$2]=1
 next
}
$1=="standalone-relocation" {
 if(expected[$2]!="standalone" || NF!=3 || $3!~/^(pass|fail|not-applicable|exempt-with-record)$/ || relocation[$2]++)bad=1
 relocation_result[$2]=$3
 if($3=="fail")standalone_failure[$2]=1
 next
}
function notes_hash(s) {return length(s)==64 && s~/^[a-f0-9]+$/}
$1=="notes-standalone" {
 if(expected[$2]!="notes" || NF!=3 || note_sections[$2]++ ||
    ($3!="none" && $3!="duplicate" && !notes_hash($3)))bad=1
 next
}
$1=="standalone-notes-view" {
 if(expected[$2]!="standalone" || NF!=3 || archive_views[$2]++ ||
    ($3!="unreadable" && !notes_hash($3)))bad=1
 next
}
$1=="notes-standalone-requires" {
 if(expected[$2]!="notes" || NF!=4 || note_requirements[$2]++ ||
    ($3!="-" && $3!~/^[A-Za-z0-9][A-Za-z0-9._+-]*[.]tar[.]gz$/) ||
    ($4!="none" && $4!="invalid" && !notes_hash($4)))bad=1
 next
}
$1=="standalone-requires-view" {
 if(expected[$2]!="standalone" || NF!=3 || requirement_views[$2]++ ||
    ($3!="none" && $3!="unreadable" && !notes_hash($3)))bad=1
 next
}
$1=="installs" {
 if(expected[$2]!="package" || NF!=3 || $3~/^\/|\/\/|\/$/ ||
    ("/" $3 "/")~/\/\.\.?\// || installed[$2 SUBSEP $3]++)bad=1
 if($3~/^usr\/local\/mavergreen\/[^\/]+\/share\/porthole\/presets\/[^\/]+[.]conf$/)preset[$2 SUBSEP $3]=1
 next
}
$1=="preset-icon-source" {
 if(expected[$2]!="package" || NF!=5 || $4!~/^(pass|fail)$/ || ($4=="pass" && $5!="-") || preset_source[$2 SUBSEP $3]++)bad=1
 next
}
$1=="derived" {
 if(NF==6 && $4~/^dev[.]mavergreen[.][A-Za-z0-9_.-]+-updatecheck$/)
  updater_agent[$2]="Library/LaunchAgents/" $4 ".plist"
 next
}
$1=="shipyard-updater-adaptive" {
 if(expected[$2]!="package" || NF!=4 || $3!~/^(pass|fail)$/ || ($3=="pass" && $4!="-") || adaptive_updater[$2]++)bad=1
 next
}
$1=="multipart-package-layout" {
 if(expected[$2]!="package" || NF!=4 || $3!~/^(pass|fail|not-applicable)$/ || ($3!="fail" && $4!="-") || multipart_seen[$2]++)bad=1
 multipart_result[$2]=$3
 next
}
$1=="required-symbol-purpose" {
 if(expected[$2]!="package" || NF!=4 || $3!~/^(pass|fail)$/ ||
    ($3=="pass" && $4!="-") || required_symbol[$2]++)bad=1
 next
}
$1=="updater-agent-mode" {
 if(expected[$2]!="package" || NF!=5 || $4!~/^(pass|fail)$/ || ($4=="pass" && $5!="-") ||
    updater_mode[$2 SUBSEP $3]++)bad=1
 next
}
$1~/^(bundle|launchd)$/ {
 if(expected[$2]!="package" || NF!=4 || identities[$1 SUBSEP $2 SUBSEP $3]++)bad=1
 next
}
$1~/^(manifest|component)$/ {
 if(expected[$2]!="package" || ($1=="manifest" && NF!=5) || ($1=="component" && NF!=3))bad=1
 if($1=="manifest")manifest[$2 SUBSEP $3]=1
 if($1=="component" && $3~/^dev[.]mavergreen[.].*[.]part-/)multipart_selected[$2]=1
 next
}
$1=="manifest-origin" {
 if(expected[$2]!="package" || NF!=6 || $6!~/^(file|dir|symlink)$/ || origins[$2 SUBSEP $3]++)bad=1
 next
}
$1=="macho-signature" {
 if(NF!=5 || !($2 in expected) || $5!~/^(present|absent)$/ || signature[$2 SUBSEP $3 SUBSEP $4]++)bad=1
 next
}
END {
 for(p in macho_path)if(go_scan[p]!=1)bad=1
 for(p in go_scan) {
  if(!(p in macho_path) || (go_complete && !(p in go_expected)) ||
     ((p in go_expected) && go_results[p]!=go_expected[p]))bad=1
 }
 for(p in go_slice)if(!(p in macho_slice))bad=1
 if(go_trimpath_only)exit (bad || go_complete!=1) ? 2 : 0
 for(p in archive_route)
  if(!(p in derivation) || (archive_route[p]=="pass" && derivation[p]!="pass"))bad=1
 for(p in bundled)
  if(!(p in derivation) || (bundled[p]=="fail" && derivation[p]!="fail"))bad=1
 for(p in derivation)
  if(derivation[p]=="pass" && bundled[p]!="pass")bad=1
 for(m in manifest) {
  split(m, member, SUBSEP)
  if(member[2]=="shipyard")expected_adaptive_updater[member[1]]=1
  if(member[2]=="go127")expected_symbol[member[1]]=1
  if(member[2] in updater_agent) {
   key=member[1] SUBSEP updater_agent[member[2]]
   if(key in installed) expected_updater_mode[key]=1
  }
 }
 for(key in expected_adaptive_updater)if(adaptive_updater[key]!=1)bad=1
 for(key in adaptive_updater)if(!(key in expected_adaptive_updater))bad=1
 for(key in expected_symbol)if(required_symbol[key]!=1)bad=1
 for(key in required_symbol)if(!(key in expected_symbol))bad=1
 for(key in expected_updater_mode)if(updater_mode[key]!=1)bad=1
 for(key in updater_mode)if(!(key in expected_updater_mode))bad=1
 for(p in preset)if(preset_source[p]!=1)bad=1
 for(p in preset_source)if(!(p in preset))bad=1
 for(p in macho_slice)if(signature[p]!=1)bad=1
 for(p in signature)if(!(p in macho_slice))bad=1
 for(p in expected) {
  if(!assets[p])bad=1
  if(expected[p]!="data" && !typed[p])bad=1
  if(expected[p]=="notes" && (note_sections[p]!=1 || note_requirements[p]!=1))bad=1
  if(expected[p]=="package" && (multipart_seen[p]!=1 || (p in multipart_selected && multipart_result[p]=="not-applicable")))bad=1
  if(expected[p]=="standalone" && (standalone_checks[p]!=1 || relocation[p]!=1 || archive_views[p]!=1 || requirement_views[p]!=1 ||
     (standalone_failure[p] && standalone[p]!="fail") ||
     (standalone_shape[p]=="pass" && relocation_result[p]=="not-applicable") ||
     (relocation_failed[p] && relocation_result[p]!="fail")))bad=1
  if(expected[p]~/^(package|standalone|feed|notes)$/ && typed[p]!=1)bad=1
 }
 exit (bad || !n) ? 2 : 0
}
