# platform: host-agnostic
# spec: tests/policy-root-derived-test.sh -- model the closed startup commands that bind version and build entrypoints to their own checkout.
function clean(text) {
 sub(/^[ \t]+/,"",text)
 sub(/[ \t]+$/,"",text)
 return text
}
function unquote(text) {
 if(text~/^".*"$/)return substr(text,2,length(text)-2)
 return text
}
function binding(text, variable_name) {
 text=unquote(text)
 if(text~/^[$][(](CDPATH=(["]["]|\047\047)?[ \t]+)?cd[ \t]+/) {
  sub(/^[$][(](CDPATH=(["]["]|\047\047)?[ \t]+)?cd[ \t]+/,"",text)
  if(!sub(/[ \t]+&&[ \t]+pwd([ \t]+-P)?[)]$/,"",text))return "unknown"
  if(text=="\"$(dirname \"$0\")\"")return "script-directory"
  if(text=="\"$(dirname \"$0\")/..\"")return "checkout"
  if(text~/^"[$](SELF|HERE)\/[.][.]"$/) {
   variable_name=substr(text,3,length(text)-6)
   if(bound[variable_name]=="script-directory")return "checkout"
   return "unknown"
  }
  return "unknown"
 }
 if(text=="$PWD" || text=="$(pwd)" || text~/^[A-Za-z0-9_.\/-]+$/)return "foreign"
 if(text~/^[$](REPO_ROOT|MAVERICKS_ROOT|SELF|HERE)$/)return bound[substr(text,2)]
 if(text~/^[$][{](REPO_ROOT|MAVERICKS_ROOT|SELF|HERE)[}]$/)return bound[substr(text,3,length(text)-3)]
 return "unknown"
}
function locator_source(path) {
 if(path!~/^".*"$/)return 0
 path=unquote(path)
 if(path=="$SELF/msc.sh" && bound["SELF"]=="script-directory")return 1
 if(path=="$HERE/msc.sh" && bound["HERE"]=="script-directory")return 1
 return (path=="$ROOT/build/msc.sh" && version_wrapper && bound["ROOT"]=="checkout") ||
  (path=="$MAVERICKS_ROOT/build/msc.sh" && bound["MAVERICKS_ROOT"]=="checkout") ||
  (path=="$REPO_ROOT/build/msc.sh" && bound["REPO_ROOT"]=="checkout")
}
function build_source(path, variable_name) {
 if(path!~/^".*"$/)return ""
 path=unquote(path)
 if(path!~/^[$]((REPO_ROOT|MAVERICKS_ROOT)|[{](REPO_ROOT|MAVERICKS_ROOT)[}])\/build\/(lib|versions|msc)[.]sh$/)return ""
 sub(/\/build\/.*$/,"",path)
 variable_name=path;gsub(/[$}{]/,"",variable_name)
 return variable_name
}
function row(verdict,why) {print verdict "\t" why;evaluated=1}
# spec: tests/policy-version-wrapper-test.sh -- quoted forwarding and rooted shared dispatch are part of the public version entrypoint.
function version_dispatch(text, root_name) {
 if(text!~/^exec sh "[$](SHIPYARD|SHIPYARD_SCRIPTS)\/(version|self-upstream-version)[.]sh"([ \t]|$)/)return 0
 if(text~/^exec sh "[$](SHIPYARD|SHIPYARD_SCRIPTS)\/self-upstream-version[.]sh" --root "[$](ROOT|REPO_ROOT|MAVERICKS_ROOT)" "[$]@"$/) {
  root_name=text
  sub(/.*--root "[$]/,"",root_name);sub(/".*$/,"",root_name)
 } else if(text~/^exec sh "[$](SHIPYARD|SHIPYARD_SCRIPTS)\/version[.]sh" "[$]@"$/)
  root_name="MAVERICKS_ROOT"
 else {
  row("fail","the version wrapper must forward all caller arguments with quoted \"$@\"")
  return 1
 }
 if(hook_unbound)row("blocked","the root pin derivation cannot be bound to a required tracked writer")
 else if(opaque)row("blocked","unresolved wrapper commands can change the shared version handoff")
 else if(bound[root_name]!="checkout" || (text!~/ --root / && !exported[root_name]))
  row("fail","the shared version wrapper does not bind its script-relative checkout")
 else if(!locator || !canonical)
  row("blocked","the shared version wrapper cannot bind its tracked Shipyard locator")
 else row("pass","the checkout-rooted wrapper forwards all caller arguments to the shared version helper")
 return 1
}
function inspect(text, suffix,name,set_value,path) {
 if(version_wrapper && text~/^set -e(u)?$/)errexit=1
 if(version_wrapper && (text=="sh \"$SELF/derive-upstream-version.sh\"" ||
    text=="sh \"$SELF/derive-upstream-version.sh\" > /dev/null" ||
    text=="[ -f \"$MAVERICKS_ROOT/UPSTREAM_VERSION\" ] || sh \"$SELF/derive-upstream-version.sh\"")) {
  if(!hook_bound || !errexit || bound["SELF"]!="script-directory" || bound["MAVERICKS_ROOT"]!="checkout")
   hook_unbound=1
  return
 }
 if(text=="" || text~/^#/ || text~/^set -e(u)?$/ || text=="umask 022")return
 if(version_wrapper && version_dispatch(text))return
 if(kind=="version" && text~/^exec sh "[$](SHIPYARD|SHIPYARD_SCRIPTS)\/version[.]sh" "[$]@"$/) {
  if(opaque)row("blocked","the wrapper startup includes unresolved commands before the shared version handoff")
  else if(bound["MAVERICKS_ROOT"]!="checkout" || !exported["MAVERICKS_ROOT"])
   row("fail","the shared version wrapper does not export a root derived from its own location")
  else if(!locator || !canonical)row("blocked","the wrapper could not bind its startup to the canonical tracked locator")
  else row("pass","the wrapper exports its script-relative checkout root before delegating to the shared version helper")
  return
 }
 if(text~/^[.][ \t]+/) {
  path=text;sub(/^[.][ \t]+/,"",path)
  if(kind=="build" && (name=build_source(path))!="") {
   if(opaque)row("blocked","the build startup includes unresolved commands before its repo-local helper")
   else if(bound[name]=="foreign" || bound[name]=="script-directory")row("fail","the build sources its helper through a root unrelated to its own location")
   else if(bound[name]!="checkout")row("blocked","the source root of the build helper could not be established")
   else row("pass","the build derives its checkout root from its own location before sourcing the local helper")
   return
  }
  if(kind=="version" && locator_source(path)) {locator=1;return}
 }
 if(text~/^export (MAVERICKS_ROOT|REPO_ROOT|MAVERICKS_UPSTREAM_FILE)$/) {
  exported[substr(text,8)]=1;return
 }
 if(text~/^(export[ \t]+)?(MAVERICKS_ROOT|REPO_ROOT|SELF|HERE)=/ || (version_wrapper && text~/^ROOT=/)) {
  if(sub(/^export[ \t]+/,"",text))exported[substr(text,1,index(text,"=")-1)]=1
  suffix=text
  if(sub(/^.*;[ \t]+export[ \t]+/,"",suffix) && suffix~/^(MAVERICKS_ROOT|REPO_ROOT)$/) {
   sub(/;[ \t]+export[ \t]+(MAVERICKS_ROOT|REPO_ROOT)$/,"",text);exported[suffix]=1
  }
  name=substr(text,1,index(text,"=")-1);set_value=binding(substr(text,index(text,"=")+1))
  if(set_value=="" || set_value=="unknown")opaque=1
  bound[name]=set_value
  return
 }
 if(kind=="version" && text~/^MAVERICKS_UPSTREAM_FILE="[$]MAVERICKS_ROOT\/UPSTREAM_VERSION"(; export MAVERICKS_UPSTREAM_FILE)?$/)return
 if(kind=="version" && text~/^\[ -f "[$]MAVERICKS_UPSTREAM_FILE" \] \|\| \{ echo "[^"$`\\]*" >&2; exit 1; \}$/)return
 opaque=1
}
!evaluated {inspect(clean($0))}
END {
 if(!evaluated && version_wrapper)row("fail","the version entrypoint has no canonical shared version handoff")
 else if(!evaluated)row("not-applicable","no supported root-sensitive handoff was observed in this entrypoint")
}
