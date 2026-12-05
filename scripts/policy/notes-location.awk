# platform: host-agnostic
# spec: tests/check-release-notes-test.sh -- recognize explicitly titled standing documentation in release body source.
  function standing(text) {
    sub(/^[ \t]+/, "", text)
    sub(/[ \t]+$/, "", text)
    if (text ~ /^(\*\*.*\*\*|__.*__)$/) text=substr(text,3,length(text)-4)
    return tolower(text) ~ /^(installation|install steps|how to install|usage|how to use|known limits|known limitations)$/
  }
  {
    line=$0
    sub(/\r$/, "", line)
    if (match(line, /^ +/) && RLENGTH <= 3) line=substr(line, RLENGTH+1)
    if (comment || (fence == "" && line ~ /^<!--/)) {
      comment=(line !~ /-->/)
      previous=""
      next
    }
    if (match(line, /^(```+|~~~+)/)) {
      delimiter=substr(line, 1, 1)
      if (fence == "") {
        fence=delimiter
        width=RLENGTH
      } else if (delimiter == fence && RLENGTH >= width && substr(line, RLENGTH+1) ~ /^[ \t]*$/) {
        fence=""
      }
      previous=""
      next
    }
    if (fence != "") next
    if (match(line, /^#+[ \t]/) && RLENGTH <= 7) {
      sub(/^#+[ \t]+/, "", line)
      sub(/[ \t]+#+[ \t]*$/, "", line)
      if (standing(line)) { print line; exit }
    } else if (line ~ /^<[hH][1-6]>.*<\/[hH][1-6]>[ \t]*$/) {
      sub(/^<[hH][1-6]>/, "", line)
      sub(/<\/[hH][1-6]>[ \t]*$/, "", line)
      if (standing(line)) { print line; exit }
    } else if (line ~ /^(=+|-+)[ \t]*$/ && standing(previous)) {
      print previous
      exit
    }
    previous=line
  }
