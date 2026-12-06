# platform: host-agnostic
# spec: scripts/check-host-tools.sh -- reads ONE host-agnostic file and prints
#       "<line>\t<tool>\t<text>" for every macOS-only tool it finds at command position. A lexer,
#       not a line regex, because check 18's line regex is blind to a bare "(", a path, a prefix
#       command and a multi-line string, and real breakage hid in each.
function report(tool) { printf "%d\t%s\t%s\n", FNR, tool, $0 }
function push(v) { st[++depth] = v }
# spec: tests/policy-launcher-only-test.sh -- case labels are patterns; commands in their bodies and selector substitutions still count.
function command_argv_mode() {return check=="fetch-argv" || check=="workflow-argv" || test_version_argv()}
function test_version_argv() {return check=="test-version-argv"}
function scans_cases() {
  return check=="" || check=="launcher-only" || check=="history-version-use" ||
         check=="installer-hook" || shell_trace() || check=="compiler-deviation" ||
         check=="packager-shared" || check=="consumer-prefix" || check=="wrapper-copy" || command_argv_mode()
}
function case_at(phase) {
  return scans_cases() && cases>0 && case_depth[cases]==depth && case_phase[cases]==phase
}
function case_word(quoted) {
  if (case_at("selector")) {
    if(test_version_argv())printf "case\t%d\t%d\t%s\t%d\n", test_case[cases], FNR, command_argv_encode(w), case_dynamic
    case_phase[cases]="in";return 1
  }
  if (case_at("in")) {
    if (w=="in" && !quoted) {case_phase[cases]="pattern";cmdpos=1}
    return 1
  }
  if (case_at("pattern") || (cmdpos && case_at("body") && w=="esac" && !quoted)) {
    if (w=="esac" && !quoted) {
      if(test_version_argv())printf "case-end\t%d\n", test_case[cases]
      cases--;cmdpos=0
    } else if(test_version_argv() && case_at("pattern"))
      printf "pattern\t%d\t%d\t%s\t%d\n", test_case[cases], FNR, command_argv_encode(w), case_dynamic
    return 1
  }
  if (scans_cases() && cmdpos && w=="case" && !quoted) {
    case_depth[++cases]=depth;case_phase[cases]="selector"
    if(test_version_argv())test_case[cases]=++test_case_serial
    return 1
  }
  return 0
}
# spec: tests/policy-test-version-not-literal-test.sh -- retain the receiving assignment when a test captures the program's version.
function start_substitution(v, assignment) {
  if(test_version_argv() && cmdpos && inword && !argv_call && w~/^[A-Za-z_][A-Za-z0-9_]*=$/) {
    assignment=substr(w,1,length(w)-1)
    start_command_argv("@assign:" assignment,"")
    w=""
  }
  if (case_at("selector")) {
    if (inword) word_done()
    else case_phase[cases]="in"
  }
  if (signing_call) suspend_signing(depth+1)
  if (argv_call) suspend_command_argv(depth+1)
  push(v)
}
function wrapper_path(word) {
  return word=="build/version.sh" || word=="./build/version.sh" ||
         word=="$GITHUB_WORKSPACE/build/version.sh" || word=="${GITHUB_WORKSPACE}/build/version.sh"
}
function history_script(word,dynamic) {
 if(history_ordinary && (fndef || (word~/^[$]/ && !dynamic)))return 0
 if(history_program_names) {
  if(fndef || (word~/^[$]/ && !dynamic))return 0
  if(word~/(^|\/)(self-upstream-version|resolve-version|shipyard-version|version)[.]sh$/)return 1
  if(word~/(^|\/)packaged-release-preflight[.]sh$/)return 1
 }
 if(wrapper_path(word))return 1
 return word~/^(\$SHIPYARD_SCRIPTS\/|\$[{]SHIPYARD_SCRIPTS[}]\/|[.]?\/[.]shipyard\/scripts\/|[.]shipyard\/scripts\/|[.]\/scripts\/|scripts\/)(release-version|self-upstream-version|check-release-version|resolve-version|upstream-notes|release-notes|version)[.]sh$/
}
function finish_history( target,product) {
 if(history_call) {
  target=history_root
  if(history_need_root || target=="" || history_env_override ||
     (history_moved && target!~/^[$](GITHUB_WORKSPACE|[{]GITHUB_WORKSPACE[}])($|\/)/))target="@unknown"
  if(!history_program_names)print history_line "\t" target
  else if(!history_program_historical) {
   product=history_program_product
   if(product=="" || target!="." || history_program_at_ref || ENVIRON["SHIPYARD_VERSION_CWD"]!=".")product="-"
   print history_program "\t" product "\t" ENVIRON["SHIPYARD_VERSION_STEP"]
  }
 }
 history_call=history_need_root=history_env_override=0
 history_root="";history_program_product=""
 history_program_operand=history_program_historical=history_program_at_ref=0
}
function start_history() {
 history_call=1;history_line=FNR;history_root=".";cmdpos=0
 history_program=w;sub(/.*\//,"",history_program)
 if(wrapper_path(w) && w~/^[$]/)history_root="$GITHUB_WORKSPACE"
}
function finish_cmake() {
  if (cmake_output!="" && (!outside_checkout || !cmake_moved || cmake_output~/^\//)) print cmake_output
  cmake_output="";cmake_call=0;cmake_operand=0
}
# spec: tests/policy-install-hook-status-test.sh -- a hook's set options must preserve its final status contract.
function installer_set_option(word) {
  if (installer_option) {
    if (word=="errexit")report("errexit")
    installer_option=0
  } else if (word=="-o")installer_option=1
  else if (word~/^-[A-Za-z]*e[A-Za-z]*$/)report("errexit")
  else if (word=="--" || word!~/^[-+][A-Za-z]+$/)installer_set=0
}
# spec: tests/policy-native-guest-python-test.sh -- distinguish tracked shell invocations from arbitrary shell operands.
function shell_trace() { return check=="native-python" || check=="native-clt" || check=="package-source" || check=="script-location" || check=="publisher-source" || check=="signing-source" }
# spec: tests/policy-native-guest-clt-test.sh -- an ambient executable cannot prove independence from stock stubs.
function stock_tool(word,base) {
  if(base!~/^(ar|cc|clang([+][+])?|gcc|g[+][+]|git|install_name_tool|ld|ld64|libtool|lipo|make|nm|otool|ranlib|strings|xcodebuild|xcrun)$/)return 0
  if(word=="/usr/bin/" base || word=="xcrun" || word=="xcodebuild" ||
     word=="/Library/Developer/CommandLineTools/usr/bin/" base ||
     word~/\/Xcode[^\/]*[.]app\/Contents\/Developer\/(Toolchains\/[^\/]+[.]xctoolchain\/)?usr\/bin\/[^\/]+$/)
    report(word)
  else if(base==word)printf "%d\t@ambient\t%s\n",FNR,base
  else return 0
  return 1
}
function package_program(word, base) {
  base=word;sub(/.*\//,"",base)
  if(base!~/^(pkgbuild|productbuild|build_component_pkg[.]sh|set_install_floor[.]sh|sign_and_appcast[.]sh|package-pkg[.]sh)$/)return 0
  report(base)
  return 1
}
function shared_script_location(word,mode) {
  if(word~/^[$](SHIPYARD_SCRIPTS|[{]SHIPYARD_SCRIPTS[}])\/[A-Za-z0-9_.-]+[.]sh$/)
    printf "%d\t@installed-helper\t%s\n",FNR,word
  else if(word~/^\/usr\/local\/mavergreen\/shipyard\/share\/cmake\/MavericksShipyard\/scripts\/[A-Za-z0-9_.-]+[.]sh$/)
    printf "%d\t@absolute-helper\t%s\n",FNR,word
  else native_script(word,mode)
}
function native_script(word, mode,  path,guest_executable) {
  path=word;sub(/^[.]\//,"",path)
  guest_executable=mode=="exec" && (check=="native-python" || check=="native-clt")
  if (path~/^[A-Za-z0-9_-][A-Za-z0-9_.-]*(\/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*$/ &&
      word~/\// && (path~/[.]sh$/ || guest_executable)) {
    printf "%d\t@%s\t%s\n", FNR, mode, path
    return 1
  }
  if(guest_executable && word~/\// && word!~/^\//)printf "%d\t@opaque\n",FNR
  return 0
}
function finish_unbound_shell() {
  if (guest_shell_line) print guest_shell_line "\t@opaque"
  guest_shell_line=0
}
function consumer_setting(word, leaf) {
 if(word!~/^(CMAKE_PREFIX_PATH|MavericksShipyard_DIR)(:[A-Za-z]+)?=/)return
 leaf=word;sub(/[:=].*/,"",leaf)
 report(leaf)
}
function consumer_cmake_option(word, option) {
 if(consumer_prefix_arg) {
  if(word~/^\/usr\/local\/mavergreen\/shipyard(\/|$)/)report("manual-install")
 } else if(consumer_define || substr(word,1,2)=="-D") {
  option=word;if(!consumer_define)sub(/^-D/,"",option)
  consumer_setting(option)
 } else if(word=="--install")consumer_install=1
 else if(consumer_install && word~/^--prefix=\/usr\/local\/mavergreen\/shipyard(\/|$)/)
  report("manual-install")
 consumer_define=(word=="-D")
 consumer_prefix_arg=(consumer_install && word=="--prefix")
}
function wrapper_operand(argument,wildcard) {
 if(!wrapper_path_start && argument=="--") {wrapper_path_start=1;return}
 if(!wrapper_path_start && argument~/^-/) {
   if(argument=="--recursive" || argument~/^-[A-Za-z]*[Rra][A-Za-z]*$/)wrapper_recursive=1
   if(argument!~/^(-[A-Za-z]+|--recursive)$/)wrapper_invalid=1
   return
 }
 wrapper_path_start=1
 wrapper_paths[++wrapper_count]=argument
 wrapper_globs[wrapper_count]=wildcard
}
function wrapper_copy_fact(state,destination,path) {
 printf "%s\t%d\t%d\t%s\t%s\n",state,wrapper_sequence,wrapper_line,destination,path
}
function finish_wrapper_copy( i,path,destination,rooted,root_destination) {
 if(wrapper_cp && wrapper_count>1 && !wrapper_invalid) {
   wrapper_sequence++
   destination=wrapper_paths[wrapper_count]
   sub(/\/$/,"",destination)
   if(destination~/^[$][{]?[A-Za-z_][A-Za-z0-9_]*[}]?(\/[A-Za-z0-9_.-]+)*$/ || destination~/^\/tmp\/[A-Za-z0-9_.\/-]+$/) {
     for(i=1;i<wrapper_count;i++) {
       path=wrapper_paths[i]
       rooted=sub(/^[$](ROOT|REPO_ROOT|[{]ROOT[}]|[{]REPO_ROOT[}])\//,"",path)
       if(!rooted && wrapper_cwd_changed)continue
       sub(/^[.]\//,"",path);sub(/\/$/,"",path)
       if(wrapper_recursive && path~/^build(\/[.])?$/) {
         if(path=="build/." && destination~/\/build$/)wrapper_copy_fact("complete",destination,"")
         else if(path=="build/.")wrapper_copy_fact("unresolved",destination,"")
         else if(destination~/\/build$/)wrapper_copy_fact("unresolved",destination,"")
         else wrapper_copy_fact("complete",destination "/build","")
       } else if(destination~/\/build(\/[A-Za-z0-9_.-]+[.]sh)?$/) {
         root_destination=destination;sub(/\/[A-Za-z0-9_.-]+[.]sh$/,"",root_destination)
         if(path=="build/*.sh" && wrapper_globs[i])wrapper_copy_fact("complete",root_destination,"")
         else if(path=="build/*.sh")wrapper_copy_fact("quoted",root_destination,"")
         else if(path~/^build\/[A-Za-z0-9_.-]+[.]sh$/)wrapper_copy_fact("partial",root_destination,path)
       }
     }
   }
 }
 wrapper_cp=wrapper_count=wrapper_recursive=wrapper_path_start=wrapper_invalid=0
}
# spec: tests/policy-shared-publisher-only-test.sh -- distinguish release writes from read-only CLI use and shell prose.
function publisher_argument(argument) {
 if(publisher_skip) {publisher_skip=0;return}
 if(publisher_cli=="command") {
  if(argument~/^(-R|--repo|--hostname)$/) {publisher_skip=1;return}
  if(argument~/^--(repo|hostname)=/ || argument=="--")return
  if(argument=="release" || argument=="api")publisher_cli=argument
  else publisher_cli=""
 } else if(publisher_cli=="release") {
  if(argument~/^(create|upload)$/)printf "%d\t@publish\tgh release %s\n",publisher_line,argument
  publisher_cli=""
 } else if(publisher_cli=="api") {
  if(publisher_method_arg) {publisher_method=toupper(argument);publisher_method_arg=0;return}
  if(argument=="--method" || argument=="-X")publisher_method_arg=1
  else if(argument~/^(-f|-F|--field|--raw-field|--input)(=|$)/)publisher_fields=1
  else if(argument~/^--method=./)publisher_method=toupper(substr(argument,10))
  else if(argument~/^-X./)publisher_method=toupper(substr(argument,3))
  else if(argument~/^\/?repos\/.+\/releases(\/|$)/)publisher_endpoint=1
 }
}
function finish_publisher() {
 if(publisher_cli=="api" && publisher_endpoint &&
    (publisher_method~/^(POST|PATCH|PUT)$/ || (publisher_method=="" && publisher_fields)))
  printf "%d\t@publish\tgh api release write\n",publisher_line
 publisher_cli=publisher_skip=publisher_method_arg=publisher_method=publisher_endpoint=publisher_fields=""
}
# spec: tests/policy-key-bridge-source-test.sh -- classify argument words of real signing calls without evaluating shell text.
function signing_start(word) {
 if(word!~/(^|\/)sign_and_appcast[.]sh$/ || word~/[[:space:]]/)return 0
 signing_call=1;signing_line=FNR
 return 1
}
function signing_argument(argument,quoted,dynamic) {
 if(signing_operand!="") {
  if(signing_operand=="reason") {
   signing_reasons++
   if(dynamic)signing_unknown=1
   else if(argument~/[^[:space:]]/ && argument!~/^--|[\001-\037\177]/)signing_reason=1
  } else if(dynamic && (!quoted || argument~/[$]@|\[@\]/))signing_unknown=1
  signing_operand=""
  return
 }
 if(argument=="--allow-key-change")signing_override++
 else if(argument=="--key-change-reason")signing_operand="reason"
 else if(argument~/^--(product|feed-dir|signer|verifier|pubkey|channel-title|version|pkg-url|notes-file|pkg|min-os)$/)signing_operand="value"
 else if(dynamic)signing_unknown=1
}
function finish_signing() {
 if(signing_call) {
  if(signing_unknown || signing_redirection)printf "%d\t@key-bridge-unresolved\n",signing_line
  else if(signing_override) {
   if(signing_override==1 && signing_reasons==1 && signing_reason && signing_operand=="")
    printf "%d\t@key-bridge-documented\n",signing_line
   else printf "%d\t@key-bridge-missing\n",signing_line
  }
 }
 signing_call=signing_override=signing_reasons=signing_reason=signing_unknown=signing_inline=signing_redirection=0
 signing_operand=""
}
function suspend_signing(frame) {
 sign_line[frame]=signing_line;sign_override[frame]=signing_override
 sign_reasons[frame]=signing_reasons;sign_reason[frame]=signing_reason
 sign_unknown[frame]=signing_unknown;sign_operand[frame]=signing_operand;sign_redirect[frame]=signing_redirection
 sign_word[frame]=inword?w:"";sign_quoted[frame]=word_quoted
 signing_call=inword=word_quoted=word_dynamic=0
}
function resume_signing(frame) {
 if(!(frame in sign_line))return
 signing_call=1;signing_line=sign_line[frame];signing_override=sign_override[frame]
 signing_reasons=sign_reasons[frame];signing_reason=sign_reason[frame]
 signing_unknown=sign_unknown[frame];signing_operand=sign_operand[frame];signing_redirection=sign_redirect[frame]
 inword=word_dynamic=1;word_quoted=sign_quoted[frame];w=sign_word[frame] "$()"
 delete sign_line[frame]
}
# spec: tests/policy-fetch-pinned-test.sh and tests/policy-workflow-presence-test.sh -- preserve ordered command operands and nested shell boundaries.
function command_argv_encode(word) {
 gsub(/%/,"%25",word);gsub(/\t/,"%09",word);gsub(/\r/,"%0D",word);gsub(/\n/,"%0A",word)
 return word
}
function start_command_argv(word,base,dynamic) {
 if(check=="fetch-argv" && base!~/^(gh|curl|wget|shipyard_curl|docker|podman|npm|pnpm|yarn|bun|npx|go|pipx|cargo|uvx)$/)return
 argv_call=++argv_serial
 printf "start\t%d\t%d\t%s%s\n",argv_call,FNR,command_argv_encode(check=="fetch-argv"?base:word),(workflow_operand_metadata?"\t" (dynamic+0):"")
}
function finish_command_argv() {
 if(argv_call)printf "end\t%d\n",argv_call
 argv_call=argv_redirection=0
}
function suspend_command_argv(frame) {
 argv_frame[frame]=argv_call;argv_frame_redirect[frame]=argv_redirection
 argv_frame_word[frame]=inword?w:"";argv_frame_quote[frame]=word_quoted
 argv_call=argv_redirection=inword=word_quoted=word_dynamic=0
}
function resume_command_argv(frame) {
 if(!(frame in argv_frame))return
 argv_call=argv_frame[frame];argv_redirection=argv_frame_redirect[frame]
 inword=word_dynamic=1;word_quoted=argv_frame_quote[frame];w=argv_frame_word[frame] "$()"
 delete argv_frame[frame]
}
function word_done(   base,quoted,definition,active_star,dynamic) {
  if (!inword) return
  inword = 0;quoted=word_quoted;word_quoted=0
  dynamic=word_dynamic;word_dynamic=0
  active_star=word_star;word_star=0
  case_dynamic=dynamic
  if (case_word(quoted)) return
  if (signing_call) {
    if(signing_redirection)signing_redirection=0
    else signing_argument(w,quoted,dynamic)
    return
  }
  if (argv_call) {
    if(test_version_argv()) {
      if(argv_redirection=="read")printf "read\t%d\t%s\t%d\n",argv_call,command_argv_encode(w),dynamic
      else if(!argv_redirection)printf "arg\t%d\t%s\t%d\n",argv_call,command_argv_encode(w),dynamic
    } else if(argv_redirection=="write" && check=="workflow-argv")printf "write\t%d\t%s\n",argv_call,command_argv_encode(w)
    else if(!argv_redirection)printf "arg\t%d\t%s%s\n",argv_call,command_argv_encode(w),(workflow_operand_metadata?"\t" (dynamic+0):"")
    argv_redirection=0
    return
  }
  if (publisher_cli!="") {publisher_argument(w);return}
  if (wrapper_cp) {wrapper_operand(w,active_star);return}
  if (shell_trace() && wrapper_shell) {
    if (w=="--" || (w~/^-[A-Za-z]+$/ && w!~/c/ && ((!guest_shell_line && check!="script-location" && check!="publisher-source") || w!~/s/)))return
    if (check=="signing-source") {
      if(w~/^-[A-Za-z]*c[A-Za-z]*$/) {signing_inline=1;return}
      if(signing_inline) {
        if(w~/sign_and_appcast[.]sh/ && w~/--allow-key-change/)print FNR "\t@key-bridge-unresolved"
      } else if(!signing_start(w))native_script(w,"shell")
    }
    else if (check=="script-location")shared_script_location(w,"shell")
    else if (check=="publisher-source") {
      if(w~/^-[A-Za-z]*[cs][A-Za-z]*$/)print FNR "\t@opaque"
      else if(w~/^[A-Za-z0-9_-][A-Za-z0-9_.-]*[.](sh|bash)$/)printf "%d\t@shell\t%s\n",FNR,w
      else native_script(w,"shell")
    }
    else if (check=="package-source" && !package_program(w)) {
      if (w=="-c" || (w~/^[$]/ && w!~/^[$](SHIPYARD_SCRIPTS|[{]SHIPYARD_SCRIPTS[}])\//))
        print FNR "\t@opaque"
      else native_script(w,"shell")
    } else if (check!="package-source") {
      if (native_script(w,"shell"))guest_shell_line=0
      finish_unbound_shell()
    }
    wrapper_shell=0;cmdpos=0;return
  }
  if (installer_set) {installer_set_option(w);return}
  if (compiler_xcrun) {
    if (compiler_xcrun_option) compiler_xcrun_option=0
    else if (w~/^(--?sdk|--?toolchain)$/)compiler_xcrun_option=1
    else if (w!~/^-/) {
      if (w~/^clang([+][+])?$/)report("xcrun " w)
      compiler_xcrun=0
    }
    return
  }
  if (consumer_cmake) {consumer_cmake_option(w);return}
  if (compiler_configure) {
    definition=w
    if (compiler_define || sub(/^-D/,"",definition)) {
      if (definition~/^CMAKE_(C|CXX|OBJC|OBJCXX)_COMPILER(:[A-Za-z]+)?=\/usr\/bin\/clang([+][+])?$/)
        report("/usr/bin/clang")
    }
    compiler_define=(w=="-D")
    return
  }
  if (cmake_call) {
    if (cmake_operand) {cmake_output=w;cmake_operand=0}
    else if (w~/^(-E|-P|--build|--install|--workflow|--open|--version|--help|--list-presets)(=|$)/) {
      cmake_output="";cmake_call=0
    }
    else if (w=="-B") cmake_operand=1
    else if (substr(w,1,2)=="-B") cmake_output=substr(w,3)
    return
  }
  if(history_call) {
    if(history_program_names && history_program=="release-version.sh") {
      if(history_program_operand) {
        history_program_product=(!history_program_product && w~/^[A-Za-z0-9_][A-Za-z0-9_-]*$/)?w:"-"
        history_program_operand=0
      } else if(w=="--product")history_program_operand=1
      else if(w=="--previous" || w=="--no-derive")history_program_historical=1
      else if(w=="--ref")history_program_at_ref=1
    }
    if(history_need_root){history_root=w;history_need_root=0}
    else if(w=="--root")history_need_root=1
    else if(w~/^--root=/)history_root="@unknown"
    return
  }
  if (!cmdpos) return
  if (skiparg) { skiparg = 0; return }
  if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) {
    if(test_version_argv())printf "assignment\t%d\t%s\t%d\n",FNR,command_argv_encode(w),dynamic
    if(check=="script-location" && w~/^SHIPYARD_SCRIPTS=/)printf "%d\t@location-override\n",FNR
    if(check=="consumer-prefix" && w~/^(CMAKE_PREFIX_PATH|MavericksShipyard_DIR)=/) {
      if(cmdword=="export")consumer_setting(w)
      else consumer_env=w
    }
    if (check=="compiler-deviation" && w~/^(CC|CXX|OBJC|OBJCXX|CC_host|CXX_host)=\/usr\/bin\/clang([+][+])?$/)
      report("/usr/bin/clang")
    if(check=="history-version-use" && w~/^(MAVERICKS_ROOT|SHIPYARD_VERSION_SOURCE_ROOT)=/)history_env_override=1
    return
  }
  if (check == "version-wrapper-use" || check=="history-version-use") {
    if (wrapper_shell) {
      if (w=="--" || (w~/^-[A-Za-z]+$/ && w!~/c/))return
      if (check=="history-version-use"){if(history_script(w,dynamic))start_history()}
      else if (wrapper_path(w))report("build/version.sh")
      wrapper_shell=0;cmdpos=0;return
    }
    base=w;sub(/.*\//,"",base)
    if (base~/^(sh|bash|dash|ksh|zsh)$/ || w~/^(source|[.])$/) {wrapper_shell=1;return}
    if (check=="history-version-use") {
      if(base~/^(cd|pushd|popd)$/)history_moved=1
      if(history_script(w,dynamic)){start_history();return}
    } else if (wrapper_path(w))report("build/version.sh")
  }
  if (check=="compiler-deviation" && w~/(^|\/)xcrun$/) {compiler_xcrun=1;cmdpos=0;return}
  if (check=="launcher-only" && w~/(^|\/)xcrun$/) { flags=1;cmdword=w;return }
  if (flags && cmdword=="xcrun" && w~/^(--find|-f)$/) { cmdpos=0;flags=0;return }
  if (flags && cmdword=="xcrun" && w~/^(--sdk|--toolchain|-sdk|-toolchain)$/) { skiparg=1;return }
  if (((check=="consumer-prefix" || check=="script-location") && w=="export") || w in prefix || ((shell_trace() || command_argv_mode()) && w=="/usr/bin/env")) {
    flags=1; sudo=(w=="sudo"); cmdword=w; return
  }
  if (flags && cmdword == "command" && w ~ /^-[vV]$/) { cmdpos = 0; flags = 0; return }
  if (flags && w ~ /^-/) { if (sudo && w ~ /^-[ugCph]$/) skiparg = 1; return }
  cmdpos = 0; flags = 0; sudo = 0
  base = w; sub(/.*\//, "", base)
  if (check == "installer-hook") {
    if (!fndef && w=="exit")report("exit")
    if (!fndef && w=="set")installer_set=1
  } else if (check == "cmake-build-output") {
    if (outside_checkout && base~/^(cd|pushd|popd)$/) cmake_moved=1
    if (!fndef && base~/^(cmake|shipyard-cmake)$/) cmake_call=1
  } else if (check == "consumer-prefix") {
    if (!fndef && base~/^(cmake|shipyard-cmake)$/) {
      consumer_cmake=1
      if(consumer_env!="")consumer_setting(consumer_env)
    }
  } else if (check == "compiler-deviation") {
    if (!fndef && w~/^\/usr\/bin\/clang([+][+])?$/)report(w)
    if (!fndef && base~/^(cmake|shipyard-cmake)$/)compiler_configure=1
  } else if (command_argv_mode()) {
    if(!fndef)start_command_argv(w,base,dynamic)
    else if(test_version_argv() && w~/^[A-Za-z_][A-Za-z0-9_]*$/)
      printf "definition\t%d\t%s\n",FNR,w
  } else if (shell_trace()) {
    if (check=="publisher-source" && !fndef && base=="gh") {publisher_cli="command";publisher_line=FNR;return}
    if (check=="package-source" && !fndef && package_program(w))return
    if (check=="package-source" && !fndef && base=="stevedore") {package_stevedore=1;return}
    if (check=="package-source" && !fndef && base~/^(cp|mv|install)$/) {package_transfer=1;return}
    if (check=="native-clt" && !fndef && stock_tool(w,base))return
    if (check=="native-python" && !fndef && base~/^python3([.][0-9]+)?$/) report(base)
    else if (!fndef && (base~/^(sh|bash|dash|ksh|zsh)$/ || w~/^([.]|source)$/)) {
      wrapper_shell=1;cmdpos=1
      if (check=="native-python" || check=="native-clt")guest_shell_line=FNR
    }
    else if (!fndef && (check=="native-python" || check=="native-clt" || check=="publisher-source") && w=="eval") print FNR "\t@opaque"
    else if (!fndef && base~/^(cd|pushd|popd)$/) print FNR "\t@cwd"
    else if (!fndef && check=="script-location")shared_script_location(w,"exec")
    else if (!fndef && check=="signing-source" && signing_start(w))return
    else if (!fndef) native_script(w,"exec")
  } else if (check == "launcher-only") {
    if (!fndef && base~/^(cmake|ctest|cpack)$/) report(base)
  } else if (check == "wrapper-copy") {
    if (!fndef && base=="cp") {wrapper_cp=1;wrapper_line=FNR}
    if (!fndef && base~/^(cd|pushd|popd)$/)wrapper_cwd_changed=1
  } else if (check == "packager-shared") {
    if (!fndef && base~/^(pkgbuild|productbuild)$/) report(base)
  } else if (check == "history-version-use") {
    return
  } else if (check == "shared-helpers") {
    if (base in removed_alias) report(base)
  } else if (check!="inline-comment-offsets" && !fndef && (base in ban) && !guard) report(base)
}
function atcmd() {
  word_done()
  finish_unbound_shell()
  finish_cmake()
  finish_history()
  finish_publisher()
  finish_signing()
  finish_command_argv()
  finish_wrapper_copy()
  cmdpos = 1; flags = 0; sudo = 0; skiparg = 0; wrapper_shell = 0
  installer_set = installer_option = package_stevedore = package_transfer = 0
  compiler_xcrun = compiler_xcrun_option = compiler_configure = compiler_define = 0
  consumer_cmake = consumer_define = consumer_install = consumer_prefix_arg = 0
  consumer_env=""
}
BEGIN {
  n = split("otool lipo sw_vers installer pkgutil pkgbuild productbuild codesign xcrun plutil hdiutil sips defaults launchctl softwareupdate system_profiler diskutil PlistBuddy", b, " ")
  for (i = 1; i <= n; i++) ban[b[i]] = 1
  # spec: tests/policy-shell-helper-names-test.sh -- only former shared aliases are reserved.
  n = split("mav_deviation_facts mav_deviation_reason mav_fetch_verified mav_fetch_extract mav_fetch_publish mav_fetch_pinned mav_stop_gui_instance mav_sdk_pin mav_sdk_rule mav_sdk_exempt_sha256", b, " ")
  for (i = 1; i <= n; i++) removed_alias[b[i]] = 1
  n = split("sudo command exec time nohup env run xargs then do else elif if while until ! {", b, " ")
  for (i = 1; i <= n; i++) prefix[b[i]] = 1
  q = ""; hd = ""; depth = 0; cont = 0
}
# spec: tests/policy-build-output-ignore-test.sh -- expose a sole cd-and-CMake line for ordered argv verification.
check=="cmake-build-output" && cmake_cwd_hint!="" && $0~/^[ \t]*[^ \t#]/ {
  cmake_source_lines++
  if(cmake_source_lines==1 && $0~/^[ \t]*cd[ \t]+[^;&|<>`]+[ \t]+&&[ \t]+(cmake|shipyard-cmake)[ \t]+[^;&|<>`]+$/)
    cmake_cd_chain=$0
}
hd != "" { t = $0; if (hdtabs) sub(/^\t+/, "", t); if (t == hd) hd = ""; next }
FNR == 1 && /^#!/ { next }
q == "" && !cont && /^[ \t]*#/ { guard = ($0 ~ /^[ \t]*# platform: guarded macOS-only call -- [ \t]*[^ \t\r]/); next }
{
  s = $0; L = length(s); i = 1
  if (q == "" && !cont) atcmd()
  cont = 0; pend = ""
  while (i <= L) {
    c = substr(s, i, 1)
    if (q == "S") { if (c == "'") q = ""; else if (inword) w = w c; i++; continue }
    if (c == "\\") {
      if (i == L) { cont = 1; i++; continue }
      if (inword) {w = w substr(s, i + 1, 1);word_quoted=1}
      i += 2; continue
    }
    if (c == "`") {
      if (depth > 0 && substr(st[depth], 1, 1) == "`") { word_done(); finish_history(); finish_publisher(); finish_signing(); finish_command_argv(); finish_wrapper_copy(); q = substr(st[depth], 2, 1); if (q == "N") q = ""; resume_signing(depth); resume_command_argv(depth); depth--; i++; continue }
      start_substitution("`" (q == "D" ? "D" : "N")); q = ""; atcmd(); i++; continue
    }
    if (q == "D") {
      if (c == "\"") q = ""
      else if (c == "$" && substr(s, i + 1, 1) == "(" && substr(s, i + 2, 1) != "(") { start_substitution("(D"); q = ""; atcmd(); i += 2; continue }
      else if (inword) {w = w c;if(c=="$")word_dynamic=1}
      i++; continue
    }
    if (c == "'") { q = "S"; if ((cmdpos || cmake_call || history_call || installer_set || compiler_xcrun || compiler_configure || consumer_cmake || wrapper_cp || publisher_cli!="" || signing_call || argv_call) && !inword) { inword = 1; w = "" } if (inword) word_quoted=1; i++; continue }
    if (c == "\"") { q = "D"; if ((cmdpos || cmake_call || history_call || installer_set || compiler_xcrun || compiler_configure || consumer_cmake || wrapper_cp || publisher_cli!="" || signing_call || argv_call) && !inword) { inword = 1; w = "" } if (inword) word_quoted=1; i++; continue }
    if (c == " " || c == "\t") { word_done(); i++; continue }
    if (c == "#" && !inword) {
      # spec: tests/check-comments-test.sh -- use the shell token boundary when detecting heredoc delimiters.
      if (check=="inline-comment-offsets") printf "%d\t%d\n", FNR, i
      break
    }
    if (c == "$" && substr(s, i + 1, 1) == "(") {
      if (substr(s, i + 2, 1) == "(") {
        e = index(substr(s, i), "))"); if (e == 0) e = L - i
        if (inword) w = w substr(s, i, e + 1); i += e + 1; continue
      }
      start_substitution("(N"); atcmd(); i += 2; continue
    }
    if (c == "$" && substr(s, i + 1, 1) == "{") {
      e = index(substr(s, i), "}"); if (e == 0) e = L - i + 1
      if ((signing_call || argv_call) && !inword) {inword=1;w=""}
      if (inword) {w = w substr(s, i, e);word_dynamic=1}
      i += e; continue
    }
    if (c == "(") {
      if (case_at("pattern") && !inword) {i++;continue}
      fndef = (inword && substr(s, i + 1, 1) == ")")
      word_done(); fndef = 0
      if (substr(s, i + 1, 1) == ")") { i += 2; atcmd(); continue }
      push("(N"); atcmd(); i++; continue
    }
    if (c == ")") {
      word_done();finish_cmake();finish_history();finish_publisher();finish_signing();finish_command_argv();finish_wrapper_copy()
      if (case_at("pattern")) {case_phase[cases]="body";atcmd();i++;continue}
      if (depth > 0 && substr(st[depth], 1, 1) == "(") { q = substr(st[depth], 2, 1); if (q == "N") q = ""; resume_signing(depth); resume_command_argv(depth); depth--; cmdpos = 0 }
      else atcmd()
      i++; continue
    }
    if (c==";" && scans_cases() && substr(s,i+1,1)~/^[;&]$/) {
      # spec: tests/check-host-tools-test.sh -- a pending nested esac closes before the outer arm delimiter.
      word_done()
      if (case_at("body")) {
        atcmd();case_phase[cases]="pattern"
        i+=(substr(s,i,3)==";;&" ? 3 : 2);continue
      }
    }
    if (c == ";" || c == "&" || c == "|") { atcmd(); i++; continue }
    if (c == "<" && substr(s, i + 1, 1) == "<" && substr(s, i + 2, 1) != "<") {
      if((signing_call || argv_call) && inword && !word_quoted && w~/^[0-9]+$/)inword=0
      word_done(); r = substr(s, i + 2); hdtabs = (substr(r, 1, 1) == "-"); if (hdtabs) r = substr(r, 2)
      if(signing_call)signing_redirection=1
      if(argv_call)argv_redirection=1
      sub(/^[ \t]*/, "", r); gsub(/["'\\]/, "", r); match(r, /^[A-Za-z_][A-Za-z0-9_]*/)
      if (RLENGTH > 0) pend = substr(r, 1, RLENGTH)
      i += 2; continue
    }
    if (c == "<" || c == ">") {
      descriptor=""
      if((signing_call || argv_call) && inword && !word_quoted && w~/^[0-9]+$/) {descriptor=w;inword=0}
      word_done();finish_unbound_shell();cmdpos=0
      if(signing_call)signing_redirection=1
      if(argv_call) {
        argv_redirection=(c==">"?"write":1)
        if(test_version_argv() && c=="<" && (descriptor=="" || descriptor=="0") &&
           substr(s,i+1,1)!~/^[&]$/)argv_redirection="read"
      }
      if((signing_call || argv_call) && (substr(s,i+1,1)==c || substr(s,i+1,1)~/^[&|]$/))i++
      i++;continue
    }
    if (!inword) { inword = 1; w = "" }
    if (wrapper_cp && c == "*")word_star=1
    if ((history_program_names || test_version_argv()) && c == "$")word_dynamic=1
    if (signing_call && (c=="$" || c=="*" || c=="?" || c=="["))word_dynamic=1
    w = w c; i++
  }
  if (q == "") word_done()
  guard = 0
  if (pend != "") hd = pend
}

END {
  if(cmake_source_lines==1 && cmake_cd_chain!="")print cmake_cd_chain > cmake_cwd_hint
  finish_cmake();finish_history();finish_publisher();finish_signing();finish_command_argv();finish_unbound_shell();finish_wrapper_copy()
}
