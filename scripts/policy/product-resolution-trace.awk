function fail(message) {
  print "invalid\t" message
  bad=1
  exit 2
}
function quoted_argv(line,    cursor,c,escaped,value,n,closed) {
  cursor=1
  while (cursor<=length(line)) {
    c=substr(line,cursor++,1)
    if (c==" " || c=="\t") continue
    if (c!="\"") fail("invalid quoted driver arguments")
    value=""
    closed=0
    while (cursor<=length(line)) {
      c=substr(line,cursor++,1)
      if (c=="\"") {
        closed=1
        break
      }
      if (c=="\\") {
        escaped=substr(line,cursor++,1)
        if (escaped!="\\" && escaped!="\"" && escaped!="$") fail("unknown driver argument escape")
        c=escaped
      }
      if (c ~ /[\001-\037\177]/) fail("control byte in driver argument")
      value=value c
    }
    if (!closed || (cursor<=length(line) && substr(line,cursor,1)!~/[ \t]/))
      fail("invalid quoted driver arguments")
    arg[++n]=value
  }
  return n
}
function header_option(word) {
  return word ~ /^(-I|-isystem|-idirafter|-iquote|-internal-isystem|-internal-externc-isystem|-cxx-isystem|-c-isystem|-objc-isystem|-objcxx-isystem)$/
}
function record(kind,value) {
  if (value=="" || value~/^[=$]/) fail("unresolved search path")
  print kind "\t" value
}
function search_arg(word) {
  if (word ~ /^@/) fail("unresolved response file")
  if (word ~ /^(-ivfsoverlay|-vfsoverlay|-fmodule-file|-filelist)$/ ||
      word ~ /^(-ivfsoverlay|-vfsoverlay|-fmodule-file|-filelist)=/)
    fail("unresolved virtual or indirect inputs")
}
/(^|: )[[:space:]]*(fatal )?error:/ { fail("driver reported an error") }
/^[[:space:]]*"/ {
  argc=quoted_argv($0)
  if (argc<2) fail("empty driver job")
  compile=arg[2]=="-cc1"
  link=arg[1] ~ /(^|\/)(portable-ld|ld|ld64|ld\.lld|ld64\.lld)$/
  if (!compile && !link) fail("unrecognized driver job")
  jobs++
  for (i=2;i<=argc;i++) {
    word=arg[i]
    search_arg(word)
    if (compile && header_option(word)) {
      if (++i>argc) fail("missing header path")
      record("header",arg[i])
    } else if (compile && word ~ /^-I./) {
      record("header",substr(word,3))
    } else if (link && word=="-L") {
      if (++i>argc) fail("missing library search path")
      record("libdir",arg[i])
    } else if (link && word ~ /^-L./) {
      record("libdir",substr(word,3))
    } else if (link && (word ~ /^-l(recaulk([.-].*)?|:librecaulk.*)$/ ||
        (word=="-l" && i<argc && arg[i+1] ~ /^(recaulk([.-].*)?|:librecaulk.*)$/))) {
      fail("unresolved Recaulk library name")
    } else if (link && word ~ /(^|\/)librecaulk([.-][^\/]*)?\.(a|dylib|so)(\.[0-9]+)*$/) {
      record("library",word)
    }
  }
}
END { if (!bad && !jobs) fail("no compiler or linker jobs in trace") }
