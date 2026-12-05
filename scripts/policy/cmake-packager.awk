# platform: host-agnostic
# spec: tests/policy-packager-shared-test.sh -- identify literal executable operands in CMake command invocations.
function report(tool) {
 if(compiler) {
  if (tool~/^\/usr\/bin\/clang([+][+])?$/)print tool
  return
 }
 sub(/.*\//,"",tool)
 if(tool~/^(pkgbuild|productbuild)$/)print tool
}
# spec: tests/policy-cmake-https-offline-test.sh -- inspect CMake download operands without running CMake.
function download_operand(text, operation, lower) {
 lower=tolower(text)
 if(lower~/^https:\/\//)print "https\t" operation
 else if(text~/^\$([<{]|ENV[{]|CACHE[{])/ &&
         text!~/^\$[{]CMAKE_(CURRENT_)?(SOURCE|BINARY)_DIR[}](\/|$)/)
  print "unresolved\t" operation
}
function download_token(text, call) {
 if(command=="file") {
  if(position==1)download_kind=(toupper(text)=="DOWNLOAD")
  if(position==2 && download_kind)download_operand(text,"file(DOWNLOAD)")
  return
 }
 if(position==1)return
 if(text~/^(URL|GIT_REPOSITORY)$/) {download_kind=text;return}
 if(text~/^[A-Z][A-Z0-9_]+$/)download_kind=""
 if(download_kind=="")return
 call=(command=="fetchcontent_declare"?"FetchContent_Declare":"FetchContent_Populate")
 download_operand(text,call "(" download_kind ")")
 if(download_kind=="GIT_REPOSITORY")download_kind=""
}
function consumer_token(text) {
 if(command=="find_package" && position==1 && text=="MavericksShipyard"){print "find-package";return}
 if(command=="include" && position==1 && text~/(^|\/)(Mavericks|MavericksShipyardConfig)([.]cmake)?$/) {
  print "direct-module";return
 }
 if(position==1) {
  prefix_variable="";prefix_list_write=(text~/^(APPEND|PREPEND|INSERT|REMOVE_ITEM|REMOVE_AT|FILTER|TRANSFORM|REVERSE|SORT|POP_BACK|POP_FRONT)$/)
  if(command=="set")prefix_variable=text
  return
 }
 if(command=="list" && !prefix_list_write)return
 if(position==2 && command=="list"){prefix_variable=text;return}
 if((command=="set" && position!=2) || (command=="list" && position!=3))return
 if((command=="set" || command=="list") && text!~/^(CACHE|PARENT_SCOPE)$/) {
  if(prefix_variable~/^ENV[{](CMAKE_PREFIX_PATH|MavericksShipyard_DIR)[}]$/)
   prefix_variable=substr(prefix_variable,5,length(prefix_variable)-5)
  if(prefix_variable~/^(CMAKE_PREFIX_PATH|MavericksShipyard_DIR)$/)print prefix_variable
 }
}
function token(text, quoted) {
 if(!depth) {
  command=tolower(text)
  return
 }
 if(depth!=1 || !invocation)return
 position++
 if(network) {download_token(text);return}
 if(test_discovery) {
  if(command=="include" && position==1 && text=="CTest")print "ctest"
  return
 }
 if(consumer_prefix) {consumer_token(text);return}
 if(compiler && command=="include") {
  if (position==1 && text~/(^|\/)RequireAppleClang([.]cmake)?$/)print "RequireAppleClang"
  return
 }
 if(compiler && command=="set") {
  if (position==1)compiler_operand=(text~/^CMAKE_(C|CXX|OBJC|OBJCXX)_COMPILER$/)
  if (position==2 && compiler_operand)report(text)
  return
 }
 if(command=="add_test" && position==1)named_test=(text=="NAME")
 if(command=="add_test" && position==2 && !named_test) {report(text);return}
 if(exec_next) {
  report(text)
  exec_next=0
  return
 }
 if(text=="COMMAND" || (command=="externalproject_add" &&
     text~/^(CONFIGURE|BUILD|INSTALL|TEST|UPDATE|PATCH|DOWNLOAD)_COMMAND$/)) {
  exec_next=1
  return
 }
 if(command=="add_custom_target" && (position==2 || (position==3 && target_all))) {
  if(position==2 && text=="ALL" && !quoted)target_all=1
  else if(text!~/^(DEPENDS|BYPRODUCTS|WORKING_DIRECTORY|COMMENT|JOB_POOL|JOB_SERVER_AWARE|VERBATIM|USES_TERMINAL|COMMAND_EXPAND_LISTS|SOURCES)$/)
   report(text)
 }
}
function flush() {
 if(inword)token(word,word_quoted)
 inword=word_quoted=0
 word=""
}
function start_bracket(remainder,is_comment, open) {
 if(!match(remainder,/^\[=*\[/))return 0
 open=substr(remainder,1,RLENGTH)
 bracket_close="]" substr(open,2,RLENGTH-2) "]"
 bracket_comment=is_comment
 bracket_first=1
 if(!is_comment) {inword=word_quoted=1;word=""}
 return RLENGTH
}
{
 i=1;line=$0;length_line=length(line);continued=0
 while(i<=length_line) {
  ch=substr(line,i,1)
  if(bracket_close!="") {
   remaining=substr(line,i)
   ending=index(remaining,bracket_close)
   if(!ending) {
    if(!bracket_comment)word=word remaining "\n"
    i=length_line+1
   } else {
    if(!bracket_comment) {
     word=word substr(remaining,1,ending-1)
     flush()
    }
    i+=ending-1+length(bracket_close)
    bracket_close=""
   }
   bracket_first=0
   continue
  }
  if(ch=="\\") {
   if(i==length_line && in_quote) {continued=1;i++;continue}
   inword=1;escaped=substr(line,i+1,1)
   if(escaped=="n" || escaped=="r" || escaped=="t")escaped=" "
   word=word escaped
   i+=2
   continue
  }
  if(ch=="\"") {
   in_quote=!in_quote
   inword=word_quoted=1
   i++
   continue
  }
  if(in_quote) {word=word ch;i++;continue}
  if(ch=="#") {
   flush()
   opening=start_bracket(substr(line,i+1),1)
   if(!opening)break
   i+=opening+1
   continue
  }
  if(ch=="[" && !inword) {
   opening=start_bracket(substr(line,i),0)
   if(opening) {i+=opening;continue}
  }
  if(ch=="(" || ch==")") {
   flush()
   if(ch=="(") {
    if(!depth) {
     if(test_discovery) {
      invocation=(command=="include")
      if(command=="enable_testing")print "ctest"
     }
     else if(consumer_prefix)invocation=(command~/^(find_package|include|set|list)$/)
     else if(network)invocation=(command~/^(file|fetchcontent_declare|fetchcontent_populate)$/)
     else invocation=(command~/^(execute_process|add_custom_command|add_custom_target|add_test|externalproject_add|externalproject_add_step)$/ || (compiler && command~/^(include|set)$/))
     position=exec_next=target_all=named_test=0
     download_kind=""
    }
    depth++
   } else {
    if(depth<1)bad=1
    else depth--
   }
   i++
   continue
  }
  if(ch~/[[:space:]]/) {flush();i++;continue}
  inword=1;word=word ch;i++
 }
 if(bracket_close!="" && bracket_first)bracket_first=0
 else if(in_quote && !continued)word=word "\n"
 else if(bracket_close=="" && !in_quote)flush()
}
END{if(bad || depth || in_quote || bracket_close!="")exit 2}
