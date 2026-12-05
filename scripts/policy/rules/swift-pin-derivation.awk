# platform: host-agnostic
# spec: tests/check-ingredient-pins-test.sh -- read strict Swift pin declarations without executing the file.
function failure(message) {
 print "check-ingredient-pins: " message > "/dev/stderr"
 failed=1
}
function bind_refs(value, normalized, token) {
 normalized=""
 while(match(value,/\$[A-Z][A-Z0-9_]*/)) {
  token=substr(value,RSTART+1,RLENGTH-1)
  normalized=normalized substr(value,1,RSTART-1) "${" token "}"
  value=substr(value,RSTART+RLENGTH)
 }
 return normalized value
}
function assign(line, key,rest,mark,end,body,tail,dollar) {
 if(!match(line,/^(export[ \t]+)?[A-Z][A-Z0-9_]*=/))return 0
 key=substr(line,1,RLENGTH-1)
 sub(/^export[ \t]+/,"",key)
 declared[key]=1
 rest=substr(line,RLENGTH+1);mark=substr(rest,1,1)
 if(mark=="\"" || mark=="'") {
  end=index(substr(rest,2),mark)+1
  if(end==1)return 0
  body=substr(rest,2,end-2)
  tail=substr(rest,end+1)
 } else {
  match(rest,/^[^ \t]*/)
  body=substr(rest,1,RLENGTH)
  tail=substr(rest,RLENGTH+1)
  if(body~/[^A-Za-z0-9_.\/:$+{}-]/)return 0
 }
 if(tail!="" && tail!~/^[ \t]+(#.*)?$/)return 0
 if(mark!="'") {
  if(index(body,"\\") || index(body,"`"))return 0
  body=bind_refs(body)
  dollar=body;gsub(/\$\{[A-Z][A-Z0-9_]*\}/,"",dollar)
  if(index(dollar,"$"))return 0
 }
 count[key]++;order[key]=FNR;value[key]=body;quoted[key]=mark=="'"
 return 1
}
function require_tag(tag,pin, expected) {
 expected="swift-${" pin "}-RELEASE"
 if(count[pin]!=1 || value[pin]!~/^[0-9]+[.][0-9]+([.][0-9]+)?$/)
  failure(pin " must be one literal Swift release version")
 if(count[tag]!=1 || quoted[tag] || value[tag]!=expected || order[tag]<=order[pin])
  failure(tag " must derive from the earlier " pin " declaration")
}
function require_tool_path(key, locator,uses_version,uses_tag) {
 if(!(key in count))return
 locator=value[key]
 sub(/[?#].*$/,"",locator)
 if(key=="TOOLCHAIN_ASSET")sub(/^.*\//,"",locator)
 else if(!sub(/^[A-Za-z][A-Za-z0-9+.-]*:\/\/[^\/]+\//,"",locator))locator=""
 uses_version=index(locator,"${SWIFT_VERSION}")
 uses_tag=index(locator,"${SWIFT_TAG}")
 if(quoted[key] || !(uses_version || uses_tag) || tolower(locator)~/swift-[0-9]+([.][0-9]+)+-release/ ||
    (uses_version && order[key]<=order["SWIFT_VERSION"]) || (uses_tag && order[key]<=order["SWIFT_TAG"]))
  failure(key " must derive from the earlier Swift release pin")
}
{
 line=$0;sub(/^[ \t]*/,"",line)
 if(line=="" || line~/^#/)next
 if(!assign(line) && !unavailable)unavailable=FNR
}
END {
 if(!("SWIFT_TAG" in declared) && !("SWIFT_SHA" in declared) && !("TOOLCHAIN_URL" in declared) &&
    !("TOOLCHAIN_ASSET" in declared) && !("LLVM_SWIFT_RELEASE" in declared) && !("CMARK_SWIFT_RELEASE" in declared))exit 0
 if(unavailable) {
  print "check-ingredient-pins: unsupported Swift pin assignment at line " unavailable > "/dev/stderr"
  exit 2
 }
 for(key in count)if(key~/^(SWIFT_VERSION|SWIFT_TAG|LLVM_SWIFT_RELEASE|LLVM_TAG|CMARK_SWIFT_RELEASE|CMARK_TAG|TOOLCHAIN_URL|TOOLCHAIN_ASSET)$/ && count[key]!=1)
  failure("duplicate " key " declaration")
 require_tag("SWIFT_TAG","SWIFT_VERSION")
 if(("LLVM_TAG" in count) || ("LLVM_SWIFT_RELEASE" in count) || ("LLVM_SHA" in count))require_tag("LLVM_TAG","LLVM_SWIFT_RELEASE")
 if(("CMARK_TAG" in count) || ("CMARK_SWIFT_RELEASE" in count) || ("CMARK_SHA" in count))require_tag("CMARK_TAG","CMARK_SWIFT_RELEASE")
 require_tool_path("TOOLCHAIN_URL")
 require_tool_path("TOOLCHAIN_ASSET")
 if(failed)exit 1
 print "check-ingredient-pins: source-derived Swift tags and toolchain paths verified"
}
