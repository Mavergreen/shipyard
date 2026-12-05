#!/bin/sh
# platform: host-agnostic -- needs curl, dpkg, dpkg-deb and python3; exits 77 without them
#   usage: check-preset-icons.sh [--require-sources [--tracked-source REPO [--report NEW_FILE]]] CONF
#          A Porthole preset names where its app icon comes from: ICON_URL, a vendor-hosted PNG that
#          Porthole fetches on the user's Mac at install, and ICON_GLOB, the icon's path inside the
#          vendor's package, which Porthole extracts from the app's container. Either can move. This
#          fails when ICON_URL no longer serves a PNG, or when ICON_GLOB (one path segment per *, as
#          the container's shell expands it) matches nothing in the newest package named first in
#          APT_PKGS from APT_REPO (checked only when APT_KEY_URL and APT_REPO are set). Preset repos
#          run it on push and weekly through preset-icons.yml, so a moved source turns a run red
#          between releases.
#          Provenance, so a changed icon can be noticed and its replacement judged. A preset records,
#          when an icon is accepted (check-preset-icons.sh --accept CONF prints the lines):
#            ICON_URL_FINGERPRINT  the accepted icon's sha256, difference hash, size and colour
#            ICON_URL_SOURCE       "<package> <version> <path> distance:<n>": the closest icon in the
#                                  vendor's package (an old version is fetched from the pool), or
#                                  "none ..." when nothing in the package resembles it
#            ICON_URL_ARCHIVE      a Wayback Machine id_ URL holding the accepted icon's bytes
#          Each run then WARNs (and still passes) when ICON_URL redirects, serves other bytes, has
#          changed substantially, or looks unlike the package's icon; every warning says what the
#          accepted icon was. It fails when ICON_URL_SOURCE or ICON_URL_ARCHIVE no longer holds the
#          accepted icon: a record that is wrong is worse than none. With GITHUB_STEP_SUMMARY set it
#          adds the accepted and current icons side by side; with ICON_OUT_DIR, it keeps the fetched
#          icon there as icon.png. --report writes a new receipt beside that icon and binds the
#          measurements to the exact committed, unchanged repo-relative CONF.
# spec: tests/check-preset-icons-test.sh; SKILL.md "Porthole presets' vendor icons"
set -eu
usage() { echo "usage: check-preset-icons.sh [--require-sources [--tracked-source REPO [--report NEW_FILE]] | --accept [--search-back N]] CONF" >&2; exit 2; }
accept= back=0 require_sources= tracked_source= report=
case "${1:-}" in
  --accept) accept=1; shift;;
  --require-sources)
    require_sources=1; shift
    if [ "${1:-}" = --tracked-source ]; then
      [ $# -ge 2 ] && [ -d "$2" ] || usage
      tracked_source=$2; shift 2
      if [ "${1:-}" = --report ]; then [ $# -ge 2 ] && [ -n "$2" ] || usage; report=$2; shift 2; fi
    fi;;
esac
[ -z "$accept" ] || [ "${1:-}" != --search-back ] || { [ $# -ge 2 ] || usage; back=$2; shift 2; }
[ $# -eq 1 ] || usage
CONF=$1
for t in curl dpkg-deb dpkg python3 tar; do
  command -v "$t" >/dev/null 2>&1 || { echo "SKIP: check-preset-icons needs $t"; exit 77; }
done
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/mavericks_fetch.sh"
W=$(mktemp -d "${TMPDIR:-/tmp}/check-preset-icons.XXXXXX")
pending=
trap 'rm -rf "$W"; [ -z "$pending" ] || rm -f "$pending"' EXIT
report_error() { printf 'check-preset-icons: %s\n' "$1" >&2; exit 2; }
report_git() { GIT_NO_REPLACE_OBJECTS=1 sh "$HERE/policy/git-read.sh" "$report_root" "$@"; }
report_source_unchanged() {
  [ "$(report_git rev-parse --verify 'HEAD^{commit}')" = "$report_commit" ] &&
    [ -f "$report_root/$CONF" ] && [ ! -L "$report_root/$CONF" ] && cmp -s "$W/config" "$report_root/$CONF"
}
report_new_file() {
  pending=$(mktemp "$2.pending.XXXXXX") || return 2
  cp "$1" "$pending" && ln "$pending" "$2" || return 2
  rm -f "$pending"; pending=
}
config=$CONF
if [ -n "$report" ]; then
  # spec: tests/check-preset-icons-test.sh -- source the same immutable preset recorded in the upload receipt.
  . "$HERE/lib/standalone-tree.sh"
  case "$CONF" in ''|*[!A-Za-z0-9._/-]*) usage;; esac
  shipyard_standalone_relative_path "$CONF" || usage
  report_root=$(sh "$HERE/policy/repository-root.sh" "$tracked_source") || exit 2
  report_commit=$(report_git rev-parse --verify 'HEAD^{commit}') || exit 2
  report_git ls-tree "$report_commit" -- "$CONF" > "$W/config-tree" || exit 2
  LC_ALL=C awk -F '\t' -v conf="$CONF" '
    NF==2 && $2==conf && $1~/^100(644|755) blob / {found++}
    END{exit !(NR==1 && found==1)}
  ' "$W/config-tree" || report_error 'the report needs a regular committed preset config'
  report_git show "$report_commit:$CONF" > "$W/config" || exit 2
  report_source_unchanged || report_error 'the preset config differs from the selected commit'
  config=$W/config
  report_parent=$(CDPATH='' cd "$(dirname "$report")" && pwd -P) || exit 2
  [ -n "${ICON_OUT_DIR:-}" ] && [ "$(CDPATH='' cd "$ICON_OUT_DIR" && pwd -P)" = "$report_parent" ] ||
    report_error 'the report must be placed in the existing icon output directory'
  case "$report_parent/" in "$report_root/"*) report_error 'the report must be outside the preset checkout';; esac
  report=$report_parent/$(basename "$report")
  [ "$report" != "$report_parent/icon.png" ] && [ ! -e "$report" ] && [ ! -L "$report" ] &&
    [ ! -e "$report_parent/icon.png" ] && [ ! -L "$report_parent/icon.png" ] || report_error 'existing report or icon output'
fi
ICON_URL= ICON_GLOB= APT_REPO= APT_KEY_URL= APT_PKGS=
ICON_URL_FINGERPRINT= ICON_URL_SOURCE= ICON_URL_ARCHIVE=
case "$config" in */*) . "$config" ;; *) . "./$config" ;; esac
# spec: tests/check-preset-icons-test.sh -- the scheduled and push workflow must actually measure both vendor sources.
if [ -n "$require_sources" ];then
  [ -n "$ICON_URL" ] || { echo 'check-preset-icons: ICON_URL is required' >&2;exit 1; }
  [ -n "$ICON_GLOB" ] || { echo 'check-preset-icons: ICON_GLOB is required' >&2;exit 1; }
  [ -n "$APT_REPO" ] && [ -n "$APT_KEY_URL" ] && [ -n "$APT_PKGS" ] ||
    { echo 'check-preset-icons: APT_REPO, APT_KEY_URL and APT_PKGS are required for ICON_GLOB' >&2;exit 1; }
fi
fail=0 fp= pkgicon= current_icon= accepted_icon= current_package_sha= accepted_package_sha=
archive_status=unrecorded archive_sha= source_status=unrecorded
tool() { python3 "$HERE/icon-tool.py" "$@"; }
shasum_of() { python3 -c 'import hashlib, sys; print("sha256:" + hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1"; }
report_digest() { value=${1#sha256:}; printf '%s' "${value:--}"; }
was() {
  w=${ICON_URL_SOURCE}
  [ -z "$ICON_URL_ARCHIVE" ] || w="${w:+$w; }archived at $ICON_URL_ARCHIVE"
  [ -z "$w" ] || printf ' (was: %s)' "$w"
}
warn() { echo "WARN: $*$(was)"; printf -- '- %s\n' "$*" >> "$W/summary"; }
newest_package() {
  set -- $(printf '%s\n' "$APT_REPO" | sed 's/\[[^]]*\]//')
  base=$2 suite=$3 comp=$4
  pkg=$(printf '%s\n' "$APT_PKGS" | awk '{ print $1 }'); pkg=${pkg%%=*}
  shipyard_curl "$base/dists/$suite/$comp/binary-amd64/Packages" "$W/Packages"
  awk -v p="$pkg" '
    /^Package: / { k = $2 } /^Version: / { v = $2 } /^Filename: / { f = $2 }
    /^$/ { if (k == p) print v, f; k = "" }
    END { if (k == p) print v, f }' "$W/Packages" > "$W/candidates"
  best= bestv=
  while read -r v f; do
    if [ -z "$bestv" ] || dpkg --compare-versions "$v" gt "$bestv"; then bestv=$v; best=$f; fi
  done < "$W/candidates"
}
# spec: tests/check-preset-icons-test.sh -- an apt pool keeps old versions after the index moves on (1Password: 8.10.80 still served 2026-11-20)
pool_deb() {
  f=$(awk -v f="$best" -v o="$bestv" -v n="$1" 'BEGIN { i = index(f, o); if (i) print substr(f, 1, i - 1) n substr(f, i + length(o)) }')
  [ -n "$f" ] && [ "$f" != "$best" ] && shipyard_curl "$base/$f" "$2" 2>/dev/null && [ "$(dpkg-deb -f "$2" Version)" = "$1" ]
}
# spec: tests/check-preset-icons-test.sh -- one member, not the whole ~100 MB package, on every weekly run
deb_member() {
  m=${2%%.asar:*}; [ "$m" = "$2" ] || m=$m.asar
  mkdir -p "$3" && dpkg-deb --fsys-tarfile "$1" | tar -xf - -C "$3" "./${m#/}" 2>/dev/null
}
# spec: tests/check-preset-icons-test.sh -- the preset sources these lines, so a quote or an & in a URL would break or background it
line() { case $2 in *"'"*) echo "check-preset-icons: --accept: $1 contains a quote; not printed" >&2 ;; *) echo "$1='$2'" ;; esac; }

if [ -n "$accept" ]; then
  [ -n "$ICON_URL" ] || { echo "check-preset-icons: --accept: $CONF has no ICON_URL" >&2; exit 2; }
  shipyard_curl "$ICON_URL" "$W/icon"
  fp=$(tool fingerprint "$W/icon") || {
    echo "check-preset-icons: --accept: can't fingerprint $ICON_URL (see above); choose another icon URL" >&2; exit 1; }
  line ICON_URL_FINGERPRINT "$fp"
  if [ -n "$APT_REPO" ]; then
    newest_package
    [ -n "$best" ] || { echo "check-preset-icons: --accept: $pkg is not in $base $suite $comp" >&2; exit 1; }
    versions=$bestv
    if [ "$back" -gt 0 ]; then
      # spec: tests/check-preset-icons-test.sh -- the versions this preset shipped, newest first, from its repo's history
      d=$(cd "$(dirname "$CONF")" && pwd)
      versions="$versions $(git -C "$d" log -p --format= -- UPSTREAM_VERSION 2>/dev/null | sed -n 's/^+\([^+].*\)$/\1/p' \
        | awk -v n="$back" -v b="$bestv" '$0 != b && !seen[$0]++ && c++ < n')"
    fi
    src= closest=
    for v in $versions; do
      if [ "$v" = "$bestv" ]; then shipyard_curl "$base/$best" "$W/pkg.deb" || continue
      else pool_deb "$v" "$W/pkg.deb" || { echo "check-preset-icons: $pkg $v is not in the pool" >&2; continue; }; fi
      rm -rf "$W/root"; dpkg-deb -x "$W/pkg.deb" "$W/root"
      hit=$(tool find "$fp" "$W/root") || continue
      path=$(printf '%s' "$hit" | cut -f1); dist=$(printf '%s' "$hit" | cut -f2)
      [ -n "$closest" ] || closest="$path distance:$dist"
      tool cat "$W/root" "$path" > "$W/hit"
      if tool similar "$fp" "$(tool fingerprint "$W/hit")"; then
        src="$pkg $v $path distance:$dist"; break
      fi
    done
    line ICON_URL_SOURCE "${src:-none within $(tool same-dhash) in $pkg $bestv (closest ${closest:-none})}"
  fi
  archiver=${SHIPYARD_ICON_ARCHIVER:-}
  if [ -z "$archiver" ]; then
    snap=$(curl -sS -o /dev/null -D - --max-time 180 "https://web.archive.org/save/$ICON_URL" 2>/dev/null \
      | tr -d '\r' | sed -n 's/^[Ll]ocation: *//p' | sed 's|^\(https://web.archive.org/web/[0-9]*\)/|\1id_/|')
  else
    snap=$("$archiver" "$ICON_URL")
  fi
  if [ -n "$snap" ] && shipyard_curl "$snap" "$W/snap" 2>/dev/null && \
     [ "$(tool fingerprint "$W/snap" 2>/dev/null | awk '{ print $1 }')" = "${fp%% *}" ]; then
    line ICON_URL_ARCHIVE "$snap"
  else
    echo "check-preset-icons: --accept: the archive capture (${snap:-none}) does not hold this icon; not recorded" >&2
  fi
  exit 0
fi

# spec: tests/check-preset-icons-test.sh -- every accepted source or capture binds to a complete fingerprint.
accepted_fingerprint=no
if [ -n "$ICON_URL_FINGERPRINT" ] && tool distance "$ICON_URL_FINGERPRINT" "$ICON_URL_FINGERPRINT" >/dev/null 2>&1; then
  accepted_fingerprint=yes
fi

if [ -n "$ICON_URL" ]; then
  if ! shipyard_curl "$ICON_URL" "$W/icon"; then
    echo "ICON_URL: fetch failed: $ICON_URL"; fail=1
  elif ! tool check-png "$W/icon" >/dev/null 2>&1; then
    echo "ICON_URL: not a PNG: $ICON_URL"; fail=1
  else
    echo "ICON_URL ok: $ICON_URL ($(wc -c < "$W/icon" | tr -d ' ') bytes)"
    current_icon="![now]($ICON_URL)"
    if [ -n "$report" ]; then
      report_new_file "$W/icon" "$report_parent/icon.png" || report_error 'cannot preserve the measured icon'
    elif [ -n "${ICON_OUT_DIR:-}" ]; then
      mkdir -p "$ICON_OUT_DIR" && cp "$W/icon" "$ICON_OUT_DIR/icon.png"
    fi
    case "$ICON_URL" in http://* | https://*)
      final=$(curl -sSL -o /dev/null -w '%{url_effective}' --max-time 60 "$ICON_URL" 2>/dev/null) || final=
      [ -z "$final" ] || [ "$final" = "$ICON_URL" ] || warn "ICON_URL redirects to $final: the first sign a URL is going away"
    esac
    if ! fp=$(tool fingerprint "$W/icon" 2>&1); then
      warn "ICON_URL could not be fingerprinted: $fp"; fp=
    elif [ -z "$ICON_URL_FINGERPRINT" ]; then
      warn "no ICON_URL_FINGERPRINT: run check-preset-icons.sh --accept $CONF and commit the lines it prints"
    elif [ "$accepted_fingerprint" = no ]; then
      warn "ICON_URL_FINGERPRINT can't be read: run --accept again"
    elif [ "${fp%% *}" != "${ICON_URL_FINGERPRINT%% *}" ]; then
      if ! d=$(tool distance "$ICON_URL_FINGERPRINT" "$fp" 2>&1); then
        warn "ICON_URL_FINGERPRINT can't be read ($d): run --accept again"
      elif tool similar "$ICON_URL_FINGERPRINT" "$fp"; then
        warn "ICON_URL serves different bytes than the accepted icon, the same picture ($d)"
      else
        warn "ICON_URL changed substantially from the accepted icon ($d)"
      fi
    fi
  fi
fi

if [ -n "$ICON_URL_ARCHIVE" ]; then
  archive_status=unavailable
  # spec: tests/check-preset-icons-test.sh -- the Wayback Machine has outages and serves HTML error pages; only a PNG with other bytes is a wrong record
  if [ "$accepted_fingerprint" = no ]; then
    archive_status=invalid
    echo 'ICON_URL_ARCHIVE needs a valid ICON_URL_FINGERPRINT'; fail=1
  elif ! shipyard_curl "$ICON_URL_ARCHIVE" "$W/archived" 2>/dev/null; then
    warn "ICON_URL_ARCHIVE could not be fetched now: $ICON_URL_ARCHIVE"
  elif ! tool check-png "$W/archived" >/dev/null 2>&1; then
    warn "ICON_URL_ARCHIVE did not serve a PNG now: $ICON_URL_ARCHIVE"
  else
    archive_sha=$(shasum_of "$W/archived")
    if [ "$archive_sha" != "${ICON_URL_FINGERPRINT%% *}" ]; then
      archive_status=mismatch
      echo "ICON_URL_ARCHIVE: $ICON_URL_ARCHIVE does not hold the accepted icon (${ICON_URL_FINGERPRINT%% *})"; fail=1
    else
      archive_status=verified
      echo "ICON_URL_ARCHIVE ok: $ICON_URL_ARCHIVE"
      accepted_icon="![accepted]($ICON_URL_ARCHIVE)"
    fi
  fi
fi

if [ -n "$ICON_GLOB" ] && [ -n "$APT_REPO" ] && [ -n "$APT_KEY_URL" ]; then
  newest_package
  if [ -z "$best" ]; then
    echo "ICON_GLOB: $pkg not found in $base $suite $comp"; fail=1
  else
    shipyard_curl "$base/$best" "$W/pkg.deb"
    # spec: tests/check-preset-icons-test.sh -- list archive member names without losing filename spaces or masking a failed package read.
    if ! { dpkg-deb --fsys-tarfile "$W/pkg.deb" && : > "$W/list-completed"; } | tar -tf - > "$W/files" ||
       [ ! -f "$W/list-completed" ];then
      echo "ICON_GLOB: cannot list files in $pkg $bestv"; exit 1
    fi
    depth() { printf '%s' "$1" | tr -cd / | wc -c | tr -d ' '; }
    want=$(depth "$ICON_GLOB")
    found=
    while IFS= read -r member; do
      path=/${member#./}
      [ "$(depth "$path")" = "$want" ] || continue
      case "$path" in $ICON_GLOB) found=$path; break ;; esac
    done < "$W/files"
    if [ -n "$found" ]; then
      echo "ICON_GLOB ok in $pkg $bestv: $found"
      deb_member "$W/pkg.deb" "$found" "$W/root"
      if [ -n "$tracked_source" ] && [ -f "$W/root/$found" ] && [ ! -L "$W/root/$found" ]; then
        current_package_sha=$(shasum_of "$W/root/$found")
      fi
      # spec: tests/check-preset-icons-test.sh -- an icon accepted as unlike the package's ("none ...") is not re-flagged until its bytes change
      case "$ICON_URL_SOURCE" in none\ *) [ "${fp%% *}" != "${ICON_URL_FINGERPRINT%% *}" ] || fp_known=1 ;; esac
      if [ -n "$fp" ] && [ -z "${fp_known:-}" ] && pkgicon=$(tool fingerprint "$W/root/$found" 2>/dev/null) && \
         ! tool similar "$pkgicon" "$fp"; then
        warn "ICON_URL looks unlike the package's icon $found ($(tool distance "$pkgicon" "$fp"))"
      fi
    else
      echo "ICON_GLOB: nothing in $pkg $bestv matches $ICON_GLOB"; fail=1
    fi
  fi
fi

# spec: tests/check-preset-icons-test.sh -- the recorded source is re-checked against the fingerprint, from the pool when old
if [ -n "$ICON_URL_SOURCE" ] && [ "$accepted_fingerprint" = no ]; then
  source_status=invalid
  echo 'ICON_URL_SOURCE needs a valid ICON_URL_FINGERPRINT'; fail=1
else
case "$ICON_URL_SOURCE" in '') ;; none\ *) source_status=different-design;; *)
  source_status=unavailable
  r=$ICON_URL_SOURCE; spkg=${r%% *}; r=${r#* }; sver=${r%% *}; r=${r#* }
  sdist=${r##* distance:}; spath=${r% distance:*}
  [ -n "${best:-}" ] || [ -z "$APT_REPO" ] || newest_package
  if [ -z "$APT_REPO" ]; then
    warn "ICON_URL_SOURCE is not checked: this preset names no APT_REPO"
  elif [ -z "${best:-}" ] || [ "$spkg" != "${pkg:-}" ]; then
    warn "ICON_URL_SOURCE names $spkg, which this preset's APT_PKGS does not lead with; not checked"
  else
    if [ "$sver" = "$bestv" ]; then sdeb=$W/pkg.deb; [ -s "$sdeb" ] || shipyard_curl "$base/$best" "$sdeb" || sdeb=
    else sdeb=$W/source.deb; pool_deb "$sver" "$sdeb" || sdeb=; fi
    if [ -z "$sdeb" ]; then
      warn "ICON_URL_SOURCE: $spkg $sver can't be fetched from the pool as that version, so the source can't be re-checked"
    else
      rm -rf "$W/src"; deb_member "$sdeb" "$spath" "$W/src" || :
      if ! tool cat "$W/src" "$spath" > "$W/srcicon" 2>/dev/null; then
        source_status=mismatch
        echo "ICON_URL_SOURCE: $spkg $sver has no $spath"; fail=1
      elif ! sfp=$(tool fingerprint "$W/srcicon" 2>&1); then
        source_status=mismatch
        echo "ICON_URL_SOURCE: $spath in $spkg $sver can't be read ($sfp)"; fail=1
      elif ! got=$(tool distance "$ICON_URL_FINGERPRINT" "$sfp" 2>&1); then
        warn "ICON_URL_SOURCE is not checked: $got"
      elif [ "${got%% *}" != "dhash:$sdist" ]; then
        source_status=mismatch
        echo "ICON_URL_SOURCE: $spath in $spkg $sver is no longer distance $sdist from the accepted icon ($got)"; fail=1
      else
        source_status=verified
        accepted_package_sha=${sfp%% *}
        echo "ICON_URL_SOURCE ok: $spath in $spkg $sver, distance $sdist"
      fi
    fi
  fi
esac
fi

# spec: tests/check-preset-icons-test.sh -- the workflow keeps vendor bytes outside the preset repository regardless of the committed filename.
if [ -n "$tracked_source" ]; then
  current_sha= accepted_sha=
  if [ -n "$current_icon" ]; then current_sha=$(shasum_of "$W/icon"); fi
  if [ "$accepted_fingerprint" = yes ]; then accepted_sha=${ICON_URL_FINGERPRINT%% *}; fi
  python3 "$HERE/policy/preset-tracked-icons.py" "$tracked_source" \
    "$current_sha" "$accepted_sha" "$current_package_sha" "$accepted_package_sha" || fail=1
fi

# spec: tests/check-preset-icons-test.sh -- show the measured pair on quiet runs and label a capture as accepted only after verifying its contents.
if [ -n "${GITHUB_STEP_SUMMARY:-}" ] && { [ -n "$current_icon$accepted_icon" ] || [ -s "$W/summary" ]; }; then
  {
    echo "### Preset icon: $CONF"; echo
    if [ -s "$W/summary" ]; then cat "$W/summary"; echo; fi
    echo "| accepted | now |"; echo "|---|---|"
    printf '| %s | %s |\n' "${accepted_icon:-(no verified archived copy)}" "${current_icon:-(no verified current image)}"
    [ -z "$ICON_URL_SOURCE" ] || { echo; echo "Accepted icon's source: \`$ICON_URL_SOURCE\`"; }
  } >> "$GITHUB_STEP_SUMMARY"
fi
if [ -n "$report" ]; then
  # spec: tests/check-preset-icons-test.sh -- report outages and measured mismatches distinctly without granting execution authority.
  report_source_unchanged || report_error 'the selected commit or preset changed during measurement'
  if [ -n "$current_sha" ]; then
    [ -f "$report_parent/icon.png" ] && [ ! -L "$report_parent/icon.png" ] && cmp -s "$W/icon" "$report_parent/icon.png" ||
      report_error 'the retained icon differs from the measured bytes'
  fi
  preset_sha=$(shasum_of "$W/config") || exit 2
  {
    printf 'schema\tshipyard-policy/v1\nidentity\tscope\tpreset-icon-measurements\nidentity\texecution-authority\tnone\n'
    printf 'identity\tsource-commit\t%s\nidentity\tpreset-path\t%s\nidentity\tpreset-sha256\t%s\n' "$report_commit" "$CONF" "${preset_sha#sha256:}"
    printf 'identity\tcurrent-icon-sha256\t%s\nidentity\tcurrent-package-member-sha256\t%s\n' \
      "$(report_digest "$current_sha")" "$(report_digest "$current_package_sha")"
    printf 'identity\taccepted-icon-sha256\t%s\nidentity\taccepted-source\t%s\nidentity\taccepted-source-sha256\t%s\n' \
      "$(report_digest "$accepted_sha")" "$source_status" "$(report_digest "$accepted_package_sha")"
    printf 'identity\taccepted-archive\t%s\nidentity\taccepted-archive-sha256\t%s\nidentity\tstatus\t%s\n' \
      "$archive_status" "$(report_digest "$archive_sha")" "$fail"
  } > "$W/report"
  printf 'end\t%s\n' "$(awk 'END{print NR-1}' "$W/report")" >> "$W/report"
  sh "$HERE/policy/format.sh" validate "$W/report" && report_new_file "$W/report" "$report" || report_error 'cannot preserve the measured report'
fi
exit $fail
