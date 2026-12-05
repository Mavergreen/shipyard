# platform: host-agnostic
# spec: tests/policy-fetch-pinned-test.sh -- classify command operands rather than prose or unrelated option values.
BEGIN {FS="\t"}
function fetch_decode(text) {
 gsub(/%09/,"\t",text);gsub(/%0A/,"\n",text);gsub(/%0D/,"\r",text);gsub(/%25/,"%",text)
 return text
}
function fetch_latest_url(text) {
 sub(/[?#].*$/,"",text)
 return text~/\/releases\/latest(\/|$)/
}
function fetch_latest_image(text) {
 return text~/^[A-Za-z0-9_$][^[:space:]]*:latest$/ && text!~/@/
}
function fetch_note(line,why) {print line "\t" why}
function fetch_gh(frame,line, i,arg,subcommand,release_command,repo,have_tag,endpoint,skip,repo_next,option_end) {
 for(i=1;i<=argc[frame];i++) {
  arg=argv[frame,i]
  if(repo_next){repo=arg;repo_next=0;continue}
  if(skip){skip=0;continue}
  if(!option_end && arg=="--"){option_end=1;continue}
  if(!option_end && arg~/^(-R|--repo)$/){repo_next=1;continue}
  if(!option_end && arg~/^--repo=/){repo=substr(arg,8);continue}
  if(!option_end && arg~/^-R[^-]/){repo=substr(arg,3);continue}
  if(!option_end && arg~/^(-A|-D|-O|-p|-q|-t|-X|-F|-f|-H|--archive|--dir|--output|--pattern|--jq|--json|--template|--method|--field|--raw-field|--input|--header|--hostname|--cache|--preview)$/) {
   skip=1;continue
  }
  if(!option_end && arg~/^-/)continue
  if(subcommand==""){subcommand=arg;continue}
  if(subcommand=="release" && release_command==""){release_command=arg;continue}
  if(subcommand=="release" && arg!="")have_tag=1
  if(subcommand=="api" && endpoint=="")endpoint=arg
 }
 if(subcommand=="api" && fetch_latest_url(endpoint))fetch_note(line,"gh api fetches the latest release endpoint")
 if(subcommand=="release" && !have_tag) {
  if(release_command=="download")
   fetch_note(line,"gh release download has no explicit tag")
  if(release_command=="view" && repo!="" && repo!="$GITHUB_REPOSITORY" && repo!="${GITHUB_REPOSITORY}")
   fetch_note(line,"gh release view of another repository has no explicit tag")
 }
}
function fetch_url_command(frame,line,tool, i,arg,skip,explicit_url) {
 for(i=1;i<=argc[frame];i++) {
  arg=argv[frame,i]
  if(skip){skip=0;continue}
  if(explicit_url) {
   explicit_url=0
   if(fetch_latest_url(arg))fetch_note(line,tool " fetches the latest release endpoint")
   continue
  }
  if(arg=="--url"){explicit_url=1;continue}
  if(arg~/^--url=/) {
   if(fetch_latest_url(substr(arg,7)))fetch_note(line,tool " fetches the latest release endpoint")
   continue
  }
  if(arg~/^(-A|-b|-c|-d|-e|-F|-H|-o|-P|-T|-U|-u|-w|-X|--user-agent|--header|--cookie|--cookie-jar|--data|--data-raw|--data-binary|--data-urlencode|--referer|--form|--output|--output-document|--directory-prefix|--upload-file|--user|--write-out|--request|--retry|--retry-delay|--connect-timeout|--max-time|--proxy|--cacert|--config)$/) {
   skip=1;continue
  }
  if(arg~/^(https?:\/\/|[$][A-Za-z_{])/ && fetch_latest_url(arg))
   fetch_note(line,tool " fetches the latest release endpoint")
 }
}
function fetch_docker(frame,line,tool, i,arg,verb,skip) {
 for(i=1;i<=argc[frame];i++) {
  arg=argv[frame,i]
  if(skip){skip=0;continue}
  if(arg~/^(-c|-e|-h|-l|-m|-p|-u|-v|-w|--context|--host|--platform|--env|--env-file|--hostname|--label|--memory|--publish|--user|--volume|--mount|--workdir|--name|--network|--entrypoint|--pull|--cidfile|--add-host|--cap-add|--cap-drop|--restart|--device|--security-opt)$/) {
   skip=1;continue
  }
  if(arg~/^-/)continue
  if(verb=="" && arg=="image")continue
  if(verb==""){
   if(arg!~/^(pull|run)$/)return
   verb=arg;continue
  }
  if(fetch_latest_image(arg))fetch_note(line,tool " requests an image tagged latest")
  return
 }
}
function fetch_install(frame,line,tool, i,arg,verb,one,skip,package_operand) {
 if(tool~/^(npx|uvx)$/){verb="run";one=1}
 for(i=1;i<=argc[frame];i++) {
  arg=argv[frame,i]
  if(skip){skip=0;continue}
  if(arg~/^(-p|--package|--with|--from|--spec)$/) {package_operand=1;continue}
  if(arg~/^--(package|with|from|spec)=/) {
   if(arg~/@latest$/)fetch_note(line,tool " requests a package at latest")
   continue
  }
  if(package_operand) {
   package_operand=0
   if(arg~/@latest$/)fetch_note(line,tool " requests a package at latest")
   continue
  }
  if(arg~/^(-C|--prefix|--cwd|--registry|--cache|--target|--root|--index-url|--python)$/) {
   skip=1;continue
  }
  if(arg~/^-/)continue
  if(verb=="") {
   if(tool~/^(npm|pnpm|yarn|bun)$/ && arg~/^(install|i|add|exec|x|dlx)$/) {
    verb=arg;one=(arg~/^(exec|x|dlx)$/);continue
   }
   if(tool=="go" && arg~/^(install|run|get)$/){verb=arg;one=(arg=="run");continue}
   if((tool=="cargo" && arg=="install") || (tool=="pipx" && arg~/^(install|run)$/)){verb=arg;one=(arg=="run");continue}
   return
  }
  if(arg~/@latest$/)fetch_note(line,tool " requests a package at latest")
  if(one)return
 }
}
$1=="start" && NF==4 && $2~/^[0-9]+$/ && $3~/^[0-9]+$/ {
 if($2 in program)invalid=1
 program[$2]=$4;location[$2]=$3;next
}
$1=="arg" && NF==3 && ($2 in program) {argv[$2,++argc[$2]]=fetch_decode($3);next}
$1=="end" && NF==2 && ($2 in program) {
 frame=$2;tool=program[frame];line=location[frame]
 if(tool=="gh")fetch_gh(frame,line)
 else if(tool~/^(curl|wget|shipyard_curl)$/)fetch_url_command(frame,line,tool)
 else if(tool~/^(docker|podman)$/)fetch_docker(frame,line,tool)
 else if(tool~/^(npm|pnpm|yarn|bun|npx|go|pipx|cargo|uvx)$/)fetch_install(frame,line,tool)
 for(i=1;i<=argc[frame];i++)delete argv[frame,i]
 delete argc[frame];delete program[frame];delete location[frame];next
}
$1=="image" && NF==3 && $2~/^[0-9]+$/ {
 if(fetch_latest_image(fetch_decode($3)))fetch_note($2,"the workflow or build image is tagged latest")
 next
}
$1=="download" && NF==3 && $2~/^[0-9]+$/ {
 if(fetch_latest_url(fetch_decode($3)))fetch_note($2,"CMake download uses the latest release endpoint")
 next
}
{invalid=1}
END {for(frame in program)invalid=1;exit invalid?2:0}
