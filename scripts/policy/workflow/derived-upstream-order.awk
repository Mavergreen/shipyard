# platform: host-agnostic
# spec: tests/policy-derived-upstream-test.sh -- a fresh checkout invalidates earlier derivation and configure waits for the required hook.
BEGIN {FS="\t"}
function derive_order_trim(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function derive_mandatory_line(line,index_line, prior,i,depth) {
 for(i=1;i<index_line;i++) {
  prior=derive_order_trim(source_lines[i])
  if(prior~/^#/)continue
  if(prior~/^(case|if|for|while|until)[ \t]/ && prior!~/[ \t;](esac|fi|done)$/)depth++
  if(prior~/^(esac|fi|done)([ \t]+#.*)?$/)depth--
  if(prior~/^[A-Za-z_][A-Za-z_0-9]*[ \t]*[(][)][ \t]*[{][ \t]*$/)depth++
  if(prior=="{")depth++
  if(prior=="}")depth--
  if(depth==0 && (prior~/^(exit|return)([ \t;]|$)/ ||
     prior~/^set[ \t]+([+][A-Za-z]*e[A-Za-z]*|[+]o[ \t]+errexit)([ \t;]|$)/))return 0
 }
 line=derive_order_trim(line)
 return depth==0 && line!~/[|;&]/ &&
  (line~/^((\/bin\/)?(sh|bash)[ \t]+|[.]?\/)/ ||
   line~/^[A-Za-z_][A-Za-z_0-9]*="[$][(](\/bin\/)?(sh|bash)[ \t]+/)
}
FILENAME==ARGV[1] {source_lines[FNR]=$0;next}
$1=="move" {moved=1;next}
$1=="derive" && NF==2 {
 print (!moved && derive_mandatory_line(source_lines[$2],$2)?"derive":"unbound-derive")
 next
}
$1=="wrapper" && NF==3 {print (moved?"unbound-wrapper":"wrapper") "\t" $3;next}
$1=="unresolved" && NF==2 {print "unbound-configure";next}
$1=="configure" && NF==2 {print (moved?"unbound-configure":"configure");next}
{invalid=1}
END {exit invalid?2:0}
