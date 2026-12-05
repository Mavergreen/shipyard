# platform: host-agnostic
# spec: tests/policy-notes-transfer-test.sh -- review every intervening step between the direct generator and selected upload.
#       tests/policy-ingredient-notes-route-test.sh also requires the appcast to read this path.
BEGIN {FS="\t"}
function notes_reject(status,message) {print message > "/dev/stderr";exit status}
function notes_trim(text) {sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text);return text}
function notes_expression(text) {
 text=notes_trim(text)
 if(text~/^[$][{][{].*[}][}]$/)return notes_trim(substr(text,4,length(text)-5))
 return ""
}
function notes_step_required(step, condition) {
 condition=notes_trim(value[step "/if"])
 return (condition=="" || condition=="success()" || notes_expression(condition)=="success()") &&
  (!(step "/continue-on-error" in kind) ||
   (type[step "/continue-on-error"]=="boolean" && value[step "/continue-on-error"]=="false"))
}
function notes_step_in_root(step, job, shell,cwd) {
 shell=value[step "/shell"];if(shell=="")shell=value[job "/defaults/run/shell"]
 if(shell=="")shell=value["$/defaults/run/shell"]
 cwd=value[step "/working-directory"];if(cwd=="")cwd=value[job "/defaults/run/working-directory"]
 if(cwd=="")cwd=value["$/defaults/run/working-directory"]
 return (cwd=="" || cwd==".") && (shell=="" || shell=="sh" || shell=="bash")
}
function notes_same_checkout(step, ref,repo,path) {
 ref=value[step "/with/ref"];repo=value[step "/with/repository"];path=value[step "/with/path"]
 return notes_step_required(step) && (ref=="" || notes_expression(ref)=="github.sha") &&
  (repo=="" || notes_expression(repo)=="github.repository") && (path=="" || path==".")
}
function notes_word_list(line,words, i,ch,quote,word,armed,n) {
 for(i in words)delete words[i]
 for(i in notes_operator)delete notes_operator[i]
 notes_has_operator=0
 if(line~/[`\\]|[$][(]/)return 0
 for(i=1;i<=length(line);i++) {
  ch=substr(line,i,1)
  if(quote!="") {
   if(ch==quote)quote=""
   else word=word ch
  } else if(ch=="\"" || ch=="\047") {
   quote=ch;armed=1
  } else if(ch~/^[ \t]$/) {
   if(armed)words[++n]=word
   word="";armed=0
  } else if(ch=="#" && !armed)break
  else if(ch~/^[|<>]$/) {
   if(armed)words[++n]=word
   word="";armed=0
   if(ch==">" && substr(line,i+1,1)==">") {ch=">>";i++}
   words[++n]=ch;notes_operator[n]=notes_has_operator=1
  } else if(ch~/^[;&()]$/)return 0
  else {word=word ch;armed=1}
 }
 if(quote!="")return 0
 if(armed)words[++n]=word
 return n
}
function notes_path(text, prefix) {
 sub(/^[.]\//,"",text)
 if(mode=="transfer" && text~/^[$]RUNNER_TEMP\//) {
  prefix="$RUNNER_TEMP/";sub(/^[$]RUNNER_TEMP\//,"",text)
 }
 if(text!~/^[A-Za-z0-9_][A-Za-z0-9_.\/-]*$/ || text~/(^|\/)\.\.?($|\/)|\/\//)return ""
 return prefix text
}
function notes_shared_helper(word,name) {
 return known[name] && (word=="scripts/" name || word=="./scripts/" name)
}
function notes_writes_path(words, n, i) {
 for(i=1;i<n;i++)if(notes_operator[i] && (words[i]==">" || words[i]==">>") && notes_path(words[i+1])==notes)return 1
 return 0
}
function notes_signer_step(words,n, i,key,path,feed,product,note_count,feed_count,product_count) {
 if(!notes_shared_helper(words[2],"sign_and_appcast.sh") || !known["gen_appcast.sh"])return 2
 for(i=3;i<=n;i++) {
  key=words[i]
  if(key=="--allow-key-change")continue
  if(key!~/^--(product|feed-dir|channel-title|version|pkg-url|notes-file|pkg|min-os|pubkey|key-change-reason)$/ || i==n ||
     words[i+1]~/^--/ || notes_operator[i+1])
   return 2
  if(key=="--notes-file") {note_count++;path=notes_path(words[i+1])}
  if(key=="--feed-dir") {feed_count++;feed=notes_path(words[i+1])}
  if(key=="--product") {product_count++;product=words[i+1]}
  if(key=="--pkg" && words[i+1]!~/[.]pkg$/)return 2
  i++
 }
 if(note_count!=1 || path!=notes || feed_count!=1 || feed!=notes_parent)return 1
 if(product_count!=1 || product!~/^[A-Za-z0-9_-]+$/)return 2
 signer_product=product
 return 0
}
function notes_verify_line(line, words,n,status) {
 if(line=="" || line~/^#/ || line~/^set -e(u)?$/ ||
    line~/^[A-Za-z_][A-Za-z_0-9]*=\047[$][{][{][ \t]*(steps|needs)[.][A-Za-z_0-9-]+[.]outputs[.][A-Za-z_0-9-]+[ \t]*[}][}]\047$/)
  return 0
 n=notes_word_list(line,words)
 if(!n)return 2
 if(notes_writes_path(words,n))
  notes_reject(3,"an intervening shell step rewrites the generated notes path")
 if(words[1]=="echo" && !notes_has_operator && line!~/[$]/)return 0
 if(n==3 && words[1]=="ls" && words[2]=="-l" && notes_path(words[3])==notes_parent)return 0
 if(words[1]!~/^(sh|\/bin\/sh)$/)return 2
 if(words[2]~/^(\.\/)?scripts\/sign_and_appcast[.]sh$/) {
  status=notes_signer_step(words,n)
  if(status==1)notes_reject(3,"the appcast does not consume the generated notes path")
  if(status==2)notes_reject(2,"the appcast command cannot be bound to the shared signer or its supported arguments")
  if(!notes_step_required(current_step))notes_reject(3,"the appcast consumer must be a required successful step")
  signer++
  return 0
 }
 if(n==2 && notes_shared_helper(words[2],"assert-tree-clean.sh"))return 0
 if((n==6 || n==8) && notes_shared_helper(words[2],"assert_appcast_upgradeable.sh") &&
    words[3]=="--appcast" && notes_path(words[4])~/[.]xml$/ &&
    index(notes_path(words[4]),notes_parent "/")==1 && words[5]=="--version" &&
    (n==6 || words[7]=="--tag-glob"))return 0
 if(n==7 && notes_shared_helper(words[2],"artifact-facts.sh") && notes_path(words[3])==notes_parent &&
    notes_operator[5] && words[5]=="|" && words[6]=="sh" && notes_shared_helper(words[7],"check-artifact-conformance.sh"))return 0
 return 2
}
FILENAME==ARGV[1] {known[$1]=1;next}
$1~/^(map|list|scalar)$/ {
 path=decode($2);kind[path]=$1;type[path]=$3;value[path]=decode($4)
}
END {
 job=generator;sub(/\/steps\/[0-9]+$/,"",job)
 from=generator;sub(/^.*\//,"",from)
 to=upload;sub(/^.*\//,"",to)
 if(from!~/^[0-9]+$/ || to!~/^[0-9]+$/ || from+0>=to+0 || upload!=job "/steps/" to ||
    notes_path(notes)!=notes || notes!~/\//)
  notes_reject(2,"the selected generator and upload do not establish one supported notes path")
 notes_parent=notes;sub(/\/[^\/]*$/,"",notes_parent)
 collection=value[upload "/with/path"];sub(/\/$/,"",collection)
 if(mode=="appcast" && notes_path(collection)!=notes_parent)
  notes_reject(3,"the selected upload must collect both the appcast and its generated notes directory")
 for(i=0;i<from+0;i++) {
  current_step=job "/steps/" i
  if(tolower(value[current_step "/uses"])~/^actions\/checkout@v[0-9]+([.][0-9]+)*$/)
   checkout=notes_same_checkout(current_step)
 }
 if(!checkout)notes_reject(2,"the notes producer and shared appcast helper lack a bound checkout")
 for(i=from+1;i<to+0;i++) {
  current_step=job "/steps/" i
  if(type[current_step "/run"]!="string" || !notes_step_in_root(current_step,job))
   notes_reject(2,"an unresolved intervening step could replace the generated notes")
  body=value[current_step "/run"]
  gsub(/\\[ \t]*\n[ \t]*/," ",body)
  n=split(body,lines,"\n")
  for(j=1;j<=n;j++)if(notes_verify_line(notes_trim(lines[j])))
   notes_reject(2,"an unresolved intervening shell command could replace the generated notes")
 }
 if(mode=="appcast") {
  if(signer!=1)notes_reject(3,"the appcast must consume the generated notes once before upload")
  print signer_product ".xml"
 }
}
