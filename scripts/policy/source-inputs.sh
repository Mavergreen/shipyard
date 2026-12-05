#!/bin/sh
# platform: host-agnostic
# spec: tests/prepare-product-sources-test.sh -- source declarations are data and must cover the complete source snapshot.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
mode=${1:-}; [ $# -gt 0 ] && shift
case "$mode" in
  pin) [ $# = 2 ] || exit 2 ;;
  pin-split) [ $# = 4 ] || exit 2 ;;
  plan) [ $# = 3 ] || exit 2 ;;
  validate-manifest) [ $# = 1 ] || exit 2 ;;
  *) exit 2 ;;
esac
split_pin_path_awk='
  function split_pin_path(p) {
    return p!="-" && p ~ /^[.A-Za-z0-9_\/-]+$/ && p !~ /^\/|(^|\/)\.\.?($|\/)|\/\//
  }
'
finished=0
scratch="$(mktemp -d "${TMPDIR:-/tmp}/source-inputs.XXXXXX")"
trap 'rc=$?; rm -rf "$scratch"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
case "$mode" in pin|plan)
  if [ "$mode" = plan ]; then sh "$SELF/format.sh" validate "$1" || exit 2; fi
  i=0
  for input in "$@"; do
    if [ "$mode" = pin ] && [ "$i" = 1 ]; then break; fi
    [ -f "$input" ] && [ -r "$input" ] || exit 2
    LC_ALL=C tr -d '\000' < "$input" > "$scratch/input.$i" || exit 2
    cmp -s "$input" "$scratch/input.$i" || exit 2
    i=$((i+1))
  done
  if [ "$mode" = pin ]; then set -- "$scratch/input.0" "$2"
  else set -- "$scratch/input.0" "$scratch/input.1" "$scratch/input.2"; fi ;;
esac
case "$mode" in
pin)
  [ $# = 2 ] && [ -r "$1" ] || exit 2
  LC_ALL=C awk -v mode="$2" '
    /^#/ || /^[[:space:]]*$/ {next}
    { i=index($0,"="); k=substr($0,1,i-1); v=substr($0,i+1)
      if(!i || k !~ /^(REPO|REF|DIGEST|SHA256|TREE_SHA256|TREE_FORMAT|URL|VERSION|TOP|TARBALL_SHA256|LOCK_SHA256|TAG)$/ || v=="" || seen[k]++ || $0 ~ /[\r\t]/)bad=1
      if(k ~ /^(URL|TOP)$/ && mode!="release-archive")bad=1
      if(k=="VERSION" && mode!="release-archive" && mode!="component-tarball")bad=1
      if(k ~ /^(TARBALL_SHA256|LOCK_SHA256|TAG)$/ && mode!="component-tarball")bad=1
      value[k]=v
    }
    END {
      d=value["DIGEST"]; sha=value["SHA256"]; repo=value["REPO"]
      if(mode=="release-archive") {
        url=value["URL"];version=value["VERSION"];top=value["TOP"]
        if(url !~ /^(https:\/\/[^\/@?#[:space:]]+\/[^?#[:space:]]+|file:\/\/\/[^?#[:space:]]+)$/ || version !~ /^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || top !~ /^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || length(sha)!=64 || sha ~ /[^a-f0-9]/)bad=1
        if(seen["REPO"] || seen["REF"] || seen["DIGEST"] || seen["TREE_SHA256"] || seen["TREE_FORMAT"])bad=1
        if(bad)exit 2
        printf "%s\t%s\t%s\t%s\n",url,version,top,sha
        exit
      }
      if(mode=="vendored") {
        tree=value["TREE_SHA256"]; profile=value["TREE_FORMAT"]
        if(length(tree)!=64 || tree ~ /[^a-f0-9]/ || (profile!="" && profile!="shipyard-tree/v1"))bad=1
        if(bad)exit 2
        printf "%s\t%s\n",tree,(profile=="" ? "-" : profile)
        exit
      }
      if(repo=="" || repo ~ /^-/ || length(d)!=40 || d ~ /[^a-f0-9]/ || seen["TREE_SHA256"] || seen["TREE_FORMAT"])bad=1
      if(mode=="component-tarball") {
        if(seen["SHA256"] && seen["TARBALL_SHA256"])bad=1
        if(seen["TARBALL_SHA256"])sha=value["TARBALL_SHA256"]
        lock_hash=value["LOCK_SHA256"]
        if(seen["LOCK_SHA256"] && (length(lock_hash)!=64 || lock_hash~/[^a-f0-9]/))bad=1
        if(seen["VERSION"] && value["VERSION"]!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/)bad=1
        if(seen["TAG"] && value["TAG"]!~/^[A-Za-z0-9][A-Za-z0-9._+-]*$/)bad=1
      }
      if(mode=="github-tarball" || mode=="component-tarball") {if(length(sha)!=64 || sha ~ /[^a-f0-9]/ || repo !~ /^https:\/\/github.com\/[^\/]+\/[^\/]+$/)bad=1}
      else if(mode=="git") {if(value["REF"]=="" || value["REF"] ~ /^-/ || sha!="" || (repo !~ /^https:\/\/[^ ]+$/ && repo !~ /^file:\/\/\//))bad=1}
      else bad=1
      if(bad)exit 2
      printf "%s\t%s\t%s\t%s\n",repo,(value["REF"]=="" ? "-" : value["REF"]),d,(sha=="" ? "-" : sha)
    }' "$1"
  ;;
pin-split)
  # spec: tests/policy-source-split-pins-test.sh -- replace a literal token in the path and archive root with the frozen version.
  i=0
  for input in "$1" "$2"; do
    [ -f "$input" ] && [ -r "$input" ] || exit 2
    LC_ALL=C tr -d '\000' < "$input" > "$scratch/split.$i" || exit 2
    cmp -s "$input" "$scratch/split.$i" || exit 2
    i=$((i+1))
  done
  LC_ALL=C SHIPYARD_SPLIT_URL="$3" SHIPYARD_SPLIT_TOP="$4" awk '
    {sub(/^[[:space:]]+/, "");sub(/[[:space:]]+$/, "");if($0=="")next}
    FILENAME==ARGV[1] {version=$0;versions++;next}
    {sha=$0;hashes++}
    END {
      url=ENVIRON["SHIPYARD_SPLIT_URL"];top=ENVIRON["SHIPYARD_SPLIT_TOP"]
      if(versions!=1 || hashes!=1 || version!~/^[0-9]+[.][0-9]+[.][0-9]+$/ || length(sha)!=64 || sha~/[^a-f0-9]/)exit 2
      if(url!~/^(https:\/\/[^\/@?#{}[:space:]]+\/|file:\/\/\/)/ || url~/[\\[:space:]]/ || top~/[\\[:space:]]/)exit 2
      if(!gsub(/[{]version[}]/,version,url) || gsub(/[{]version[}]/,version,top)!=1 || url~/[{}]/ || top~/[{}]/)exit 2
      print "URL=" url "\nVERSION=" version "\nSHA256=" sha "\nTOP=" top
    }' "$scratch/split.0" "$scratch/split.1" > "$scratch/resolved" || exit 2
  sh "$SELF/source-inputs.sh" pin "$scratch/resolved" release-archive || exit 2
  ;;
plan)
  [ $# = 3 ] || exit 2
  LC_ALL=C awk -F '\t' "$split_pin_path_awk"'
    function issue(s,c) {print "source-inputs: " s > "/dev/stderr"; if(code!=2)code=c}
    function path(p) {return p!="" && p!="-" && p !~ /^\/|(^|\/)\.\.?($|\/)|\/\//}
    FILENAME==ARGV[1] {
      if($1=="subject") {
        files[$2]=$3; hashes[$2]=$5; origin[$2]=$7
        if($2 ~ /(^|\/)components\/[^\/]+\/version$/ || $2 ~ /(^|\/)[^\/]+[.]pin$/ || $2 ~ /(^|\/)pinned[^\/]+$/)pins[$2]=1
        if($2 ~ /[.]patch$/)patches[$2]=1
      }; next
    }
    FILENAME==ARGV[2] {if($0 !~ /^#/ && NF==8)decisions[$1]=$2; next}
    /^#/ || NF==0 {next}
    {
      if($1=="source") {
        if($2 !~ /^[a-z][a-z0-9-]*$/ || names[$2]++)issue("invalid source declaration",2)
        if($3=="release-archive-split") {
          if(NF!=7 || !split_pin_path($4) || !split_pin_path($5) || $4==$5 || $6=="" || $7=="")issue("invalid split release source declaration",2)
          for(i=4;i<=5;i++) {
            if(files[$i]!="file" || origin[$i]!="tracked" || pin_owner[$i]++)issue("missing, untracked or repeated split release pin " $i,1)
            split_pin[$i]=1;covered[$i]=1
          }
        } else {
          if(NF!=4 || $3 !~ /^(github-tarball|git|release-archive)$/ || !path($4))issue("invalid source declaration",2)
          if(files[$4]!="file" || pin_owner[$4]++)issue("missing or repeated pin " $4,1)
          covered[$4]=1
        }
        sources[$2]=1; src[++ns]=$0
      } else if($1=="patch-set") {
        if(NF!=3 || !path($3) || dirs[$3]++)issue("invalid or repeated patch set",2)
        patch_source[$3]=$2; sets[++np]=$0
      } else if($1=="exclude") {
        if(NF!=2 || !path($2) || excluded[$2]++)issue("invalid exclusion",2)
        if(files[$2]!="file" || decisions[$2]!=hashes[$2])issue("exclusion needs a current scoped decision " $2,1)
        covered[$2]=1; exc[++ne]=$0
      } else issue("unknown declaration",2)
    }
    END {
      if(!ns)issue("no sources declared",2)
      for(d in patch_source) {
        if(!(patch_source[d] in sources))issue("patch set names undeclared source " patch_source[d],1)
        found=0
        for(p in patches)if(index(p,d "/")==1 && substr(p,length(d)+2) !~ /\//) {
          if(covered[p]++)issue("patch covered more than once " p,1)
          if(files[p]!="file" || decisions[p]!=hashes[p])issue("patch needs a current scoped decision " p,1)
          found++
        }
        if(!found)issue("empty or unavailable patch set " d,1)
      }
      for(p in split_pin)if(excluded[p])issue("split release pin also excluded " p,1)
      for(p in pins)if(!covered[p])issue("undeclared pin " p,1)
      for(p in patches)if(!covered[p])issue("undeclared patch " p,1)
      if(code)exit code
      for(i=1;i<=ns;i++)print src[i]
      for(i=1;i<=np;i++)print sets[i]
      for(i=1;i<=ne;i++)print exc[i]
    }' "$1" "$3" "$2"
  ;;
validate-manifest)
  [ $# = 1 ] && [ -r "$1" ] || exit 2
  w=$scratch/manifest
  LC_ALL=C tr -d '\000' < "$1" > "$w" || exit 2
  cmp -s "$1" "$w" || exit 2
  LC_ALL=C awk -F '\t' "$split_pin_path_awk"'
    function hash(s) {return length(s)==64 && s !~ /[^a-f0-9]/}
    function field(s,t) {t=s; gsub(/%25|%09|%0A|%0D/,"",t); return t !~ /%|[\r\001-\010\013\014\016-\037]/}
    NR==1 {if(NF!=2 || $1!="schema" || $2!="shipyard-sources/v1")bad=1; next}
    {
      if(done) {bad=1; next}
      if($1=="end") {if(NF!=2 || $2 !~ /^[0-9]+$/ || $2+0!=n)bad=1; done=1; next}
      n++; for(i=1;i<=NF;i++)if(!field($i) || $i=="")bad=1
      if($1=="identity") {
        if(NF!=3 || identities[$2]++)bad=1
        identity_value[$2]=$3
        if($2=="tree-profile") {if($3!="shipyard-tree/v1")bad=1}
        else if($2 ~ /^(source-snapshot-sha256|inputs-sha256|decisions-sha256)$/) {if(!hash($3))bad=1}
        else bad=1
      } else if($1=="source") {
        if(NF!=5 || $2 !~ /^[a-z][a-z0-9-]*$/ || sources[$2]++ || !hash($3) || $4 !~ /^(github-tarball|git|release-archive|release-archive-split)$/ || !hash($5))bad=1
        source_pin[$2]=$3; source_mode[$2]=$4
      } else if($1=="pin") {
        if(NF!=8 || pins[$2]++ || !hash($4) || length($6)!=40 || $6 ~ /[^a-f0-9]/ || ($7!="-" && !hash($7)))bad=1
        pin_hash[$2]=$4; pin_path[$2]=$3; pin_archive[$2]=$7; pin_kind[$2]="commit";if(pin_paths[$3]++)bad=1
      } else if($1=="release-pin") {
        if(NF!=8 || pins[$2]++ || !hash($4) || !hash($7) || $5 !~ /^(https:\/\/|file:\/\/\/)/ || $6 !~ /^[A-Za-z0-9][A-Za-z0-9._+-]*$/ || $8 !~ /^[A-Za-z0-9][A-Za-z0-9._+-]*$/)bad=1
        pin_hash[$2]=$4;pin_path[$2]=$3;pin_archive[$2]=$7;pin_kind[$2]="release-archive";if(pin_paths[$3]++)bad=1
      } else if($1=="release-version-pin") {
        if(NF!=4 || version_pins[$2]++ || !hash($4) || pin_paths[$3]++)bad=1
        version_pin_path[$2]=$3
      } else if($1=="patch-set") {
        if(NF!=4 || sets[$3]++ || !hash($4))bad=1
        refs[$2]=1; set_source[$3]=$2; set_digest[$3]=$4
      } else if($1=="patch") {
        if(NF!=5 || patches[$3]++ || !hash($4) || $5 !~ /^[1-9][0-9]*$/ || $5+0!=++order[$2])bad=1
        refs[$2]=1; patch_hash[$3]=$4; patch_source[$3]=$2
      } else if($1=="compat-unit") {
        if(NF!=4 || units[$2]++ || !hash($3) || !hash($4))bad=1
        unit_hash[$2]=$3; unit_decisions[$2]=$4
      } else if($1=="excluded") {if(NF!=4 || excluded[$2]++ || !hash($3) || !hash($4))bad=1; excluded_decisions[$2]=$4}
      else bad=1
    }
    END {
      if(!done || !n || !identities["tree-profile"] || !identities["source-snapshot-sha256"] || !identities["inputs-sha256"] || !identities["decisions-sha256"])bad=1
      total=0; for(s in sources) {
        total++; if(pins[s]!=1 || pin_hash[s]!=source_pin[s] || (pin_path[s] in excluded))bad=1
        release_mode=(source_mode[s]~/^release-archive(-split)?$/)
        if((release_mode ? "release-archive" : "commit")!=pin_kind[s])bad=1
        if(release_mode && !hash(pin_archive[s]))bad=1
        split_mode=(source_mode[s]=="release-archive-split")
        if(split_mode!=(s in version_pins))bad=1
        if(split_mode && (!split_pin_path(pin_path[s]) || !split_pin_path(version_pin_path[s])))bad=1
        if(source_mode[s]=="github-tarball" && !hash(pin_archive[s]))bad=1
        if(source_mode[s]=="git" && pin_archive[s]!="-")bad=1
      }
      for(s in pins)if(!(s in sources))bad=1
      for(s in version_pins)if(!(s in sources) || (version_pin_path[s] in excluded))bad=1
      for(s in refs)if(!(s in sources))bad=1
      for(p in patches) {
        if(units[p]!=1 || unit_hash[p]!=patch_hash[p] || unit_decisions[p]!=identity_value["decisions-sha256"] || (p in excluded))bad=1
        count=0
        for(d in sets)if(index(p,d "/")==1 && substr(p,length(d)+2) !~ /\//) {
          count++; members[d]++; if(patch_source[p]!=set_source[d])bad=1
        }
        if(count!=1)bad=1
      }
      for(d in sets)if(!members[d])bad=1
      for(p in excluded)if(excluded_decisions[p]!=identity_value["decisions-sha256"])bad=1
      for(p in units)if(!(p in patches))bad=1
      exit (bad || !total) ? 2 : 0
    }' "$w" || exit 2
  awk -F '\t' '$1=="patch-set" {print $2 "\t" $3 "\t" $4}' "$w" > "$scratch/sets" || exit 2
  tab="$(printf '\t')"
  while IFS="$tab" read -r source directory expected; do
    awk -F '\t' -v src="$source" -v dir="$directory/" '$1=="patch" && $2==src && index($3,dir)==1 && substr($3,length(dir)+1) !~ /\// {print $3 "\t" $4}' "$w" > "$scratch/members" || exit 2
    shasum -a 256 < "$scratch/members" > "$scratch/hash" || exit 2
    read -r actual rest < "$scratch/hash" || exit 2
    [ "$actual" = "$expected" ] || exit 2
  done < "$scratch/sets"
  ;;
*) echo 'usage: source-inputs.sh pin FILE MODE | pin-split VERSION SHA256 URL TOP | plan SNAPSHOT INPUTS DECISIONS | validate-manifest FILE' >&2; exit 2 ;;
esac

finished=1
