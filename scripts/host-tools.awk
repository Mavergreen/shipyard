# platform: host-agnostic
# spec: scripts/check-host-tools.sh -- reads ONE host-agnostic file and prints
#       "<line>\t<tool>\t<text>" for every macOS-only tool it finds at command position. A lexer,
#       not a line regex, because check 18's line regex is blind to a bare "(", a path, a prefix
#       command and a multi-line string, and real breakage hid in each.
function report(tool) { printf "%d\t%s\t%s\n", FNR, tool, $0 }
function push(v) { st[++depth] = v }
# spec: tests/policy-launcher-only-test.sh -- case labels are patterns; commands in their bodies and selector substitutions still count.
function case_at(phase) {
  return check=="launcher-only" && cases>0 && case_depth[cases]==depth && case_phase[cases]==phase
}
function case_word(quoted) {
  if (case_at("selector")) {case_phase[cases]="in";return 1}
  if (case_at("in")) {
    if (w=="in" && !quoted) {case_phase[cases]="pattern";cmdpos=1}
    return 1
  }
  if (case_at("pattern") || (cmdpos && case_at("body") && w=="esac" && !quoted)) {
    if (w=="esac" && !quoted) {cases--;cmdpos=0}
    return 1
  }
  if (check=="launcher-only" && cmdpos && w=="case" && !quoted) {
    case_depth[++cases]=depth;case_phase[cases]="selector"
    return 1
  }
  return 0
}
function start_substitution(v) {
  if (case_at("selector")) {
    if (inword) word_done()
    else case_phase[cases]="in"
  }
  push(v)
}
function wrapper_path(word) {
  return word=="build/version.sh" || word=="./build/version.sh" ||
         word=="$GITHUB_WORKSPACE/build/version.sh" || word=="${GITHUB_WORKSPACE}/build/version.sh"
}
function finish_cmake() {
  if (cmake_output!="") print cmake_output
  cmake_output="";cmake_call=0;cmake_operand=0
}
function word_done(   base,quoted) {
  if (!inword) return
  inword = 0;quoted=word_quoted;word_quoted=0
  if (case_word(quoted)) return
  if (cmake_call) {
    if (cmake_operand) {cmake_output=w;cmake_operand=0}
    else if (w~/^(-E|-P|--build|--install|--workflow|--open|--version|--help|--list-presets)(=|$)/) {
      cmake_output="";cmake_call=0
    }
    else if (w=="-B") cmake_operand=1
    else if (substr(w,1,2)=="-B") cmake_output=substr(w,3)
    return
  }
  if (!cmdpos) return
  if (skiparg) { skiparg = 0; return }
  if (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/) return
  if (check == "version-wrapper-use") {
    if (wrapper_shell) {
      if (w=="--" || (w~/^-[A-Za-z]+$/ && w!~/c/))return
      if (wrapper_path(w))report("build/version.sh")
      wrapper_shell=0;cmdpos=0;return
    }
    base=w;sub(/.*\//,"",base)
    if (base~/^(sh|bash|dash|ksh|zsh)$/ || w~/^(source|[.])$/) {wrapper_shell=1;return}
    if (wrapper_path(w))report("build/version.sh")
  }
  if (check=="launcher-only" && w~/(^|\/)xcrun$/) { flags=1;cmdword=w;return }
  if (flags && cmdword=="xcrun" && w~/^(--find|-f)$/) { cmdpos=0;flags=0;return }
  if (flags && cmdword=="xcrun" && w~/^(--sdk|--toolchain|-sdk|-toolchain)$/) { skiparg=1;return }
  if (w in prefix) { flags = 1; sudo = (w == "sudo"); cmdword = w; return }
  if (flags && cmdword == "command" && w ~ /^-[vV]$/) { cmdpos = 0; flags = 0; return }
  if (flags && w ~ /^-/) { if (sudo && w ~ /^-[ugCph]$/) skiparg = 1; return }
  cmdpos = 0; flags = 0; sudo = 0
  base = w; sub(/.*\//, "", base)
  if (check == "cmake-build-output") {
    if (!fndef && base~/^(cmake|shipyard-cmake)$/) cmake_call=1
  } else if (check == "launcher-only") {
    if (!fndef && base~/^(cmake|ctest|cpack)$/) report(base)
  } else if (check == "packager-shared") {
    if (!fndef && base~/^(pkgbuild|productbuild)$/) report(base)
  } else if (check == "shared-helpers") {
    if (base in removed_alias) report(base)
  } else if (!fndef && (base in ban) && !guard) report(base)
}
function atcmd() { word_done(); finish_cmake(); cmdpos = 1; flags = 0; sudo = 0; skiparg = 0; wrapper_shell = 0 }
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
      if (depth > 0 && substr(st[depth], 1, 1) == "`") { word_done(); q = substr(st[depth], 2, 1); if (q == "N") q = ""; depth--; i++; continue }
      start_substitution("`" (q == "D" ? "D" : "N")); q = ""; atcmd(); i++; continue
    }
    if (q == "D") {
      if (c == "\"") q = ""
      else if (c == "$" && substr(s, i + 1, 1) == "(" && substr(s, i + 2, 1) != "(") { start_substitution("(D"); q = ""; atcmd(); i += 2; continue }
      else if (inword) w = w c
      i++; continue
    }
    if (c == "'") { q = "S"; if ((cmdpos || cmake_call) && !inword) { inword = 1; w = "" } if (inword) word_quoted=1; i++; continue }
    if (c == "\"") { q = "D"; if ((cmdpos || cmake_call) && !inword) { inword = 1; w = "" } if (inword) word_quoted=1; i++; continue }
    if (c == " " || c == "\t") { word_done(); i++; continue }
    if (c == "#" && !inword) break
    if (c == "$" && substr(s, i + 1, 1) == "(") {
      if (substr(s, i + 2, 1) == "(") {
        e = index(substr(s, i), "))"); if (e == 0) e = L - i
        if (inword) w = w substr(s, i, e + 1); i += e + 1; continue
      }
      start_substitution("(N"); atcmd(); i += 2; continue
    }
    if (c == "$" && substr(s, i + 1, 1) == "{") {
      e = index(substr(s, i), "}"); if (e == 0) e = L - i + 1
      if (inword) w = w substr(s, i, e); i += e; continue
    }
    if (c == "(") {
      if (case_at("pattern") && !inword) {i++;continue}
      fndef = (inword && substr(s, i + 1, 1) == ")")
      word_done(); fndef = 0
      if (substr(s, i + 1, 1) == ")") { i += 2; atcmd(); continue }
      push("(N"); atcmd(); i++; continue
    }
    if (c == ")") {
      word_done();finish_cmake()
      if (case_at("pattern")) {case_phase[cases]="body";atcmd();i++;continue}
      if (depth > 0 && substr(st[depth], 1, 1) == "(") { q = substr(st[depth], 2, 1); if (q == "N") q = ""; depth--; cmdpos = 0 }
      else atcmd()
      i++; continue
    }
    if (c==";" && case_at("body") && substr(s,i+1,1)~/^[;&]$/) {
      atcmd();case_phase[cases]="pattern"
      i+=(substr(s,i,3)==";;&" ? 3 : 2);continue
    }
    if (c == ";" || c == "&" || c == "|") { atcmd(); i++; continue }
    if (c == "<" && substr(s, i + 1, 1) == "<" && substr(s, i + 2, 1) != "<") {
      word_done(); r = substr(s, i + 2); hdtabs = (substr(r, 1, 1) == "-"); if (hdtabs) r = substr(r, 2)
      sub(/^[ \t]*/, "", r); gsub(/["'\\]/, "", r); match(r, /^[A-Za-z_][A-Za-z0-9_]*/)
      if (RLENGTH > 0) pend = substr(r, 1, RLENGTH)
      i += 2; continue
    }
    if (c == "<" || c == ">") { word_done(); cmdpos = 0; i++; continue }
    if (!inword) { inword = 1; w = "" }
    w = w c; i++
  }
  if (q == "") word_done()
  guard = 0
  if (pend != "") hd = pend
}

END {finish_cmake()}
