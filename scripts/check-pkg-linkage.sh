#!/bin/sh
# platform: host-agnostic -- Mach-O is read with the pinned clang22's llvm tools
#   usage: check-pkg-linkage.sh --plist PLIST [--repo DIR] [--line LINE] [--bundled-list FILE] [--defer-unused] PART...
#          Judges the Mach-O linkage of a pkg's payload. Each PART is LOC=DIR, an expanded payload
#          component DIR whose paths install under LOC ("" or relative, e.g. "=/x/root" or
#          "Library/Application Support/Mavergreen=/x/root2"); every path below is the installed one.
#          PLIST is the pkg's mavergreen.plist: its product is this product's short name, and its
#          requires (scripts/lib/requires.sh, read with fetch_stevedore.sh's stevedore) the declared
#          requires. A load (load, weak, reexport, upward or lazy) must resolve, following payload
#          symlinks, to a payload file, to a path under /usr/local/mavergreen/REQ/ for a declared
#          require REQ, or to /usr/lib or /System. A plain hypervisor requirement also permits
#          the exact absolute install name of its Versions/A framework binary for host loads.
#          @loader_path is the loading file's directory;
#          @executable_path each payload executable whose loading chain reaches the file, else the
#          executables of its nearest enclosing bundle's Contents/MacOS, else nothing; @rpath/NAME is
#          tried under every rpath of the file and of each payload Mach-O that loads it, transitively,
#          and, when nothing in the payload loads the file, resolves when a payload dylib has the
#          install name @rpath/NAME. An x86_64 rpath of @loader_path or @executable_path alone, with no
#          slash after it, resolves nothing: 10.9's dyld ignores it. A dylib or id path reads "-H." for "-<16 hex>." as
#          scripts/lib/mach-interface.sh prints it, matching the payload file it stands for. An rpath
#          must lead to a payload directory or under a declared require's prefix: one leading under
#          /usr/local/mavergreen/X/ for an X neither the product nor a require, one leading nowhere,
#          and one a slice repeats are findings. A direct /Applications/NAME.app/Contents/Resources/REQ
#          link to /usr/local/mavergreen/REQ for a declared require permits paths into that require
#          without .. or another link. Otherwise a payload symlink outside /usr/local/mavergreen whose
#          target is absolute or climbs with .. resolves a load or rpath only when DIR's (default .)
#          INGREDIENTS.md, read by deviations.sh, declares "- macho-upstream-path:<its path>:
#          <reason>"; a declared path the payload has no such symlink for, or whose target the
#          payload lacks, is a finding once a load or rpath reaches it, and one nothing reaches is a
#          finding unless --defer-unused, which names each one used on stdout instead,
#          "macho-upstream-path used: <path>". An absolute load or rpath at or under a path that
#          scripts/upstream-paths (or $MAVERGREEN_UPSTREAM_PATHS), "<short> <path>" per line,
#          registers to a declared require resolves; one registered to a product the pkg does not
#          require is a finding naming that product. The paths it registers to the product itself
#          must be exactly its macho-upstream-path declarations, either side alone a finding, and
#          each registered declaration counts as used. Target slices, Mach-O at the paths a cross
#          toolchain ships for its target (the pattern list below), form a payload of their own: a host
#          Mach-O loading one is no part of its loading chain, and its @rpath siblings are target
#          slices. With --line cross they are link-only: an rpath leading under the prefix of any
#          product scripts/product-names registers is fine, an @rpath/NAME load resolves when a
#          target slice provides NAME or the slice's own rpath leads under such a prefix, and an
#          absolute load must be /usr/lib, /System or under such a prefix. A Mach-O whose bytes are
#          a file of the pinned Sparkle.framework (fetch_sparkle_framework.sh) is not judged. An
#          --bundled-list FILE, the packaging/<product>.standalone-bundled an archive-first pkg was
#          derived with (stage_pkg_from_archive.sh's BUNDLED_LIST, "SHORT PATH" lines), excuses an rpath
#          every expansion of which leads to /usr/local/mavergreen/<product>/PATH, or under it, for a
#          line whose SHORT is a plain declared require (requires, not requires-on-host): the archive bundles SHORT there, the pkg installs it as that require, and
#          the image's next rpath finds it (the pkg and the archive ship the same bytes). Such an rpath
#          when SHORT is not a declared require is a finding; any other rpath is judged as without it.
#          install name, rpath or load at or under /home/runner, /Users/runner, /private/var/folders,
#          /var/folders, /tmp, /private/tmp or /var/tmp is a finding no declaration excuses, saying
#          "build-machine path". Findings go to stderr, one per line, "check-pkg-linkage: <installed
#          path> (<arch>[,<arch>...]|-): <finding>". Each reader is chosen on its own
#          (lib/mach-readers.sh): NM, OTOOL, LIPO, and AR when it is an llvm-ar, when set; else the llvm-
#          tool beside one set; else an installed clang22's or clang22-cross's (SHIPYARD_MG_PREFIX); else
#          the pinned clang22's, fetched once by fetch_clang22.sh, and only when a Mach-O needs it.
#          Exit 0 with no findings, 1 with any, 2 on a usage error, a PLIST, DIR or registry that
#          cannot be read, a deviation deviations.sh refuses, no pinned Sparkle to compare with, or a
#          Mach-O that cannot be read, whose last line names the file and the reader's own complaint;
#          a file with the fat magic that lipo -info cannot read is not Mach-O, as macho-slices.sh has it.
# spec: tests/check-pkg-linkage-test.sh
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
usage='usage: check-pkg-linkage.sh --plist PLIST [--repo DIR] [--line LINE] [--bundled-list FILE] [--defer-unused] PART...'
plist=""; repo=.; defer=no; line=""; bundled=""
while [ $# -gt 0 ]; do
  case "$1" in
    --defer-unused) defer=yes; shift ;;
    --plist) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; plist="$2"; shift 2 ;;
    --repo) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; repo="$2"; shift 2 ;;
    --line) [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }; line="$2"; shift 2 ;;
    --bundled-list) [ -n "${2:-}" ] || { echo "$usage" >&2; exit 2; }; bundled="$2"; shift 2 ;;
    --) shift; break ;;
    -*) echo "$usage" >&2; exit 2 ;;
    *) break ;;
  esac
done
[ -n "$plist" ] && [ $# -ge 1 ] || { echo "$usage" >&2; exit 2; }
[ -f "$plist" ] || { echo "check-pkg-linkage: no mavergreen.plist at $plist" >&2; exit 2; }
[ -d "$repo" ] || { echo "check-pkg-linkage: --repo $repo is not a directory" >&2; exit 2; }
[ -z "$bundled" ] || [ -f "$bundled" ] || { echo "check-pkg-linkage: no bundled list at $bundled" >&2; exit 2; }
for p in "$@"; do
  case "$p" in *=*) ;; *) echo "$usage" >&2; exit 2 ;; esac
  [ -d "${p#*=}" ] || { echo "check-pkg-linkage: ${p#*=} is not a directory" >&2; exit 2; }
done

t="$(mktemp -d "${TMPDIR:-/tmp}/check-pkg-linkage.XXXXXX")"
trap 'rm -rf "$t"' EXIT
. "$SELF/lib/requires.sh"
STEVEDORE="$(sh "$SELF/fetch_stevedore.sh")" || { echo "check-pkg-linkage: no stevedore to read $plist with" >&2; exit 2; }
own="$("$STEVEDORE" plist get "$plist" product 2> "$t/err")" || { echo "check-pkg-linkage: $plist names no product: $(head -1 "$t/err")" >&2; exit 2; }
mavergreen_requires "$STEVEDORE" "$plist" "$t/err" all > "$t/requires" \
  || { echo "check-pkg-linkage: $own$(cat "$t/err")" >&2; exit 2; }
reqs="$(sed 's/>=.*//' "$t/requires" | tr '\n' ' ' | sed 's/ $//')"
# spec: tests/check-pkg-linkage-test.sh "requires-on-host does not excuse" -- the bundled excuse takes plain
#       requires only, as conformance's bundled fact does: an arch-scoped require holds on one host only.
mavergreen_requires "$STEVEDORE" "$plist" "$t/err" > "$t/plain-requires" \
  || { echo "check-pkg-linkage: $own$(cat "$t/err")" >&2; exit 2; }
preqs="$(sed 's/>=.*//' "$t/plain-requires" | tr '\n' ' ' | sed 's/ $//')"
: > "$t/bundled"
if [ -n "$bundled" ]; then
  . "$SELF/lib/standalone-tree.sh"
  while read -r _bs _bp || [ -n "$_bs" ]; do
    [ -n "$_bs" ] || continue
    # spec: tests/sh-pattern-ranges-test.sh -- a shell pattern's letters are spelled out, never a range (QUEUE 408)
    case "$_bs" in -*|*[!abcdefghijklmnopqrstuvwxyz0-9-]*) echo "check-pkg-linkage: $bundled: '$_bs' is not a short name" >&2; exit 2 ;; esac
    shipyard_bundled_path "$_bp" || { echo "check-pkg-linkage: $bundled: '$_bs $_bp' is not 'SHORT PATH'" >&2; exit 2; }
    printf '%s\t/usr/local/mavergreen/%s/%s\n' "$_bs" "$own" "${_bp%/}" >> "$t/bundled"
  done < "$bundled"
fi
_devs="$(sh "$SELF/deviations.sh" "$repo")" || { echo "check-pkg-linkage: $repo/INGREDIENTS.md declares an entry deviations.sh refuses" >&2; exit 2; }
printf '%s\n' "$_devs" | awk '$1 == "macho-upstream-path" { print $2 }' > "$t/decls"
upaths="${MAVERGREEN_UPSTREAM_PATHS:-$SELF/upstream-paths}"
[ -f "$upaths" ] && [ -r "$upaths" ] || { echo "check-pkg-linkage: cannot read the upstream-paths registry $upaths" >&2; exit 2; }
sed -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' "$upaths" > "$t/upaths" || { echo "check-pkg-linkage: cannot read the upstream-paths registry $upaths" >&2; exit 2; }
unreadable() {
  sed 's/^/  /' "$t/err" >&2
  _why="$(shipyard_mach_why "$t/err")"
  echo "check-pkg-linkage: $1${_why:+: $_why}" >&2
  exit 2
}

TAB="$(printf '\t')"
: > "$t/entries"; : > "$t/files"
for p in "$@"; do
  loc="${p%%=*}"; dir="${p#*=}"
  while :; do case "$loc" in /*) loc="${loc#/}" ;; */) loc="${loc%/}" ;; *) break ;; esac; done
  base="${loc:+/$loc}"
  printf '%s\n' "$loc" | awk -F/ -v OFS="$TAB" '{ s = ""; for (i = 1; i <= NF; i++) if ($i != "") { s = s "/" $i; print "d", s } }' >> "$t/entries"
  (cd "$dir" && find . -type d) > "$t/dlist" || exit 1
  awk -v b="$base" -v OFS="$TAB" '{ p = b substr($0, 2); print "d", (p == "" ? "/" : p) }' "$t/dlist" >> "$t/entries"
  (cd "$dir" && find . -type f) > "$t/flist" || exit 1
  awk -v b="$base" -v OFS="$TAB" '{ print "f", b substr($0, 2) }' "$t/flist" >> "$t/entries"
  while IFS= read -r f; do printf '%s\t%s\n' "$dir${f#.}" "$base${f#.}"; done < "$t/flist" >> "$t/files"
  (cd "$dir" && find . -type l) > "$t/links" || exit 1
  while IFS= read -r l; do
    printf 'l\t%s%s\t%s\n' "$base" "${l#.}" "$(readlink "$dir/$l")" >> "$t/entries"
  done < "$t/links"
done
printf 'd\t/\n' >> "$t/entries"

. "$SELF/lib/mach-nm.sh"
. "$SELF/lib/mach-interface.sh"
. "$SELF/lib/mach-readers.sh"
: > "$t/machos"
while IFS="$TAB" read -r disk inst; do
  case "$(shipyard_mach_kind "$disk")" in thin|fat) printf '%s\t%s\n' "$disk" "$inst" >> "$t/machos" ;; esac
done < "$t/files"
shipyard_mach_readers_resolve
if [ -n "${LIPO:-}" ] && [ -s "$t/machos" ]; then
  : > "$t/machos.read"
  while IFS="$TAB" read -r disk inst; do
    [ "$(shipyard_mach_kind "$disk")" != fat ] || "$LIPO" -info "$disk" > /dev/null 2>&1 || continue
    printf '%s\t%s\n' "$disk" "$inst" >> "$t/machos.read"
  done < "$t/machos"
  mv "$t/machos.read" "$t/machos"
fi
if [ -s "$t/machos" ] && [ -n "$SHIPYARD_MACH_UNRESOLVED" ]; then
  shipyard_mach_readers_fetch "$SELF" "$t/err" \
    || unreadable "no Mach-O reader for $SHIPYARD_MACH_UNRESOLVED: none set or beside one set, no installed clang22, and fetch_clang22.sh could not fetch the pinned one"
fi

: > "$t/pinned-sha"
if cut -f2 "$t/machos" | grep -q '/Sparkle\.framework/'; then
  fw="$(sh "$SELF/fetch_sparkle_framework.sh" 2> "$t/err")" || unreadable "no pinned Sparkle.framework to compare the payload's with"
  (cd "$fw" && find . -type f) | while IFS= read -r f; do shasum -a 256 "$fw/$f" | awk '{ print $1 }'; done > "$t/pinned-sha"
fi

: > "$t/facts"
while IFS="$TAB" read -r disk inst; do
  if [ -s "$t/pinned-sha" ] && grep -qx "$(shasum -a 256 "$disk" | awk '{ print $1 }')" "$t/pinned-sha"; then
    printf '%s\t-\tpinned\n' "$inst" >> "$t/facts"
  fi
  rc=0; shipyard_mach_interface "$disk" > "$t/mi" 2> "$t/err" || rc=$?
  case "$rc" in
    0) ;;
    1) continue ;;
    *)
      lp="${LIPO:-${SHIPYARD_MG_PREFIX:-/usr/local/mavergreen}/clang22/bin/llvm-lipo}"
      [ "$(shipyard_mach_kind "$disk")" != fat ] || "$lp" -info "$disk" > /dev/null 2>&1 || continue
      unreadable "cannot read the Mach-O $inst" ;;
  esac
  awk -v p="$inst" -v OFS="$TAB" '
    { a = $1; k = $2; v = $0 }
    !(a in s) { s[a] = 1; print p, a, "slice" }
    k == "id" { sub(/^[^ ]+ [^ ]+ /, "", v); print p, a, "id", "", "", v }
    k == "rpath" { sub(/^[^ ]+ [^ ]+ [^ ]+ /, "", v); print p, a, "rpath", $3, "", v }
    k == "dylib" { sub(/^[^ ]+ [^ ]+ [^ ]+ [^ ]+ /, "", v); print p, a, "dylib", $3, $4, v }
    k == "export" && !(a in e) { e[a] = 1; print p, a, "export" }' "$t/mi" >> "$t/facts"
done < "$t/machos"

: > "$t/registered"
if [ "$line" = cross ]; then
  . "$SELF/registry-lookup.sh"
  awk -F "$TAB" '$3 == "rpath" || $3 == "dylib" { v = $6; while (match(v, /mavergreen\/[a-z0-9][a-z0-9-]*/)) { print substr(v, RSTART + 11, RLENGTH - 11); v = substr(v, RSTART + RLENGTH) } }' "$t/facts" \
    | LC_ALL=C sort -u > "$t/candidates"
  while IFS= read -r x; do
    rc=0; registry_lookup repo "$x" || rc=$?
    case "$rc" in
      0) printf '%s\n' "$x" >> "$t/registered" ;;
      1) ;;
      *) echo "check-pkg-linkage: cannot look up $x in shipyard's registry: $REG_WHY" >&2; exit 2 ;;
    esac
  done < "$t/candidates"
fi

# platform: target slices, judged as a payload of their own: swift's lib/swift*/macosx/, clang's lib/clang/<version>/lib/darwin/, a target sysroot or SDK.
target_re='/lib/swift[^/]*/macosx/|/lib/clang/[^/]+/lib/darwin/|/sysroot/|[.]sdk/'

awk -F "$TAB" -v reqs="$reqs" -v preqs="$preqs" -v own="$own" -v defer="$defer" -v line="$line" -v target_re="$target_re" \
    -v fdecls="$t/decls" -v fentries="$t/entries" -v freg="$t/registered" -v fup="$t/upaths" -v fbundled="$t/bundled" '
  function isbuild(p,   i) { for (i = 1; i <= nb; i++) if (p == bm[i] || index(p, bm[i] "/") == 1) return 1; return 0 }
  function dirn(p) { sub(/\/[^\/]*$/, "", p); return p == "" ? "/" : p }
  function up(p) { sub(/\/[^\/]*$/, "", p); return p }
  function grp(p) { return (p ~ target_re) ? "t" : "h" }
  function linkonly(k) { return line == "cross" && grp(npath[k]) == "t" }
  function mgprod(p,   r) { if (index(p, "/usr/local/mavergreen/") != 1) return ""; r = substr(p, 23); sub(/\/.*/, "", r); return r }
  function norm(p,   n, c, i, m, s, st) {
    n = split(p, c, "/"); m = 0
    for (i = 1; i <= n; i++) { if (c[i] == "" || c[i] == ".") continue; if (c[i] == "..") { if (m > 0) m--; continue } st[++m] = c[i] }
    s = ""; for (i = 1; i <= m; i++) s = s "/" st[i]
    return s == "" ? "/" : s
  }
  function apprequire(link, dest,   req) {
    if (link !~ /^\/Applications\/[^\/]+[.]app\/Contents\/Resources\/[^\/]+$/) return 0
    req = link; sub(/^.*\//, "", req)
    return (req in isreq) && tgt[link] == "/usr/local/mavergreen/" req && mgprod(dest) == req
  }
  function canon(p,   hops, n, c, i, j, cur, nxt, tg, rest, again, direct) {
    direct = p !~ /(^|\/)\.\.(\/|$)/
    VIA = ""; CW = ""; hops = 0
    while (1) {
      n = split(p, c, "/"); cur = ""; again = 0
      for (i = 1; i <= n; i++) {
        if (c[i] == "" || c[i] == ".") continue
        if (c[i] == "..") { if (cur == "" && hops > 0) { CW = "a payload symlink that climbs above /"; return "" } cur = up(cur); continue }
        nxt = cur "/" c[i]
        if ((nxt in typ) && typ[nxt] == "l") {
          if (++hops > 40) { CW = "a payload symlink loop"; return "" }
          tg = tgt[nxt]
          if (index(nxt, "/usr/local/mavergreen/") != 1 && (tg ~ /^\// || tg ~ /(^|\/)\.\.(\/|$)/)) VIA = VIA "\n" nxt
          rest = ""; for (j = i + 1; j <= n; j++) rest = rest "/" c[j]
          p = (tg ~ /^\//) ? tg rest : cur "/" tg rest
          again = 1; break
        }
        cur = nxt
      }
      if (!again) {
        if (direct && hops == 1 && apprequire(substr(VIA, 2), cur)) VIA = ""
        return cur == "" ? "/" : cur
      }
    }
  }
  function viaok(   n, v, i) {
    n = split(VIA, v, "\n"); BADVIA = ""
    for (i = 2; i <= n; i++) { if (v[i] in isdecl) used[v[i]] = 1; else if (BADVIA == "") BADVIA = v[i] }
    return BADVIA == ""
  }
  function markused(n,   i) { for (i = 1; i <= nd; i++) if (n == dc[i] || index(n, dc[i] "/") == 1) used[dc[i]] = 1 }
  function reqpub(n,   i) { for (i = 1; i <= nrqp; i++) if (n == rqp[i] || index(n, rqp[i] "/") == 1) return 1; return 0 }
  function othpub(n,   i) { for (i = 1; i <= nop; i++) if (n == opp[i] || index(n, opp[i] "/") == 1) return ops[i]; return "" }
  function prefixok(x, k) { return x != "" && ((x in isreq) || (linkonly(k) && (x in isreg))) }
  function outok(c, k) { return c ~ /^\/(usr\/lib|System)\// || reqpub(c) || prefixok(mgprod(c), k) }
  function tryp(P, k,   n, x, c) {
    n = norm(P); markused(n); RESOLVED = ""
    if (isbuild(n)) { WHY = "it leads to " n ", a build-machine path"; return 0 }
    if (n ~ /^\/(usr\/lib|System)\//) return 1
    if (reqpub(n)) return 1
    x = mgprod(n)
    if (prefixok(x, k)) return 1
    c = canon(P)
    if (c != "" && (c in typ) && typ[c] == "f") {
      if (!viaok()) { WHY = "it resolves only through the payload symlink " BADVIA ", which INGREDIENTS.md does not declare as macho-upstream-path:" BADVIA; return 0 }
      RESOLVED = c; return 1
    }
    if (c != "" && outok(c, k)) {
      if (!viaok()) { WHY = "it resolves only through the payload symlink " BADVIA ", which INGREDIENTS.md does not declare as macho-upstream-path:" BADVIA; return 0 }
      markused(c); return 1
    }
    if (c == "" && CW != "") { WHY = "it leads through " CW; return 0 }
    if (x != "" && x != own) WHY = "it leads into /usr/local/mavergreen/" x "/, " (linkonly(k) ? "a product shipyard does not register" : "a product neither this one (" own ") nor a declared require")
    else if (othpub(n) != "") WHY = "it leads to " n ", registered to " othpub(n) ", which this pkg does not require"
    else WHY = "it leads to " n ", which the payload does not have"
    return 0
  }
  function chain(k, out,   n, h, q, m, p, vis) {
    n = 1; out[1] = k; vis[k] = 1
    for (h = 1; h <= n; h++) { q = out[h]; for (m = 1; m <= npar[q]; m++) { p = par[q, m]; if (!(p in vis)) { vis[p] = 1; out[++n] = p } } }
    return n
  }
  function isexe(k) { return !(k in id) && !(k in hasexp) }
  function exes(k, out,   ch, nc, i, n, d, b, j) {
    n = 0; nc = chain(k, ch)
    for (i = 1; i <= nc; i++) if (isexe(ch[i])) out[++n] = npath[ch[i]]
    if (n > 0) return n
    d = dirn(npath[k])
    while (d != "/" && d != "") {
      if (d in nbx) { for (j = 1; j <= nbx[d]; j++) if (bxa[d, j] == narch[k]) out[++n] = bx[d, j]; if (n > 0) return n }
      d = up(d)
    }
    return 0
  }
  function expand(c, r, out,   ex, n, i) {
    if (r ~ /^@loader_path(\/|$)/) { out[1] = dirn(npath[c]) "/" substr(r, 13); return 1 }
    if (r ~ /^@executable_path(\/|$)/) { n = exes(c, ex); for (i = 1; i <= n; i++) out[i] = dirn(ex[i]) "/" substr(r, 17); return n }
    if (r ~ /^\//) { out[1] = r; return 1 }
    return 0
  }
  function sibling(k, v, name,   m, g) {
    g = grp(npath[k])
    for (m = 1; m <= nn; m++) if ((nodes[m] in id) && id[nodes[m]] == v && grp(npath[nodes[m]]) == g) { RESOLVED = npath[nodes[m]]; return 1 }
    if (linkonly(k)) for (m = 1; m <= nn; m++) if (grp(npath[nodes[m]]) == g && substr(npath[nodes[m]], length(npath[nodes[m]]) - length(name)) == "/" name) { RESOLVED = npath[nodes[m]]; return 1 }
    return 0
  }
  function resolve(k, v,   F, name, bare, own_bare, ch, nc, i, j, xp, ne, e, ex) {
    F = npath[k]; RESOLVED = ""; WHY = ""
    if (v ~ /^\//) {
      if (linkonly(k)) {
        markused(norm(v))
        if (isbuild(norm(v))) { WHY = "it is a build-machine path"; return 0 }
        if (norm(v) ~ /^\/(usr\/lib|System)\// || prefixok(mgprod(norm(v)), k) || reqpub(norm(v))) return 1
        WHY = "a link-only target slice loads only /usr/lib, /System or a registered product'"'"'s prefix"; return 0
      }
      if (("hypervisor" in ispreq) && v == "/Library/Frameworks/Hypervisor.framework/Versions/A/Hypervisor") return 1
      return tryp(v, k)
    }
    if (v ~ /^@loader_path(\/|$)/) return tryp(dirn(F) "/" substr(v, 13), k)
    if (v ~ /^@executable_path(\/|$)/) {
      ne = exes(k, ex)
      if (ne == 0) { WHY = "no executable loads it, directly or through others, and no enclosing bundle has one"; return 0 }
      for (i = 1; i <= ne; i++) if (!tryp(dirn(ex[i]) "/" substr(v, 17), k)) { WHY = WHY ", from " ex[i]; return 0 }
      return 1
    }
    if (v ~ /^@rpath\//) {
      name = substr(v, 8); bare = ""
      nc = linkonly(k) ? 1 : chain(k, ch)
      ch[1] = k
      for (i = 1; i <= nc; i++) for (j = 1; j <= nrp[ch[i]]; j++) {
        if (narch[ch[i]] ~ /^x86_64/ && rp[ch[i], j] ~ /^@(loader|executable)_path$/) { bare = rp[ch[i], j]; continue }
        ne = expand(ch[i], rp[ch[i], j], xp)
        for (e = 1; e <= ne; e++) if (tryp(xp[e] "/" name, k)) return 1
      }
      own_bare = 0
      for (j = 1; j <= nrp[k]; j++) if (narch[k] ~ /^x86_64/ && rp[k, j] == "@loader_path" && tryp(dirn(F) "/" name, k)) own_bare = 1
      if (!own_bare && (linkonly(k) || (npar[k] == 0 && !isexe(k))) && sibling(k, v, name)) return 1
      RESOLVED = ""
      WHY = "no rpath of this file" (linkonly(k) ? "" : " or of the files loading it") " leads to " name
      if (linkonly(k)) WHY = WHY ", and no target slice provides it"
      else if (npar[k] == 0 && !isexe(k)) WHY = WHY ", and no file in the payload has the install name " v
      if (bare != "") WHY = WHY "; 10.9'"'"'s dyld ignores a bare " bare " rpath; write " bare "/"
      return 0
    }
    WHY = "it is neither absolute nor @rpath, @loader_path or @executable_path"; return 0
  }
  function report(k, msg) { print "F" FS npath[k] FS narch[k] FS msg }
  BEGIN {
    nb = split("/home/runner /Users/runner /private/var/folders /var/folders /tmp /private/tmp /var/tmp", bm, " ")
    n = split(reqs, rq, " "); for (i = 1; i <= n; i++) isreq[rq[i]] = 1
    n = split(preqs, rq, " "); for (i = 1; i <= n; i++) ispreq[rq[i]] = 1
    while ((getline l < fbundled) > 0) { split(l, bf, "\t"); bsh[++nbun] = bf[1]; bpa[nbun] = bf[2] }
    while ((getline l < fdecls) > 0) if (l != "") { dc[++nd] = l; isdecl[l] = 1 }
    while ((getline l < freg) > 0) if (l != "") isreg[l] = 1
    while ((getline l < fup) > 0) {
      if (split(l, u, " ") != 2) continue
      if (u[1] == own) ownreg[u[2]] = 1
      else if (u[1] in isreq) rqp[++nrqp] = u[2]
      else { opp[++nop] = u[2]; ops[nop] = u[1] }
    }
    h = ""; for (i = 0; i < 16; i++) h = h "[0-9a-f]"
    while ((getline l < fentries) > 0) {
      split(l, cf, "\t"); typ[cf[2]] = cf[1]; if (cf[1] == "l") tgt[cf[2]] = cf[3]
      if (cf[1] != "d" && match(cf[2], "-" h "[.][^/]*$")) { al[cf[2]] = substr(cf[2], 1, RSTART - 1) "-H." substr(cf[2], RSTART + 18) }
    }
    for (p in al) if (!(al[p] in typ)) { typ[al[p]] = "l"; b = p; sub(/.*\//, "", b); tgt[al[p]] = b }
  }
  $3 == "pinned" { pinned[$1] = 1; next }
  {
    k = $1 SUBSEP $2
    if (!(k in isnode)) { isnode[k] = 1; nodes[++nn] = k; npath[k] = $1; narch[k] = $2; nrp[k] = 0; nld[k] = 0; npar[k] = 0 }
    if ($3 == "id") id[k] = $6
    else if ($3 == "export") hasexp[k] = 1
    else if ($3 == "rpath") rp[k, ++nrp[k]] = $6
    else if ($3 == "dylib") ld[k, ++nld[k]] = $6
  }
  END {
    for (i = 1; i <= nn; i++) {
      k = nodes[i]
      if (isexe(k) && match(npath[k], /\/Contents\/MacOS\/[^\/]+$/)) { d = substr(npath[k], 1, RSTART - 1); bx[d, ++nbx[d]] = npath[k]; bxa[d, nbx[d]] = narch[k] }
    }
    changed = 1
    while (changed) {
      changed = 0
      for (i = 1; i <= nn; i++) {
        k = nodes[i]
        for (j = 1; j <= nld[k]; j++) {
          if ((k, j) in done) continue
          if (!resolve(k, ld[k, j])) continue
          done[k, j] = 1
          if (RESOLVED == "") continue
          tk = RESOLVED SUBSEP narch[k]
          if ((tk in isnode) && grp(RESOLVED) == grp(npath[k]) && !((tk, k) in edge)) { edge[tk, k] = 1; par[tk, ++npar[tk]] = k; changed = 1 }
        }
      }
    }
    for (i = 1; i <= nn; i++) {
      k = nodes[i]
      if (npath[k] in pinned) continue
      if ((k in id) && isbuild(id[k])) report(k, "install name " id[k] " is a build-machine path")
      for (j = 1; j <= nld[k]; j++) {
        v = ld[k, j]
        if (isbuild(v)) { report(k, "load " v " is a build-machine path"); continue }
        if (!resolve(k, v)) report(k, "load " v " does not resolve: " WHY)
      }
      split("", seen)
      for (j = 1; j <= nrp[k]; j++) {
        r = rp[k, j]
        if (isbuild(r)) { report(k, "rpath " r " is a build-machine path"); continue }
        if (r in seen) { report(k, "rpath " r " appears more than once"); continue }
        seen[r] = 1
        split("", xp)
        ne = expand(k, r, xp)
        if (ne == 0) { report(k, "rpath " r " is dead: " (r ~ /^@executable_path/ ? "no executable loads this file, directly or through others, and no enclosing bundle has one" : "it is neither absolute nor @loader_path or @executable_path")); continue }
        live = 0; und = ""; bp = ""; bv = ""; to = ""; ob = ""; cw = ""
        for (e = 1; e <= ne; e++) {
          n = norm(xp[e]); markused(n); if (to == "") to = n
          if (isbuild(n)) { bp = n; continue }
          x = mgprod(n)
          if (prefixok(x, k) || reqpub(n)) { live = 1; continue }
          if (x != "" && x != own) { und = x; continue }
          if (othpub(n) != "") ob = n
          c = canon(xp[e])
          if (c != "" && (((c in typ) && typ[c] == "d") || outok(c, k))) { if (viaok()) { live = 1; markused(c) } else bv = BADVIA }
          if (c == "" && CW != "") cw = CW
        }
        if (bp != "") report(k, "rpath " r " leads to " bp ", a build-machine path")
        else if (live) continue
        else if (und != "") report(k, "rpath " r " leads into /usr/local/mavergreen/" und "/, " (linkonly(k) ? "a product shipyard does not register" : "a product neither this one (" own ") nor a declared require"))
        else if (ob != "") report(k, "rpath " r " leads to " ob ", registered to " othpub(ob) ", which this pkg does not require")
        else if (cw != "") report(k, "rpath " r " leads through " cw)
        else if (bv != "") report(k, "rpath " r " leads to a directory only through the payload symlink " bv ", which INGREDIENTS.md does not declare as macho-upstream-path:" bv)
        else {
          # spec: tests/check-pkg-linkage-test.sh "every expansion" -- excused only when each dead expansion
          #       is under a bundled path whose product is a plain declared require.
          bundd = ""; bundn = ""; bundx = ""
          for (e = 1; e <= ne && bundd == ""; e++) {
            n = norm(xp[e]); bi = 0
            for (b = 1; b <= nbun; b++) if (n == bpa[b] || index(n, bpa[b] "/") == 1) { bi = b; break }
            if (!bi) bundd = n
            else if (!(bsh[bi] in ispreq) && bundn == "") { bundn = bsh[bi]; bundx = n }
          }
          if (bundd != "") report(k, "rpath " r " is dead: it leads to " bundd ", no directory in the payload and no declared require'"'"'s prefix")
          else if (bundn != "") report(k, "rpath " r " leads to " bundx ", where the archive bundles " bundn ", but " bundn " is not a declared require")
        }
      }
    }
    for (p in ownreg) if (!(p in isdecl)) print "F" FS p FS "-" FS "shipyard'"'"'s scripts/upstream-paths registers " p " to " own ", but INGREDIENTS.md does not declare macho-upstream-path:" p
    for (i = 1; i <= nd; i++) {
      D = dc[i]
      bad = !((D in typ) && typ[D] == "l")
      if (!bad) { c = canon(D); bad = !(c != "" && (c in typ)) }
      if (!(D in ownreg)) print "F" FS D FS "-" FS "macho-upstream-path:" D " is declared, but shipyard'"'"'s scripts/upstream-paths does not register it to " own
      if ((D in used) || (D in ownreg)) {
        if (bad) print "F" FS D FS "-" FS "macho-upstream-path:" D " is declared, but the payload has no symlink at " D " whose target it has"
        if (defer == "yes") print "U" FS D
      } else if (defer != "yes") print "F" FS D FS "-" FS "INGREDIENTS.md'"'"'s macho-upstream-path:" D " is reached by no load or rpath of this payload; drop it"
    }
  }' "$t/facts" > "$t/verdict"

sed -n "s/^U$TAB/check-pkg-linkage: macho-upstream-path used: /p" "$t/verdict"
awk -F "$TAB" '$1 == "F" { k = $2 FS $4; if (!(k in a)) { o[++m] = k; a[k] = $3 } else if (index("," a[k] ",", "," $3 ",") == 0) a[k] = a[k] "," $3 }
  END { for (i = 1; i <= m; i++) { split(o[i], f, FS); print "check-pkg-linkage: " f[1] " (" a[o[i]] "): " f[2] } }' "$t/verdict" | LC_ALL=C sort > "$t/findings"
if [ -s "$t/findings" ]; then
  cat "$t/findings" >&2
  exit 1
fi
echo "check-pkg-linkage: ok -- $own, $(awk -F "$TAB" '$3 == "slice" { print $1 }' "$t/facts" | LC_ALL=C sort -u | wc -l | tr -d ' ') Mach-O files read${reqs:+, requires $reqs}${line:+, line $line}"
