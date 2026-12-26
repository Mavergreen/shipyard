# platform: host-agnostic
#   usage: . scripts/lib/input-key.sh; input_key DECL; input_key_explain DECL; fixture_path NAME;
#          fixture_lookup NAME; pass_recorded TEST KEY; record_pass TEST KEY
#          DECL is a repo-relative file whose leading comment block holds "# inputs: <glob>..."
#          lines (whitespace-separated; a space inside a name is written \  or the token is
#          "double-quoted"; $VAR/rel names a tree under an environment directory). input_key prints
#          the 64-hex SHA-256 over the sorted "<sha256>  <name>" lines of every matched file plus the
#          declaring file, this library, the tools (CC CXX AR NM LIPO LD OTOOL, SHIPYARD_KEY_TOOLS),
#          their macOS package receipts, the SDK and the host; input_key_explain prints those lines.
#          Both run from the repo root. Return 1, naming the reason on stderr, when no key can be
#          made: a header naming no input ("declares no inputs"), an unreadable input, a glob
#          matching no file, a bare directory (write dir/**), a .. segment, an unset or malformed
#          VAR, a symlink loop, a tool variable of more than one word or a tool path with a space.
#          **/ matches zero or more directories. INPUT_KEY_LIB names this file for the
#          helper:input-key line when the shell cannot (dash; bash finds it through BASH_SOURCE).
#          Definitions only, like vercmp.sh.

# spec: tests/input-key-test.sh -- a sourced file cannot learn its own path under dash, so bash's
#       BASH_SOURCE is the default and INPUT_KEY_LIB the override.
IK_SOURCE="${BASH_SOURCE:-}"

# platform: 10.9 has shasum (perl) and no sha256sum; Linux has both, sha256sum always.
ik_sum() {
  ik_h="$( { if command -v shasum >/dev/null 2>&1; then shasum -a 256; else sha256sum; fi; } 2>/dev/null | awk '{print $1}')"
  [ -n "$ik_h" ] || { echo "input-key: no working sha256 tool (shasum or sha256sum)" >&2; return 1; }
  printf '%s\n' "$ik_h"
}

# platform: xargs -0 runs the command once with no arguments on empty input under GNU; callers
#           check the list is non-empty first.
ik_xsum() {
  if command -v shasum >/dev/null 2>&1; then xargs -0 shasum -a 256; else xargs -0 sha256sum; fi
}

# spec: tests/input-key-test.sh -- ik_emit NAME VALUE / ik_efile NAME FILE: one key line whose digest is of the value or content.
ik_emit() { ik_d="$(printf '%s' "$2" | ik_sum)" || return 1; printf '%s  %s\n' "$ik_d" "$1"; }
ik_efile() {
  [ -r "$2" ] || { echo "input-key: cannot read $2 (for $1)" >&2; return 1; }
  ik_d="$(ik_sum < "$2")" || return 1
  printf '%s  %s\n' "$ik_d" "$1"
}

# spec: Mavergreen/fleet comments-cite -- ik_header_end FILE: how many lines the file's leading comment header holds, on stdout.
#       The header is the comment block before the first line that does not start with "#" (a blank
#       line ends it); a #! first line belongs to it. comments-cite reads an "# inputs:" line in that
#       header as ik_tokens does: a directive, not a comment.
ik_header_end() {
  awk '/^#/ { n = NR; next } { exit } END { print n + 0 }' "$1"
}

# spec: tests/input-key-test.sh "multi-line" -- ik_tokens FILE: the whitespace-split words of every "# inputs:" line in the header (see
#       ik_header_end), one per line.
ik_tokens() {
  ik_he="$(ik_header_end "$1")" || return 1
  awk -v HEND="$ik_he" '
    NR > HEND { exit }
    NR == 1 && /^#!/ { next }
    /^#/ {
      if ($0 !~ /^#[ \t]*inputs:/) next
      s = $0; sub(/^#[ \t]*inputs:[ \t]*/, "", s)
      n = length(s); tok = ""; has = 0; q = 0
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\" && i < n) { i++; tok = tok substr(s, i, 1); has = 1 }
        else if (c == "\"") { q = !q; has = 1 }
        else if (!q && (c == " " || c == "\t")) { if (has) print tok; tok = ""; has = 0 }
        else { tok = tok c; has = 1 }
      }
      if (has) print tok
      next
    }' "$1"
}

# spec: tests/input-key-test.sh "symlink-loop-2" -- ik_loopchk R STACK DEPTH ERRFILE CTX: R is a
#       physical directory and STACK the newline-separated physical directories followed to reach it.
#       Each symlink to a directory found under R is a loop when its target is, or contains, the
#       link's own parent or any directory in STACK; otherwise the target is checked in turn.
ik_loopchk() (
  r=$1; stack=$2; d=$3; f=$4; ctx=$5
  find "$r" -type l > "$f.lnk$d" 2>/dev/null || true
  while IFS= read -r l; do
    [ -d "$l" ] || continue
    lt="$(cd "$l" && pwd -P)"; lp="$(cd "$(dirname "$l")" && pwd -P)"
    { printf '%s\n' "$lp"; printf '%s\n' "$stack"; } > "$f.cand$d"
    while IFS= read -r c; do
      case "$c/" in "${lt%/}/"*) echo "input-key: symlink loop at $l (from $ctx)" >&2; return 1;; esac
    done < "$f.cand$d"
    ik_loopchk "$lt" "$stack
$lt" $((d + 1)) "$f" "$ctx" || return 1
  done < "$f.lnk$d"
  return 0
)

# spec: tests/input-key-test.sh "excluded" -- ik_walk ROOT DIR REGEX NAMEPFX ERRFILE CTX: list the regular files under DIR (symlinks followed, so
#       a loop is find's error), keep those whose path relative to ROOT matches REGEX and is not an mc,
#       ModuleCache or .pcm path, and print "<sha256>  NAMEPFX<rel>". Return 1 with a reason when find
#       fails, nothing matches, or a match cannot be read.
ik_walk() (
  root=$1; dir=$2; re=$3; pfx=$4; errf=$5; ctx=$6
  # platform: GNU find -L exits nonzero on a loop ("File system loop detected") and would mask the
  #           reason, so the loop check runs first and a loop reads "symlink loop" on every platform.
  # platform: 10.9's find -L follows a directory symlink back into a directory it is already inside
  #           without an error (it lists the files once and exits 0), so cycles of any length are
  #           looked for directly, on physical paths.
  # spec: tests/run-repo-tests-cache-test.sh "no-key-said" -- a missing prefix is a glob matching
  #       nothing, said so, not find's complaint about a directory.
  if [ ! -e "$dir" ]; then echo "input-key: no file matches $ctx" >&2; return 1; fi
  if [ -d "$dir" ]; then
    phys="$(cd "$dir" && pwd -P)"
    ik_loopchk "$phys" "$phys" 0 "$errf" "$ctx" || return 1
  fi
  if ! find -L "$dir" -type f > "$errf.list" 2> "$errf"; then
    echo "input-key: cannot list $ctx: $(head -n 1 "$errf")" >&2
    return 1
  fi
  IK_ROOT="$root" IK_RE="$re" awk '
    BEGIN { re = ENVIRON["IK_RE"]; n = (ENVIRON["IK_ROOT"] == "/") ? 2 : length(ENVIRON["IK_ROOT"]) + 2 }
    { rel = substr($0, n)
      if (rel !~ re) next
      k = split(rel, seg, "/")
      for (i = 1; i <= k; i++) if (seg[i] == "mc" || seg[i] == "ModuleCache") next
      if (rel ~ /\.pcm$/) next
      print }' "$errf.list" > "$errf.sel"
  if [ ! -s "$errf.sel" ]; then
    echo "input-key: no file matches $ctx" >&2
    return 1
  fi
  while IFS= read -r p; do
    [ -r "$p" ] || { echo "input-key: unreadable input $p (from $ctx)" >&2; return 1; }
  done < "$errf.sel"
  if ! tr '\n' '\0' < "$errf.sel" | ik_xsum > "$errf.sum" 2> "$errf"; then
    echo "input-key: cannot hash $ctx: $(head -n 1 "$errf")" >&2
    return 1
  fi
  IK_ROOT="$root" IK_PFX="$pfx" awk '
    BEGIN { n = (ENVIRON["IK_ROOT"] == "/") ? 2 : length(ENVIRON["IK_ROOT"]) + 2; pfx = ENVIRON["IK_PFX"] }
    { printf "%s  %s%s\n", substr($0, 1, 64), pfx, substr($0, 67 + n - 1) }' "$errf.sum"
)

# spec: tests/input-key-test.sh "glob-star" -- ik_glob BASE GLOB NAMEPFX ERRFILE CTX: expand GLOB (relative to BASE, or to the repo root when BASE
#       is empty). Static prefix = up to the last / before the first * or ?; **/ -> (.*/)? (zero or
#       more directories, "dstar-zero"), any other ** -> .*, * -> [^/]*, ? -> [^/], other regex
#       characters escaped. A GLOB with no * or ? that names a directory matches no file, so it is
#       refused with the glob to write instead ("bare-dir").
ik_glob() (
  base=$1; glob=$2; pfx=$3; errf=$4; ctx=$5
  root=${base:-.}
  case $glob in
    *[\*\?]*) head=${glob%%[*?]*}; case $head in */*) prefix=${head%/*};; *) prefix=;; esac;;
    *) prefix=$glob
       case $root in /) dir=$root$prefix;; *) dir=$root/$prefix;; esac
       if [ -d "$dir" ]; then
         echo "input-key: ${ctx%/} is a directory; use ${ctx%/}/**" >&2
         return 1
       fi;;
  esac
  case $root in /) dir=$root$prefix;; *) dir=$root${prefix:+/$prefix};; esac
  # platform: (.*/)? is a group with ?, which BSD awk, mawk and gawk all read as ERE.
  re="$(IK_GLOB="$glob" awk '
    BEGIN { g = ENVIRON["IK_GLOB"]; out = "^"; n = length(g)
      for (i = 1; i <= n; i++) { c = substr(g, i, 1)
        if (c == "*" && substr(g, i + 1, 2) == "*/") { out = out "(.*/)?"; i += 2 }
        else if (c == "*") { if (substr(g, i + 1, 1) == "*") { out = out ".*"; i++ } else out = out "[^/]*" }
        else if (c == "?") out = out "[^/]"
        else if (index(".[]()+{}|^$\\", c)) out = out "\\" c
        else out = out c }
      print out "$" }')"
  ik_walk "$root" "$dir" "$re" "$pfx" "$errf" "$ctx"
)

ik_validvar() {
  # platform: bash 3.2 (/bin/sh on 10.9 and on macOS) matches a range in a shell pattern by the locale's
  #           collation: under en_US.UTF-8, a-z holds A to Y and A-Z holds b to z, so one case is spelled out (QUEUE 408)
  case $1 in ''|[!ABCDEFGHIJKLMNOPQRSTUVWXYZ_]*|*[!ABCDEFGHIJKLMNOPQRSTUVWXYZ0-9_]*) return 1;; esac
  return 0
}

# spec: tests/input-key-test.sh "tools", "tools-multi-word", "tools-path-space" -- ik_toolpath NAME
#       VALUE: the file a tool variable names (looked up when not a path). A VALUE of more than one
#       word ("ccache clang") or a file whose path has a space gives no key: keying one word would
#       miss the tool that word runs, so the variable must be a single path without spaces.
ik_toolpath() (
  set -f
  # platform: word splitting is intended -- it counts VALUE's words, globbing off.
  set -- "$1" $2
  [ $# -le 2 ] || { echo "input-key: $1 has more than one word; set it to a single path" >&2; return 1; }
  case $2 in */*) p=$2;; *) p="$(command -v "$2" 2>/dev/null)" || p=;; esac
  [ -n "$p" ] && [ -f "$p" ] && [ -r "$p" ] || { echo "input-key: cannot find tool $1=$2" >&2; return 1; }
  case $p in *' '*) echo "input-key: $1 is a path with a space ($p); set it to a single path without spaces" >&2; return 1;; esac
  printf '%s\n' "$p"
)

ik_lines_main() (
  decl=${1#./}; t=$2
  export LC_ALL=C
  [ -f "$decl" ] && [ -r "$decl" ] || { echo "input-key: cannot read declaring file $decl" >&2; return 1; }
  ik_tokens "$decl" > "$t.tok"
  # spec: tests/input-key-test.sh "key-no-inputs" -- a key over no declared input covers none of what
  #       the file reads, so every caller (a pass record, a fixture) would reuse a stale result.
  if [ ! -s "$t.tok" ]; then
    echo "input-key: $decl declares no inputs; add a \"# inputs: <glob>...\" line to its header" >&2
    return 1
  fi
  while IFS= read -r tok; do
    # spec: tests/input-key-test.sh "dotdot-*" -- a .. segment leaves the repo or the $VAR tree,
    #       like an absolute path; a name that merely starts with .. is fine.
    case /$tok/ in */../*) echo "input-key: $decl: .. in input $tok (inputs stay inside the repo or a \$VAR tree)" >&2; return 1;; esac
    case $tok in
      '$'*)
        rest=${tok#\$}; var=${rest%%/*}
        case $rest in */*) glob=${rest#*/};; *) glob=;; esac
        ik_validvar "$var" || { echo "input-key: $decl: bad variable in $tok (want [A-Z_][A-Z0-9_]*/rel)" >&2; return 1; }
        eval "val=\${$var-}"
        [ -n "$val" ] || { echo "input-key: $decl: \$$var is unset or empty (needed by $tok)" >&2; return 1; }
        [ -n "$glob" ] || { echo "input-key: $decl: no path after \$$var/ in $tok" >&2; return 1; }
        [ "$val" = / ] || val=${val%/}
        ik_glob "$val" "$glob" "\$$var/" "$t" "$tok" || return 1;;
      /*) echo "input-key: $decl: absolute input $tok (use \$VAR/rel)" >&2; return 1;;
      *) ik_glob "" "${tok#./}" "" "$t" "$tok" || return 1;;
    esac
  done < "$t.tok"

  ik_efile "decl:$decl" "$decl" || return 1
  lib="${INPUT_KEY_LIB:-$IK_SOURCE}"
  [ -n "$lib" ] && [ -r "$lib" ] || { echo "input-key: cannot find input-key.sh itself; set INPUT_KEY_LIB" >&2; return 1; }
  ik_efile helper:input-key "$lib" || return 1

  : > "$t.paths"
  for n in CC CXX AR NM LIPO LD OTOOL; do
    eval "v=\${$n-}"
    [ -n "$v" ] || continue
    p="$(ik_toolpath "$n" "$v")" || return 1
    printf '%s\n' "$p" >> "$t.paths"
    ik_efile "tool:$n:$p" "$p" || return 1
  done
  set -f
  for e in ${SHIPYARD_KEY_TOOLS-}; do
    [ "$e" = / ] || e=${e%/}
    if [ -d "$e" ]; then
      ik_walk "$e" "$e" '^.*$' "tool:$e/" "$t" "SHIPYARD_KEY_TOOLS $e" || return 1
    elif [ -f "$e" ] && [ -r "$e" ]; then
      ik_efile "tool:$e" "$e" || return 1
    else
      echo "input-key: cannot read SHIPYARD_KEY_TOOLS entry $e" >&2; return 1
    fi
    printf '%s\n' "$e" >> "$t.paths"
  done
  set +f

  if command -v pkgutil >/dev/null 2>&1; then
    while IFS= read -r p; do
      # platform: guarded macOS-only call -- the enclosing `command -v pkgutil` test
      pkgutil --file-info "$p" 2>/dev/null | awk '
        /^pkgid:/ { id = $0; sub(/^pkgid:[ \t]*/, "", id) }
        /^pkg-version:/ { v = $0; sub(/^pkg-version:[ \t]*/, "", v); print id, v }'
    done < "$t.paths" > "$t.pkg"
    while read -r id ver; do ik_emit "pkg:$id" "$ver" || return 1; done < "$t.pkg"
  fi

  # spec: .superpowers/QUEUE.md 271 -- an installed SDK is keyed by the SDK's own settings files, which fetch_sdk.sh's
  #       pinned bytes fix; its mavergreen.plist marker carries longboat's latest tag, which moves
  #       several times a day without the SDK changing.
  for f in "${SHIPYARD_KEY_MAVERGREEN:-/usr/local/mavergreen}"/sdk*/SDKs/*.sdk/SDKSettings.plist \
           "${SHIPYARD_KEY_MAVERGREEN:-/usr/local/mavergreen}"/sdk*/SDKs/*.sdk/SDKSettings.json \
           "${SHIPYARD_KEY_MAVERGREEN:-/usr/local/mavergreen}"/sdk*/SDKs/SDKSettings.json; do
    if [ -f "$f" ]; then ik_efile "sdk:$f" "$f" || return 1; fi
  done
  if [ -n "${SDKROOT-}" ] && [ -e "$SDKROOT/SDKSettings.plist" ]; then
    ik_efile "sdk:$SDKROOT/SDKSettings.plist" "$SDKROOT/SDKSettings.plist" || return 1
  fi

  pl=/System/Library/CoreServices/SystemVersion.plist
  if [ "$(uname -s)" = Darwin ] && [ -e "$pl" ]; then
    [ -r "$pl" ] || { echo "input-key: cannot read $pl (for host:)" >&2; return 1; }
    for k in ProductVersion ProductBuildVersion; do
      v="$(awk -v k="$k" '$0 ~ "<key>" k "</key>" { getline; gsub(/<[^>]*>/, ""); gsub(/^[ \t]+/, ""); gsub(/[ \t]+$/, ""); print; exit }' "$pl")"
      ik_emit "host:$k" "$v" || return 1
    done
  else
    if [ -e /etc/os-release ]; then ik_efile host:os-release /etc/os-release || return 1; fi
    ik_emit host:uname "$(uname -srm)" || return 1
  fi
  return 0
)

# spec: tests/input-key-test.sh -- ik_lines DECL: the unsorted key lines, or 1 with a reason on stderr. Scratch files live under one
#       mktemp name and go when it returns, even under the caller's set -e (hence ||).
ik_lines() {
  ik_t="$(mktemp "${TMPDIR:-/tmp}/input-key.XXXXXX")" || return 1
  ik_rc=0
  ik_lines_main "$1" "$ik_t" || ik_rc=$?
  rm -f "$ik_t" "$ik_t".*
  return $ik_rc
}

input_key_explain() (
  all="$(ik_lines "$1")" || return 1
  printf '%s\n' "$all" | LC_ALL=C sort -u
)

input_key() (
  lines="$(input_key_explain "$1")" || return 1
  printf '%s\n' "$lines" | ik_sum
)

# spec: tests/input-key-fixture-test.sh "cache-root-*" -- ik_cache_root: where shared fixtures
#       (<root>/fixtures/<repo>/<key>/) and pass records (<root>/passes/<repo>/<key>/<test>) live.
ik_cache_root() { printf '%s\n' "${SHIPYARD_CACHE_ROOT:-${XDG_CACHE_HOME:-$HOME/.cache}/mavergreen}"; }

# spec: tests/input-key-fixture-test.sh "repo-name-*" -- ik_repo_name: SHIPYARD_REPO_NAME, else the
#       origin URL's basename less .git, else the repo root's basename, so every worktree of one repo
#       shares its cache entries.
ik_repo_name() (
  if [ -n "${SHIPYARD_REPO_NAME-}" ]; then printf '%s\n' "$SHIPYARD_REPO_NAME"; return 0; fi
  u="$(git config --get remote.origin.url 2>/dev/null)" || u=
  if [ -z "$u" ]; then u="$(git rev-parse --show-toplevel 2>/dev/null)" || u=$(pwd); fi
  u=${u%/}; u=${u##*/}; u=${u##*:}; u=${u%.git}
  printf '%s\n' "$u"
)

# spec: tests/input-key-test.sh "pass-ci", "pass-ci-empty", "pass-no-cache" -- ik_pass_off: 0 when this run
#       neither reads nor records passes: CI set and non-empty, whatever its value, or SHIPYARD_NO_CACHE
#       set and non-empty (fixture_path reads that switch the same way, so one run never caches one
#       thing and not the other).
ik_pass_off() {
  [ -z "${CI-}" ] || return 0
  [ -z "${SHIPYARD_NO_CACHE-}" ] || return 0
  return 1
}

# spec: tests/input-key-test.sh "pass-roundtrip", "pass-bad-key", "pass-bad-test" -- ik_pass_path TEST KEY: the
#       record's path, under the cache root and the repo name, so every worktree of one repo shares its
#       passes. KEY must be one path component ([A-Za-z0-9._-], not . or ..) and TEST must have a
#       basename that is not empty, . or .. ; otherwise 1, so nothing is written outside the passes tree.
ik_pass_path() {
  case $2 in ''|*[!A-Za-z0-9._-]*|.|..) return 1;; esac
  case ${1##*/} in ''|.|..) return 1;; esac
  printf '%s/passes/%s/%s/%s\n' "$(ik_cache_root)" "$(ik_repo_name)" "$2" "${1##*/}"
}

# spec: tests/input-key-test.sh "pass-roundtrip", "pass-other-key" -- pass_recorded TEST KEY: 0 when the record
#       for TEST at KEY exists; 1 when it does not, the names are invalid, or this run is off (ik_pass_off).
pass_recorded() (
  ik_pass_off && return 1
  ik_pp="$(ik_pass_path "$1" "$2")" || return 1
  [ -f "$ik_pp" ]
)

# spec: tests/input-key-test.sh "pass-subset", "pass-depth-full" -- record_pass TEST KEY: 1 with nothing
#       created when this run is off or at subset depth (SHIPYARD_TEST_DEPTH=subset exactly; unset
#       or full is full), or when the names are invalid. Otherwise the key goes into a mktemp file beside
#       the record, in the same directory so the mv is one rename, and the mv puts it in place: a reader
#       sees the whole record or none.
# platform: 10.9's mktemp needs a template with trailing X's; a bare mktemp -d is refused.
record_pass() (
  ik_pass_off && return 1
  [ "${SHIPYARD_TEST_DEPTH-}" = subset ] && return 1
  ik_pp="$(ik_pass_path "$1" "$2")" || return 1
  ik_pd="${ik_pp%/*}"
  mkdir -p "$ik_pd" || return 1
  ik_pt="$(mktemp "$ik_pd/${ik_pp##*/}.XXXXXX")" || return 1
  if printf '%s\n' "$2" > "$ik_pt" && mv "$ik_pt" "$ik_pp"; then return 0; fi
  rm -f "$ik_pt"
  return 1
)

# spec: tests/input-key-fixture-test.sh "honesty-undeclared" -- ik_stage DECL DIR: copy the declaring
#       file and every declared repo-relative input (no tool:, pkg:, sdk:, host:, helper:, decl: or
#       $VAR names) into DIR, keeping paths, so a fixture run there can read nothing undeclared.
ik_stage() (
  decl=${1#./}; dir=$2
  all="$(ik_lines "$decl")" || return 1
  mkdir -p "$dir/$(dirname "$decl")" && cp -p "$decl" "$dir/$decl" || return 1
  printf '%s\n' "$all" | awk '{ n = substr($0, 67)
    if (n ~ /^(tool|pkg|sdk|host|helper|decl):/ || n ~ /^\$/) next
    print n }' > "$dir.names"
  while IFS= read -r n; do
    mkdir -p "$dir/$(dirname "$n")" && cp -p "$n" "$dir/$n" || return 1
  done < "$dir.names"
  rm -f "$dir.names"
)

# spec: tests/input-key-fixture-test.sh "evict-*", "orphan-*" -- ik_evict FDIR KEEP: reclaim orphaned
#       scratch first: a <key>.tmp.* older than SHIPYARD_FIXTURE_WAIT seconds (the time a waiter
#       gives a holder) whose <key>.lock is not held by a live process on this host, and a
#       <key>.tmp.brk breaker mutex over a minute old (ik_lock_break's corpse rule). A build killed
#       past its trap leaves these, and nothing else removes them. Each is first renamed into a
#       fresh <name>.dead.* directory (still *.tmp.*, so the cap counts it until it is gone), one
#       atomic step, so a build still writing there cannot publish into a half-removed tree or
#       recreate a path the removal is walking; a rename that fails removes nothing. Then remove
#       entries whose .used is older than SHIPYARD_FIXTURE_MAX_AGE_DAYS, then the oldest-used ones
#       until FDIR is under SHIPYARD_FIXTURE_CAP_KB; KEEP (the entry just published), any *.lock
#       and the scratch left standing are never evicted. Entries and scratch are read-only, so each
#       removal makes them writable first. A victim that survives its removal (another user's, on a
#       shared home) ends the loop rather than spinning.
ik_evict() (
  fdir=$1; keep=$2
  age=${SHIPYARD_FIXTURE_MAX_AGE_DAYS:-7}; cap=${SHIPYARD_FIXTURE_CAP_KB:-20971520}
  wm=$(( (${SHIPYARD_FIXTURE_WAIT:-7200} + 59) / 60 )); me="$(uname -n)"
  cd "$fdir" || return 0
  work="$(mktemp "${TMPDIR:-/tmp}/input-key-evict.XXXXXX")" || return 1
  # platform: find -mmin +N is "more than N minutes old" on BSD and GNU find (BSD rounds the age up
  #           to whole minutes first), so N is the wait rounded up and nothing younger than it goes.
  { find . -maxdepth 1 -name '*.tmp.brk' -mmin +1 -print
    find . -maxdepth 1 -name '*.tmp.*' -mmin "+$wm" -print
  } 2>/dev/null | sed 's|^\./||' > "$work" || true
  while IFS= read -r o; do
    case $o in *.tmp.brk) ;; *) if ik_held_here "${o%%.tmp.*}.lock" "$me"; then continue; fi;; esac
    d="$(mktemp -d "$o.dead.XXXXXX")" || continue
    if mv "$o" "$d/x" 2>/dev/null; then
      chmod -R u+w "$d" 2>/dev/null || true
      rm -rf "$d"
    else
      rmdir "$d" 2>/dev/null || true
    fi
  done < "$work"
  # platform: find -mtime +N means "more than N whole days old" on both BSD and GNU find.
  find . -maxdepth 2 -name .used -type f -mtime "+$age" -print 2>/dev/null | sed 's|^\./||; s|/\.used$||' > "$work" || true
  while IFS= read -r k; do
    ik_evictable "$k" "$keep" || continue
    chmod -R u+w "$k" 2>/dev/null || true
    rm -rf "$k"
  done < "$work"
  while [ "$(ik_evsize)" -gt "$cap" ]; do
    # platform: ls -t sorts by mtime on BSD and GNU alike; keys are hex, so word splitting is safe.
    ls -tr */.used 2>/dev/null | sed 's|/\.used$||' > "$work" || true
    victim=
    while IFS= read -r k; do
      if ik_evictable "$k" "$keep"; then victim=$k; break; fi
    done < "$work"
    [ -n "$victim" ] || break
    chmod -R u+w "$victim" 2>/dev/null || true
    rm -rf "$victim"
    [ ! -e "$victim" ] || break
  done
  rm -f "$work"
  return 0
)

# spec: tests/input-key-fixture-test.sh "evict-cap", "orphan-counts-to-cap" -- ik_evsize: the
#       kilobytes held by published entries, their logs and the scratch left after reclaiming
#       (builds in flight), run in the repo's fixture directory: scratch takes the same disk, and a
#       multi-GB build must make room under the cap. Counting it makes the cap evict entries still
#       in use more readily while a big build runs. Locks hold only a holder line and are not counted.
ik_evsize() {
  ik_l=
  for ik_e in *; do
    case $ik_e in \*|*.lock) continue;; esac
    ik_l="$ik_l $ik_e"
  done
  [ -n "$ik_l" ] || { echo 0; return 0; }
  # platform: word splitting is intended, and safe: entries are hex keys, .log files and
  #           <key>.tmp.<mktemp suffix> scratch. Scratch another build removes mid-count is gone,
  #           not an error.
  du -sk $ik_l 2>/dev/null | awk '{ s += $1 } END { print s + 0 }'
}

# spec: tests/input-key-fixture-test.sh "orphan-held-kept" -- ik_held_here LOCK HOST: 0 when LOCK's
#       holder is "HOST:pid" and that pid is alive, so its scratch may still be building. A holder
#       elsewhere cannot be checked and has had the whole wait, like a waiter gives it.
ik_held_here() {
  ik_hh="$(cat "$1/holder" 2>/dev/null)" || return 1
  [ "${ik_hh%:*}" = "$2" ] || return 1
  case ${ik_hh##*:} in ''|*[!0-9]*) return 1;; esac
  kill -0 "${ik_hh##*:}" 2>/dev/null
}

ik_evictable() {
  case $1 in *.lock|*.tmp.*) return 1;; esac
  [ "$1" != "$2" ] && [ -d "$1" ]
}

# spec: tests/input-key-fixture-test.sh "honesty-undeclared-relative" -- ik_fx_run SCRIPT SRC OUT SCRATCH LOG:
#       the fixture's contract: sh SCRIPT SRC OUT from SRC (so a relative read sees what an absolute
#       one does, and in honesty mode nothing undeclared), with TMPDIR at SCRATCH, output to LOG.
ik_fx_run() {
  mkdir -p "$4" || return 1
  (cd "$2" && TMPDIR="$4" sh "$1" "$2" "$3") > "$5" 2>&1
}

# spec: tests/input-key-fixture-test.sh "lost-lock" -- ik_fx_cleanup TMP LOCK MINE: the exit trap. It must
#       not change the exit status (a failing chmod on an already-removed TMP would), so it ends in
#       true, and it removes LOCK only while its holder is still MINE: a lock someone else took after
#       ours was broken is theirs. MINE empty means we died between mkdir and writing the holder.
ik_fx_cleanup() {
  if [ -n "$1" ]; then chmod -R u+w "$1" 2>/dev/null || true; rm -rf "$1"; fi
  ik_h="$(cat "$2/holder" 2>/dev/null)" || ik_h=
  if [ "$ik_h" = "$3" ]; then rm -rf "$2"; fi
  return 0
}

# spec: tests/input-key-fixture-test.sh "stale-lock", "partial-lock" -- ik_lock_stale LOCK HOLDER HOST:
#       0 when nobody can be holding LOCK: a "host:pid" holder on HOST whose pid is gone, or a holder
#       that is empty or malformed (its taker died mid-write) on a lock over a minute old.
ik_lock_stale() {
  case $2 in
    ?*:[0-9]*)
      case ${2##*:} in *[!0-9]*) ;; *)
        [ "${2%:*}" = "$3" ] && ! kill -0 "${2##*:}" 2>/dev/null
        return;;
      esac;;
  esac
  # platform: find -mmin +1 is "over a minute" on BSD and GNU find.
  [ -n "$(find "$1" -maxdepth 0 -mmin +1 2>/dev/null)" ]
}

# spec: tests/input-key-fixture-test.sh "stale-lock", "break-race" -- ik_lock_break LOCK HOLDER HOST: remove a
#       stale LOCK. Breakers take <lock>.tmp.brk one at a time and, inside it, look at the holder
#       again: a lock taken fresh since the caller read HOLDER is alive and stays. Only breakers
#       remove another's lock and a live holder only its own, so nothing replaces the lock between
#       the second look and the removal. A break mutex over a minute old is its breaker's corpse.
ik_lock_break() {
  ik_b="${1%.lock}.tmp.brk"
  if [ -d "$ik_b" ] && [ -n "$(find "$ik_b" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then rmdir "$ik_b" 2>/dev/null || true; fi
  mkdir "$ik_b" 2>/dev/null || return 1
  ik_cur="$(cat "$1/holder" 2>/dev/null)" || ik_cur=
  if [ -d "$1" ] && [ "$ik_cur" = "$2" ] && ik_lock_stale "$1" "$ik_cur" "$3"; then rm -rf "$1"; fi
  rmdir "$ik_b"
  return 0
}

# spec: tests/input-key-fixture-test.sh "lookup-hit" -- ik_fx_where NAME: set ik_fx_decl (the fixture
#       script), ik_fx_key, ik_fx_dir (the repo's fixture directory) and ik_fx_final (the entry for
#       that key), so fixture_path and fixture_lookup name one entry for one key. Return 1 with the
#       key's reason on stderr when no key can be made.
ik_fx_where() {
  ik_fx_decl=tests/fixtures/$1.fixture.sh
  ik_fx_key="$(input_key "$ik_fx_decl")" || return 1
  ik_fx_dir="$(ik_cache_root)/fixtures/$(ik_repo_name)"
  ik_fx_final=$ik_fx_dir/$ik_fx_key
}

# spec: tests/input-key-fixture-test.sh "lookup-*" -- fixture_lookup NAME: print the published entry
#       fixture_path NAME would return for the current key and return 0; else return 1, printing
#       nothing on stdout (a key that cannot be made says why on stderr). It never builds, takes no
#       lock and makes no directory, so a caller can ask whether a build exists without paying for
#       one. A hit stamps .used like fixture_path's: seeding a build from the entry is a use, and an
#       unstamped entry would age out while every new worktree is seeded from it. Off (1) in CI and
#       under SHIPYARD_NO_CACHE (ik_pass_off: nothing that run did not build is reused) and under
#       SHIPYARD_FIXTURE_HONESTY (an entry built from the whole repo proves nothing about the
#       declared inputs).
fixture_lookup() (
  ik_pass_off && return 1
  [ -z "${SHIPYARD_FIXTURE_HONESTY-}" ] || return 1
  ik_fx_where "$1" || return 1
  [ -d "$ik_fx_final" ] || return 1
  touch "$ik_fx_final/.used" 2>/dev/null || true
  printf '%s\n' "$ik_fx_final"
)

# spec: tests/input-key-fixture-test.sh -- fixture_path NAME: print the directory a build of
#       tests/fixtures/NAME.fixture.sh produced for the current input key (run from the repo root;
#       the script gets SRC = the repo root and OUT = the new directory), building it only when no
#       entry exists. Published entries are read-only, with a .used stamp each hit touches. A miss
#       takes <key>.lock (holder "<uname -n>:pid"), waits SHIPYARD_FIXTURE_WAIT seconds for another
#       holder, breaks a lock held by a dead process on this host, rechecks, builds in
#       <key>.tmp.*, and moves the output into place. A failed build returns 1 and prints the log
#       path (<key>.log beside the entries, or log in the scratch directory of the modes below).
#       SHIPYARD_FIXTURE_HONESTY=1 builds against a copy holding only the declared inputs, and
#       SHIPYARD_NO_CACHE=1 builds against the repo; both print a fresh directory and never touch
#       the cache.
# spec: tests/input-key-fixture-test.sh "no-inputs" -- a fixture with no "# inputs:" line would be
#       keyed on nothing it reads and reused stale; input_key refuses it, before anything is built.
fixture_path() (
  name=$1
  ik_fx_where "$name" || return 1
  decl=$ik_fx_decl; key=$ik_fx_key
  src="$(pwd)"
  if [ -n "${SHIPYARD_FIXTURE_HONESTY-}" ] || [ -n "${SHIPYARD_NO_CACHE-}" ]; then
    d="$(mktemp -d "${TMPDIR:-/tmp}/fixture-$name.XXXXXX")" || return 1
    script=$src/$decl
    if [ -n "${SHIPYARD_FIXTURE_HONESTY-}" ]; then
      ik_stage "$decl" "$d/src" || return 1
      src=$d/src; script=$d/src/$decl
    fi
    mkdir "$d/out" || return 1
    if ik_fx_run "$script" "$src" "$d/out" "$d/tmp" "$d/log"; then printf '%s\n' "$d/out"; return 0; fi
    printf '%s\n' "$d/log" >&2
    return 1
  fi

  fdir=$ik_fx_dir; final=$ik_fx_final; lock=$fdir/$key.lock; log=$fdir/$key.log
  if [ -d "$final" ]; then touch "$final/.used" 2>/dev/null || true; printf '%s\n' "$final"; return 0; fi
  mkdir -p "$fdir" || return 1

  wait=${SHIPYARD_FIXTURE_WAIT:-7200}; waited=0; me="$(uname -n)"
  while :; do
    if mkdir "$lock" 2>/dev/null; then break; fi
    holder="$(cat "$lock/holder" 2>/dev/null)" || holder=
    # spec: tests/input-key-fixture-test.sh "stale-lock" -- a holder on this host that is gone left the
    #       lock behind; one on another host cannot be checked, so it is waited for. A lock whose
    #       holder never got written is its taker's corpse once it is a minute old.
    if [ -d "$lock" ] && ik_lock_stale "$lock" "$holder" "$me"; then
      ik_lock_break "$lock" "$holder" "$me" && continue
    fi
    if [ "$waited" -ge "$wait" ]; then
      echo "fixture $name: $lock is held by ${holder:-an unknown process} after ${wait}s" >&2
      return 1
    fi
    sleep 1; waited=$((waited + 1))
  done
  tmp=; mine=
  # spec: tests/input-key-fixture-test.sh "fail" -- always release the lock and remove the scratch
  #       tree, a failed build or a signal included; the log is outside it.
  trap 'ik_fx_cleanup "$tmp" "$lock" "$mine"' EXIT
  trap 'exit 1' HUP INT TERM
  # spec: tests/input-key-fixture-test.sh "stale-lock" -- $$ is the parent shell inside a ( ) subshell and
  #       a $( ) would be gone when read, so the shell child reports its own PPID: this process.
  printf '%s:' "$me" > "$lock/holder"
  sh -c 'echo $PPID' >> "$lock/holder"
  mine="$(cat "$lock/holder")"

  # spec: tests/input-key-fixture-test.sh "parallel" -- whoever waited finds the winner's entry.
  if [ -d "$final" ]; then touch "$final/.used" 2>/dev/null || true; printf '%s\n' "$final"; return 0; fi
  tmp="$(mktemp -d "$fdir/$key.tmp.XXXXXX")" || return 1
  # spec: tests/input-key-fixture-test.sh "orphan-in-flight" -- the sentinel beside OUT is how this
  #       build knows its scratch is still the one it made: an evictor that could not see this holder
  #       (another host, or a build longer than SHIPYARD_FIXTURE_WAIT) may have reclaimed it, and the
  #       fixture's own mkdir -p would recreate OUT holding only what came after.
  printf '%s\n' "$mine" > "$tmp/.mine" || return 1
  mkdir "$tmp/out" || return 1
  if ! ik_fx_run "$src/$decl" "$src" "$tmp/out" "$tmp/tmp" "$log"; then
    printf '%s\n' "$log" >&2
    return 1
  fi
  rm -f "$log"
  : > "$tmp/out/.used" || return 1
  chmod -R a-w "$tmp/out"
  chmod u+w "$tmp/out" "$tmp/out/.used"
  # spec: tests/input-key-fixture-test.sh "lost-lock" -- publishing is for the lock's holder; one whose
  #       lock was taken from it takes the entry if the new holder already published it and otherwise
  #       fails, leaving its successor's lock alone.
  if [ "$(cat "$lock/holder" 2>/dev/null)" != "$mine" ] && [ ! -d "$final" ]; then
    echo "fixture $name: lost $lock while building; not publishing" >&2
    return 1
  fi
  # platform: moving a directory to another parent needs write permission on the directory itself
  #           (it rewrites ..), so the top of the entry is writable for the mv and sealed after.
  # spec: tests/input-key-fixture-test.sh "parallel" -- mv would nest OUT inside an entry already in
  #       place, so an existing entry is a hit and ours is discarded.
  if [ -d "$final" ]; then touch "$final/.used" 2>/dev/null || true; printf '%s\n' "$final"; return 0; fi
  if [ "$(cat "$tmp/.mine" 2>/dev/null)" != "$mine" ]; then
    echo "fixture $name: $tmp was reclaimed while building (by an evictor that could not see" \
      "this build); not publishing" >&2
    return 1
  fi
  # spec: tests/input-key-fixture-test.sh "orphan-in-flight" -- a reclaim between the look above and
  #       this mv renames the scratch away first, so the mv finds no OUT and fails; it never moves a
  #       half-removed tree.
  if ! mv "$tmp/out" "$final" 2>/dev/null; then
    echo "fixture $name: $tmp was reclaimed while publishing; not publishing" >&2
    return 1
  fi
  chmod a-w "$final"
  chmod -R u+w "$tmp" 2>/dev/null || true
  rm -rf "$tmp"
  ik_evict "$fdir" "$key" || true
  printf '%s\n' "$final"
)
