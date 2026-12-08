# platform: host-agnostic
#   usage: . scripts/lib/input-key.sh; input_key DECL; input_key_explain DECL
#          DECL is a repo-relative file whose leading comment block holds "# inputs: <glob>..."
#          lines (whitespace-separated; a space inside a name is written \  or the token is
#          "double-quoted"; $VAR/rel names a tree under an environment directory). input_key prints
#          the 64-hex SHA-256 over the sorted "<sha256>  <name>" lines of every matched file plus the
#          declaring file, this library, the tools (CC CXX AR NM LIPO LD OTOOL, SHIPYARD_KEY_TOOLS),
#          their macOS package receipts, the SDK and the host; input_key_explain prints those lines.
#          Both run from the repo root. Return 1, naming the reason on stderr, when no key can be
#          made: an unreadable input, a glob matching no file, an unset or malformed VAR, a symlink
#          loop. INPUT_KEY_LIB names this file for the helper:input-key line when the shell cannot
#          (dash; bash finds it through BASH_SOURCE). Definitions only, like vercmp.sh.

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

# spec: tests/input-key-test.sh "multi-line" -- ik_tokens FILE: the whitespace-split words of every "# inputs:" line in the header (the comment
#       block before the first non-comment line; a #! first line is allowed), one per line.
ik_tokens() {
  awk '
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
    }
    { exit }' "$1"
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
#       is empty). Static prefix = up to the last / before the first * or ?; ** -> .*, * -> [^/]*,
#       ? -> [^/], other regex characters escaped.
ik_glob() (
  base=$1; glob=$2; pfx=$3; errf=$4; ctx=$5
  case $glob in
    *[\*\?]*) head=${glob%%[*?]*}; case $head in */*) prefix=${head%/*};; *) prefix=;; esac;;
    *) prefix=$glob;;
  esac
  root=${base:-.}
  case $root in /) dir=$root$prefix;; *) dir=$root${prefix:+/$prefix};; esac
  re="$(IK_GLOB="$glob" awk '
    BEGIN { g = ENVIRON["IK_GLOB"]; out = "^"; n = length(g)
      for (i = 1; i <= n; i++) { c = substr(g, i, 1)
        if (c == "*") { if (substr(g, i + 1, 1) == "*") { out = out ".*"; i++ } else out = out "[^/]*" }
        else if (c == "?") out = out "[^/]"
        else if (index(".[]()+{}|^$\\", c)) out = out "\\" c
        else out = out c }
      print out "$" }')"
  ik_walk "$root" "$dir" "$re" "$pfx" "$errf" "$ctx"
)

ik_validvar() {
  case $1 in ''|[!A-Z_]*|*[!A-Z0-9_]*) return 1;; esac
  return 0
}

# spec: tests/input-key-test.sh "tools" -- ik_toolpath NAME VALUE: the file a tool variable names (first word; looked up when not a path).
ik_toolpath() {
  set -f
  set -- "$1" $2
  case $2 in */*) p=$2;; *) p="$(command -v "$2" 2>/dev/null)" || p=;; esac
  [ -n "$p" ] && [ -f "$p" ] && [ -r "$p" ] || { echo "input-key: cannot find tool $1=$2" >&2; return 1; }
  printf '%s\n' "$p"
}

ik_lines_main() (
  decl=${1#./}; t=$2
  export LC_ALL=C
  [ -f "$decl" ] && [ -r "$decl" ] || { echo "input-key: cannot read declaring file $decl" >&2; return 1; }
  ik_tokens "$decl" > "$t.tok"
  while IFS= read -r tok; do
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
      pkgutil --file-info "$p" 2>/dev/null | awk '
        /^pkgid:/ { id = $0; sub(/^pkgid:[ \t]*/, "", id) }
        /^pkg-version:/ { v = $0; sub(/^pkg-version:[ \t]*/, "", v); print id, v }'
    done < "$t.paths" > "$t.pkg"
    while read -r id ver; do ik_emit "pkg:$id" "$ver" || return 1; done < "$t.pkg"
  fi

  for f in /usr/local/mavergreen/sdk*/mavergreen.plist; do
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
