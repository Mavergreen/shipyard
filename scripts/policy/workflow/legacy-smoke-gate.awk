# platform: host-agnostic
# spec: tests/check-family-conventions-8-test.sh -- the legacy check compares authored conjunction terms while the workflow graph models execution.
BEGIN {FS="\t"}
function text_value(type,text) {
 if(type=="null")return "None"
 if(type=="boolean")return (text=="true"?"True":"False")
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function trim(text) {sub(/^ +/,"",text);sub(/ +$/,"",text);return text}
function conjuncts(text,split_terms,parts, i,n,start,depth,quote,character) {
 n=start=1;depth=0;quote=""
 for(i=1;i<=length(text);i++) {
  character=substr(text,i,1)
  if(quote!="") {if(character==quote)quote=""}
  else if(character=="\047" || character=="\042")quote=character
  else if(character=="(")depth++
  else if(character==")")depth--
  else if(split_terms && !depth && substr(text,i,2)=="||")return 0
  else if(split_terms && !depth && substr(text,i,2)=="&&") {
   parts[n++]=substr(text,start,i-start);i++;start=i+1
  }
  if(depth<0)return 0
 }
 if(depth)return 0
 parts[n]=substr(text,start)
 return n
}
function strip_condition(text,inner,ignored) {
 gsub(/[[:space:]]+/," ",text);text=trim(text)
 if(substr(text,1,3)=="${{" && substr(text,length(text)-1)=="}}")text=trim(substr(text,4,length(text)-5))
 while(substr(text,1,1)=="(" && substr(text,length(text))==")") {
  inner=substr(text,2,length(text)-2)
  if(!conjuncts(inner,0,ignored))break
  text=trim(inner)
 }
 return text
}
function terms(text,parts, raw,n,i,count,term) {
 text=strip_condition(text)
 n=conjuncts(text,1,raw)
 # spec: tests/check-family-conventions-8-test.sh -- a top-level disjunction is one condition, since its branches can bypass conjunctions.
 if(!n) {n=1;raw[1]=text}
 count=0
 for(i=1;i<=n;i++) {
  term=strip_condition(raw[i])
  if(term!="" && term!~/^!? ?(always|success|failure|cancelled)[(][)]$/)parts[++count]=term
 }
 return count
}
$1=="map" && $2~/^[$]\/jobs\/[^\/]+$/ {split($2,path,"/");jobs[path[3]]=1}
$2~/^[$]\/jobs\/[^\/]+\/if$/ {
 split($2,path,"/")
 if($1=="scalar")conditions[path[3]]=text_value($3,$4)
 else unsupported[path[3]]=1
}
$1=="scalar" && $3=="string" && $2~/^[$]\/jobs\/[^\/]+\/uses$/ && index($4,"publish-release.yml") {
 split($2,path,"/");publishers[++publish_count]=path[3]
}
END {
 if(!("modern-smoke" in jobs))exit
 if(!publish_count && ("publish" in jobs))publishers[++publish_count]="publish"
 if("modern-smoke" in unsupported)exit 2
 for(i=1;i<=publish_count;i++)if(publishers[i] in unsupported)exit 2
 count=terms(conditions["modern-smoke"],smoke)
 for(i=1;i<=count;i++)have[smoke[i]]=1
 for(i=1;i<=publish_count;i++) {
  publisher=publishers[i]
  count=terms(conditions[publisher],want)
  if(!count) {print "noif",publisher;continue}
  missing=0;joined=""
  for(j=1;j<=count;j++) {
   if(!(want[j] in have))missing=1
   joined=joined (j>1?" && ":"") want[j]
  }
  if(missing)print "ungated",publisher,joined
 }
}
