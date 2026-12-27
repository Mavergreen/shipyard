#!/bin/sh
# platform: host-agnostic
#   usage: gen-conventions-grandfathered.sh <clones-dir> > scripts/conventions-grandfathered
#          Lists the org's unarchived repos (gh repo list Mavergreen), clones each into <clones-dir>
#          or refreshes an existing clone to origin's default branch (<clones-dir> is owned by this
#          script: new or empty, or marked by a sentinel file; it refuses anything else, and a
#          clone whose origin is not Mavergreen/<name>, or that hides tracked files from the reset), keeps those whose workflows
#          reference family-conventions.yml (the repos this gate runs in, registered or not), runs a
#          copy of this gate with an empty grandfathered file in each (and the pinned mavergreen-fleet,
#          whose rules find every line), and prints what the rules that consult it (no-system-packager's
#          packager, macos-runner, artifact-conformance, modern-smoke, linux-gate, shell-portability's
#          unchecked-subshell, upstream-literal, tests-enumerated, apple-clang, clone-pinned,
#          release-decision, version-check-if-merged, version-check-as-main-version, renovate-runs-once, publish-conformance, sdk-names, retry-release-called (never its info: lines), retry-inputs-always-run's retry-inputs, on-target-acceptance's
#          publish-needs-on-pr (one line per job publish needs that a pull request never runs), on-host-acceptance's on-host (one line per <os>-<arch> host archive), skipped-need-gated's skipped-need (one line per <job>.<need> allowance), and under their own names deviations-valid's unknown keys, linux-gate-runs-notes,
#          checkout-full-history, upstream-file-both-places, state-recorded-before-appcast, state-recorded,
#          renovate-extract-literal, hook-no-exit, hook-root-guard, no-handwritten-requires, vm-installs-closure's
#          vm-hand-list, macos-job-shape's macos-long and macos-unscoped, job-names' job-name and trust-line,
#          one line per path) find, as sorted
#          "<check> <repo> <job|path>" lines (standalone's key is the product's short name). shipyard itself is read from this working tree,
#          and the org's .github profile repo is skipped.
#          modern-smoke, cxxabi, libcxx-boundary, standalone and macho-linkage are found in what each repo last shipped: the latest release's pkgs and standalone archives,
#          downloaded into <clones-dir>/.releases/<repo>/<tag> (kept until the tag moves), read by
#          artifact-facts.sh and that copy of check-artifact-conformance.sh; cxxabi is one line per
#          installed path (%20-encoded) with a cxxabi fact and no cxxabi:<glob> declaration; libcxx-boundary is one line per
#          installed path its conformance check fails, keyed by the one kind a line may excuse: B:<path> (a std:: API), or A-stateless:<path> (it links another over new.cpp's stateless pieces alone), undeclared; macho-linkage is one
#          line per installed path with a linkage fail fact (never a buildpath one); standalone is one line per
#          product a pkg installs with no standalone archive beside it and no no-standalone declaration. A release that cannot
#          be read fails the run; a repo with no release, or none carrying a pkg, ships nothing.
#          host-archive is one line per <short>-<os>-<arch> whose archive in the latest release has a name, version or
#          short scripts/lib/host-archive.sh finds fault with, or, its name passing, whose listing has an entry outside
#          opt/mavergreen/<short>/ (the archive streamed through tar -t, never kept): its ELF headers are not read.
#          Needs gh, a python3 with PyYAML first on PATH, and lipo, otool and nm (or LIPO, OTOOL and NM).
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$SELF/.." && pwd)"
clones="${1:?usage: gen-conventions-grandfathered.sh <clones-dir>}"
sentinel=".gen-conventions-grandfathered"
if [ -d "$clones" ] && [ ! -f "$clones/$sentinel" ] && [ -n "$(ls -A "$clones")" ]; then
  echo "gen-conventions-grandfathered: $clones is not empty and is not a directory this script made (no $sentinel in it); give it an empty or new directory" >&2
  exit 2
fi
mkdir -p "$clones"; : > "$clones/$sentinel"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/gen-grandfathered.XXXXXX")"; trap 'rm -rf "$tmp"' EXIT
cp -R "$SELF" "$tmp/scripts"; : > "$tmp/scripts/conventions-grandfathered"
mkdir -p "$tmp/components"; cp -R "$ROOT/components/fleet" "$tmp/components/fleet"
MAVERGREEN_FLEET="$(sh "$ROOT/scripts/fetch_fleet.sh" "$ROOT/components/fleet")" \
  || { echo "gen-conventions-grandfathered: cannot get the pinned mavergreen-fleet, without which no macos-runner or linux-gate line is found" >&2; exit 1; }
export MAVERGREEN_FLEET
. "$tmp/scripts/deviation-reason.sh"
. "$tmp/scripts/lib/standalone-tree.sh"
. "$tmp/scripts/lib/host-archive.sh"
# spec: scripts/check-artifact-conformance.sh "Host archives" -- judged by name, then by layout, with the same
#       readings the checker uses; an archive whose name already has a finding is not downloaded.
host_archive_lines() {  # $1 = repo, $2 = release tag, $3 = a file of its asset names. Non-zero when the registry cannot answer.
  while IFS= read -r _hn; do
    _h="$(shipyard_host_archive_parse "$_hn")" || continue
    set -- "$1" "$2" "$3" $_h
    _hr=0; _hrepo="$(sh "$tmp/scripts/product-name.sh" repo "$4" 2>"$tmp/err")" || _hr=$?
    case "$_hr" in 0) ;; 1) _hrepo=none ;; *) echo "gen-conventions-grandfathered: cannot look up $4 in the registry: $(cat "$tmp/err")" >&2; return 1 ;; esac
    if [ -n "$(shipyard_host_archive_findings "$4" "$5" "$6" "$7" "$8" "$2" "${_hrepo:-none}" "$1")" ]; then
      echo "host-archive $1 $4-$6-$7"; continue
    fi
    rm -f "$tmp/hst"
    { gh release download "$2" --repo "Mavergreen/$1" --pattern "$_hn" --output - </dev/null 2>"$tmp/err" || echo gh > "$tmp/hst"; } \
      | { tar -tzf - > "$tmp/hl" 2>/dev/null || echo tar >> "$tmp/hst"; }
    [ ! -f "$tmp/hst" ] || { echo "gen-conventions-grandfathered: cannot list Mavergreen/$1 $2's $_hn: $(cat "$tmp/err")" >&2; return 1; }
    shipyard_host_archive_layout "$4" < "$tmp/hl" > /dev/null || echo "host-archive $1 $4-$6-$7"
  done < "$3"
}
{ echo shipyard; gh repo list Mavergreen --no-archived --limit 500 --json name -q '.[].name' </dev/null; } | sort -u > "$tmp/repos"
while read -r repo; do
  [ "$repo" != .github ] || continue
  case "$repo" in ''|.*|*[!A-Za-z0-9._-]*) echo "gen-conventions-grandfathered: refusing the repo name '$repo'" >&2; exit 2 ;; esac
  if [ "$repo" = shipyard ]; then dir="$ROOT"; else
    dir="$clones/$repo"
    if [ -e "$dir" ]; then
      top="$(git -C "$dir" rev-parse --show-toplevel </dev/null 2>/dev/null || :)"
      phys="$(cd -P "$dir" && pwd -P)"
      [ -n "$top" ] && [ "$(cd -P "$top" && pwd -P)" = "$phys" ] \
        || { echo "gen-conventions-grandfathered: $dir is not itself a git checkout (git finds '${top:-none}' above it); remove it yourself" >&2; exit 2; }
      url="$(git -C "$dir" config --get remote.origin.url </dev/null 2>/dev/null || :)"; url="${url%.git}"
      case "$url" in
        */Mavergreen/"$repo"|*:Mavergreen/"$repo") ;;
        *) echo "gen-conventions-grandfathered: $dir exists but its origin is '$url', not Mavergreen/$repo; remove it yourself" >&2; exit 2 ;;
      esac
      git -C "$dir" fetch -q --depth 1 origin HEAD </dev/null >&2
      git -C "$dir" reset -q --hard FETCH_HEAD </dev/null >&2
      if git -C "$dir" ls-files -v </dev/null | grep -q '^[Sa-z]'; then
        echo "gen-conventions-grandfathered: $dir hides tracked files (sparse, skip-worktree or assume-unchanged) a reset cannot restore, so a line it needs would read as unused; remove it yourself" >&2; exit 2
      fi
    else
      gh repo clone "Mavergreen/$repo" "$dir" </dev/null -- --depth 1 >&2
    fi
    set -- "$dir"/.github/workflows/*
    [ -e "$1" ] || continue
    grep -qs 'family-conventions\.yml' "$@" </dev/null || continue
  fi
  (cd "$dir" && GITHUB_REPOSITORY="Mavergreen/$repo" sh "$tmp/scripts/check-family-conventions.sh" 2>&1 </dev/null || :) \
    | sed -n \
        -e "s|^\([^ :]*\):[0-9]*: no-system-packager: .*|packager $repo \1|p" \
        -e "s|^[^ ]*:[0-9]*: macos-runner-declared: \(macos-runner\) \([^ ]*\): .*|\1 $repo \2|p" \
        -e "s|^[^ ]*: modern-smoke: .*|modern-smoke $repo release.yml:modern-smoke|p" \
        -e "s|^[^ ]*:[0-9]*: macos-needs-linux-first: \(linux-gate\) \([^ ]*\): .*|\1 $repo \2|p" \
        -e "s|^\([^ :]*\):[0-9]*: shell-portability: uses an unchecked subshell.*|unchecked-subshell $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: upstream-version-not-hardcoded: .*|upstream-literal $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: tests-not-enumerated: .*|tests-enumerated $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: apple-clang-declared: .*|apple-clang $repo \1|p" \
        -e "s|^\([^ :]*\): no-vendored-clone-pinned: .*|clone-pinned $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: release-decision-used: .*|release-decision $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: version-check-if-merged: .*|version-check-if-merged $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: version-check-as-main-version: .*|version-check-as-main-version $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: renovate-runs-once: .*|renovate-runs-once $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: publish-conformance: .*|publish-conformance $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: sdk-names: .*|sdk-names $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: retry-release-called: warning: .*|retry-release-called $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: retry-inputs-always-run: job .*|retry-inputs $repo \1|p" \
        -e "s|^[^ ]*:[0-9]*: on-host-acceptance: this repo writes the \([a-z0-9_]*-[a-z0-9_]*\) host archive .*|on-host $repo \1|p" \
        -e "s|^[^ ]*:[0-9]*: skipped-need-gated: warning: job \([A-Za-z0-9_-]*\) accepts needs\.\([A-Za-z0-9_-]*\)\.result .*|skipped-need $repo \1.\2|p" \
        -e "s|^[^ ]*:[0-9]*: publish-needs-on-pr: \(warning: \)\{0,1\}the \([A-Za-z0-9.]* \)\{0,1\}job \([^ ]*\) (.*|publish-needs-on-pr $repo \3|p" \
        -e "s|^INGREDIENTS.md:[0-9]*: deviations-valid: \"\([^\"]*\)\" is no deviation any check reads.*|deviations-valid $repo \1|p" \
        -e "s|^[^ ]*:[0-9]*: linux-gate-runs-notes: macOS job \([^ ]*\) starts .*|linux-gate-runs-notes $repo \1|p" \
        -e "s|^[^ ]*:[0-9]*: checkout-full-history: job \([^ ]*\) runs .*|checkout-full-history $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: upstream-file-both-places: .*|upstream-file-both-places $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: state-recorded-before-appcast: .*|state-recorded-before-appcast $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: state-recorded: .*|state-recorded $repo \1|p" \
        -e "s|^\([^ :]*\): renovate-extract-literal: extractVersionTemplate .*|renovate-extract-literal $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: hook-no-exit: .*|hook-no-exit $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: hook-root-guard: .*|hook-root-guard $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: no-handwritten-requires: .*|no-handwritten-requires $repo \1|p" \
        -e "s|^\([^ :]*\):[0-9]*: vm-installs-closure: .*|vm-hand-list $repo \1|p" \
        -e "s|^[^ ]*:[0-9]*: macos-job-shape: .* declare - \(macos-[a-z]*\):\([^ :]*:[^ :]*\): .*|\1 $repo \2|p" \
        -e "s|^[^ ]*:[0-9]*: job-names: .* declare - job-name:\([^ :]*:[^ :]*\): .*|job-name $repo \1|p" \
        -e "s|^\(INGREDIENTS.md\): trust-line: .*|trust-line $repo \1|p" \
        -e "s|.*builds a \.pkg (\([^ )]*\) via stevedore).*|artifact-conformance $repo \1|p"
  rc=0; view="$(gh release view --repo "Mavergreen/$repo" --json tagName,assets --jq '.tagName, (.assets[].name)' </dev/null 2>"$tmp/err")" || rc=$?
  if [ "$rc" -ne 0 ]; then
    grep -q 'release not found' "$tmp/err" && continue
    echo "gen-conventions-grandfathered: cannot read Mavergreen/$repo's latest release: $(cat "$tmp/err")" >&2; exit 1
  fi
  tag="$(printf '%s\n' "$view" | head -1)"
  case "$tag" in ''|.*|*[!A-Za-z0-9._+-]*) echo "gen-conventions-grandfathered: refusing Mavergreen/$repo's release tag '$tag'" >&2; exit 2 ;; esac
  printf '%s\n' "$view" | sed 1d > "$tmp/assets"
  host_archive_lines "$repo" "$tag" "$tmp/assets" || exit 1
  printf '%s\n' "$view" | sed 1d | grep -q '\.pkg$' || continue
  rel="$clones/.releases/$repo"
  if [ ! -f "$rel/$tag/.complete" ]; then
    rm -rf "$rel"; mkdir -p "$rel/$tag"
    gh release download "$tag" --repo "Mavergreen/$repo" --pattern '*.pkg' --pattern '*-macos-*.tar.gz' --dir "$rel/$tag" </dev/null >&2
    : > "$rel/$tag/.complete"
  fi
  (cd "$dir" && GITHUB_REPOSITORY="Mavergreen/$repo" sh "$tmp/scripts/artifact-facts.sh" "$rel/$tag" "$tag" "$dir" </dev/null 2>"$tmp/err" || :) > "$tmp/facts" || exit 1
  if grep -q '^abort ' "$tmp/facts" || ! grep -qx 'end-of-facts' "$tmp/facts"; then
    echo "gen-conventions-grandfathered: cannot read what Mavergreen/$repo $tag shipped: $(cat "$tmp/err")" >&2; exit 1
  fi
  grep '^deviation ' "$tmp/facts" > "$tmp/devs" || :
  # spec: scripts/check-artifact-conformance.sh "cxxabi" -- a standalone archive's entry is looked up, and
  #       declared, by the path its pkg installs, so it is listed by that path
  awk '$1 == "cxxabi-defines" || $1 == "cxxabi-loads" { print $2, $3 }' "$tmp/facts" | LC_ALL=C sort -u | while read -r a p; do
    d="$(printf '%s' "$p" | sed -e 's/%20/ /g' -e 's/%25/%/g')"
    if m="$(shipyard_standalone_entry_pkg_path "$a" "$d" 2>/dev/null)"; then d="$m"; p="$(printf '%s' "$m" | sed 's/ /%20/g')"; fi
    [ -n "$(shipyard_deviation_reason "$tmp/devs" cxxabi "$d")" ] || echo "cxxabi $repo $p"
  done | LC_ALL=C sort -u
  awk '$1 == "linkage" && $3 == "fail" { print "macho-linkage '"$repo"' " $4 }' "$tmp/facts"
  sh "$tmp/scripts/check-artifact-conformance.sh" < "$tmp/facts" > /dev/null 2> "$tmp/conf" || :
  if grep -q '^conformance: arm64: .* with an arm64 slice' "$tmp/conf"; then
    echo "modern-smoke $repo release.yml:modern-smoke"
  fi
  sed -n "s/^conformance: no-standalone: \([a-z0-9][a-z0-9-]*\): .*/standalone $repo \1/p" "$tmp/conf"
  # spec: scripts/check-artifact-conformance.sh "libcxx-boundary" -- one line per path it fails as a std:: API, named as for cxxabi
  sed -n -e 's/^conformance: libcxx-boundary: \([^ ]*\) installs \(.*\) ([^ ()]*), which exports .*/B \1 \2/p' \
    -e "s/^conformance: libcxx-boundary: \\([^ ]*\\) installs \\(.*\\) ([^ ()]*) and .* each carry their own copy of libc++ (only new.cpp's stateless .*/A-stateless \\1 \\2/p" "$tmp/conf" | while read -r gk a d; do
    if m="$(shipyard_standalone_entry_pkg_path "$a" "$d" 2>/dev/null)"; then d="$m"; fi
    echo "libcxx-boundary $repo $gk:$(printf '%s' "$d" | sed 's/ /%20/g')"
  done | LC_ALL=C sort -u
done < "$tmp/repos" > "$tmp/found"
LC_ALL=C sort -u "$tmp/found"
