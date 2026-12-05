# platform: host-agnostic
# spec: tests/policy-pin-bot-token-test.sh -- interpret the reviewed two-job Swift workflow form and refuse reordered or additional authority.
BEGIN {FS="\t";OFS="\t";quote=sprintf("%c",39)}
function decode(text) {gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text);return text}
function require(path,format,expected) {return K[path]=="scalar" && T[path]==format && V[path]==expected}
function only_children(parent,allowed, p,name) {
 for(p in K)if(index(p,parent "/")==1) {
  name=substr(p,length(parent)+2);sub(/\/.*/,"",name)
  if(!index(" " allowed " "," " name " "))return 0
 }
 return 1
}
function expression(path,expected, text) {
 text=V[path]
 if(T[path]!="string" || substr(text,1,3)!="${{" || substr(text,length(text)-1)!="}}")return 0
 text=substr(text,4,length(text)-5)
 sub(/^[ \t]+/,"",text);sub(/[ \t]+$/,"",text)
 return text==expected
}
function action(path,name,ref) {
 ref=substr(V[path "/uses"],length(name)+2)
 return T[path "/uses"]=="string" && index(tolower(V[path "/uses"]),name "@")==1 &&
   (ref~/^v[0-9]+([.][0-9]+)*$/ || (length(ref)==40 && ref~/^[a-f0-9]+$/))
}
function programs(text,lines, parts,n,i,line,total,continued) {
 n=split(text,parts,"\n")
 for(i=1;i<=n;i++) {
  line=parts[i]
  if(continued && line~/^[ \t]*(#|$)/)return 0
  sub(/^[ \t]+/,"",line)
  if(line=="" || substr(line,1,1)=="#")continue
  if(!continued)total++
  lines[total]=lines[total] line
  continued=sub(/\\$/," ",lines[total])
  if(!continued)sub(/[ \t]+$/,"",lines[total])
 }
 return continued?0:total
}
function git_commit(text, words,n,i,c,word,state,option,messages) {
 # spec: tests/policy-pin-bot-token-test.sh -- only literal Git options and commit messages may follow the fixed apply step.
 for(i=1;i<=length(text);i++) {
  c=substr(text,i,1)
  if(state==quote) {if(c==quote)state="";else word=word c;continue}
  if(state=="\"") {
   if(c!="\"" && c!=quote)return 0
   if(c=="\"")state="";else word=word c
   continue
  }
  if(c==quote || c=="\"") {state=c;continue}
  if(c~/[ \t]/) {if(word!="")words[++n]=word;word="";continue}
  if(c!~/^[A-Za-z0-9_.=\/@+-]$/)return 0
  word=word c
 }
 if(state!="")return 0
 if(word!="")words[++n]=word
 if(words[1]!="git" || words[n]!="pins.env")return 0
 i=2
 while(words[i]=="-c") {
  option=words[i+1];i+=2
  if(option!="user.name=mavergreen-pins-bot[bot]" && option!~/^user.email=[0-9]+[+]mavergreen-pins-bot\[bot\]@users[.]noreply[.]github[.]com$/)return 0
 }
 if(words[i++]!="commit")return 0
 if(words[i]=="-q")i++
 while(words[i]=="-m" && i+1<n){i+=2;messages++}
 return messages && i==n
}
function token_shape( p,w,fetch,install,fill,app,checkout,apply,producer,consumer,condition) {
 p="$/jobs/pins";w="$/jobs/push"
 fetch=p "/steps/0";install=p "/steps/1";fill=p "/steps/2"
 app=w "/steps/0";checkout=w "/steps/1";apply=w "/steps/2"
 if(!only_children("$","name on permissions concurrency jobs") ||
    !only_children("$/on","push") || !only_children("$/on/push","branches") ||
    !only_children("$/on/push/branches","0") || !require("$/on/push/branches/0","string","renovate/**"))
  return "The token boundary requires only a push on Renovate branches"
 if(K["$/permissions"]!="map" || !only_children("$/permissions","") || !only_children("$/jobs","pins push") ||
    !only_children(p,"name if runs-on permissions outputs steps") ||
    !only_children(w,"name needs if runs-on permissions steps") ||
    !require(p "/runs-on","string","ubuntu-latest") || !require(w "/runs-on","string","ubuntu-latest") ||
    !only_children(p "/permissions","contents") || !require(p "/permissions/contents","string","read") ||
    !only_children(w "/permissions","contents") || !require(w "/permissions/contents","string","read"))
  return "Separate hosted jobs must request only read access for GITHUB_TOKEN"
 condition=V[w "/if"]
 sub(/^[ \t]+/,"",condition);sub(/[ \t]+$/,"",condition)
 sub(/[ \t]*!=[ \t]*/,"!=",condition)
 if(!require(w "/needs","string","pins") || condition!="needs.pins.outputs.pins!=" quote quote ||
    !only_children(p "/steps","0 1 2") || !only_children(w "/steps","0 1 2"))
  return "The App job must require the pins job and its nonempty output"
 if(!only_children(fetch,"name uses with") || !action(fetch,"actions/checkout") ||
    !only_children(fetch "/with","fetch-depth persist-credentials") ||
    !require(fetch "/with/fetch-depth","number","0") ||
    !require(fetch "/with/persist-credentials","boolean","false") ||
    !only_children(install,"name uses") || !action(install,"mavergreen/shipyard/.github/actions/install") ||
    !only_children(fill,"name id run") || !require(fill "/id","string","pin") ||
    !only_children(p "/outputs","pins") || !expression(p "/outputs/pins","steps.pin.outputs.pins") ||
    programs(V[fill "/run"],producer)!=3 || producer[1]!="set -eu" ||
    producer[2]!="pins=\"$(sh scripts/pins-bot.sh fill origin/main)\"" ||
    producer[3]!="echo \"pins=$pins\" >> \"$GITHUB_OUTPUT\"")
  return "The pins job must calculate and hand off pins without persisting credentials"
 if(!only_children(app,"name id uses with") || !action(app,"actions/create-github-app-token") ||
    !require(app "/id","string","app") ||
    !only_children(app "/with","client-id private-key permission-contents") ||
    !expression(app "/with/client-id","vars.PINS_BOT_CLIENT_ID") ||
    !expression(app "/with/private-key","secrets.PINS_BOT_PRIVATE_KEY") ||
    !require(app "/with/permission-contents","string","write") ||
    !only_children(checkout,"name uses with") || !action(checkout,"actions/checkout") ||
    !only_children(checkout "/with","token") || !expression(checkout "/with/token","steps.app.outputs.token"))
  return "Only the App's contents-write token may authenticate the writer checkout"
 if(!only_children(apply,"name env run") || !only_children(apply "/env","PINS BRANCH") ||
    !expression(apply "/env/PINS","needs.pins.outputs.pins") ||
    !expression(apply "/env/BRANCH","github.ref_name") ||
    programs(V[apply "/run"],consumer)!=5 || consumer[1]!="set -eu" ||
    consumer[2]!="applied=\"$(sh scripts/pins-bot.sh apply $PINS)\"" ||
    consumer[3]!="[ \"$applied\" = changed ] || { echo \"pins.env already holds them\"; exit 0; }" ||
    !git_commit(consumer[4]) || consumer[5]!="git push origin \"HEAD:refs/heads/$BRANCH\"")
  return "The writer must apply only checked values and push pins.env to the triggering branch"
 return ""
}
$1=="identity" && $2=="source-sha256" {input_sha=$3}
$1~/^(map|list|scalar)$/ {K[$2]=$1;T[$2]=$3;V[$2]=decode($4)}
END {
 reason=token_shape()
 print "schema","shipyard-policy/v1"
 print "identity","scope","pins-bot-token-wiring"
 print "identity","execution-authority","none"
 print "identity","input-sha256",input_sha
 print "result","pin-bot-token-separated",reason?"fail":"pass",".github/workflows/pins-bot.yml",reason?reason:"Separate pinned-source calculation and scoped App write jobs","-"
 print "end",4
 exit reason?1:0
}
