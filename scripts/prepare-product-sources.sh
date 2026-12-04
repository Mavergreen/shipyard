#!/bin/sh
# platform: host-agnostic
# spec: tests/prepare-product-sources-test.sh -- verify and account for every source and patch before publishing a prepared tree.
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")" && pwd)"
ROOT=.; INPUTS=; OUT=; MANIFEST=
while [ $# -gt 0 ]; do
  [ $# -ge 2 ] || exit 2
  case "$1" in --root) ROOT=$2 ;; --inputs) INPUTS=$2 ;; --out) OUT=$2 ;; --manifest) MANIFEST=$2 ;; *) exit 2 ;; esac
  shift 2
done
[ -d "$ROOT" ] && [ -n "$INPUTS" ] && [ -n "$OUT" ] && [ -n "$MANIFEST" ] || exit 2
ROOT="$(CDPATH='' cd "$ROOT" && pwd -P)"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac
case "$MANIFEST" in /*) ;; *) MANIFEST="$PWD/$MANIFEST" ;; esac
case "$INPUTS" in "$ROOT"/*) INPUTS=${INPUTS#"$ROOT"/} ;; /*) exit 2 ;; esac
for dest in "$OUT" "$MANIFEST"; do
  [ ! -e "$dest" ] && [ ! -L "$dest" ] || exit 2
  parent="$(CDPATH='' cd "$(dirname "$dest")" && pwd -P)" || exit 2
  case "$parent/" in "$ROOT/"*) echo 'prepare-sources: outputs must be outside source inputs' >&2; exit 2 ;; esac
done
[ "$OUT" != "$MANIFEST" ] || exit 2
w="$(mktemp -d "$OUT.tmp.XXXXXX")"; out_lock=; manifest_lock=; published=0; pending=; finished=0
tab="$(printf '\t')"
trap 'rc=$?; [ -z "$pending" ] || rm -f "$pending"; if [ "$finished" != 1 ] && [ "$published" = 1 ]; then rm -rf "$OUT"; fi; rm -rf "$w"; [ -z "$out_lock" ] || rmdir "$out_lock"; [ -z "$manifest_lock" ] || rmdir "$manifest_lock"; if [ "$rc" = 0 ] && [ "$finished" != 1 ]; then exit 2; fi; exit "$rc"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
fail() { code=$1; shift; printf 'prepare-sources: %s\n' "$*" >&2; exit "$code"; }
if mkdir "$OUT.source-prepare-lock" 2>/dev/null; then out_lock=$OUT.source-prepare-lock; else fail 2 'prepared output is reserved'; fi
if mkdir "$MANIFEST.source-prepare-lock" 2>/dev/null; then manifest_lock=$MANIFEST.source-prepare-lock; else fail 2 'manifest output is reserved'; fi
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] && [ ! -e "$MANIFEST" ] && [ ! -L "$MANIFEST" ] || exit 2
sh "$SELF/policy/snapshot.sh" --root "$ROOT" --require "$INPUTS" --out "$w/snapshot" || exit 2
hash_file() {
  shasum -a 256 < "$1" > "$w/hash" || exit 2
  read -r digest rest < "$w/hash" || exit 2
  [ "${#digest}" = 64 ] || exit 2
  case "$digest" in *[!a-f0-9]*) exit 2 ;; esac
  printf '%s\n' "$digest"
}
verified_copy() {
  ep=$1; destination=$2
  path="$(printf '%s' "$ep" | sh "$SELF/policy/format.sh" decode)" || exit 2
  case "$path" in ''|/*|.|..|../*|*/../*|*/..|*/./*|./*|*//*) exit 2 ;; esac
  expected="$(awk -F '\t' -v p="$ep" '$1=="subject" && $2==p && $3=="file" {print $5}' "$w/snapshot")"
  [ -n "$expected" ] && [ -f "$ROOT/$path" ] && [ ! -L "$ROOT/$path" ] || exit 2
  cp "$ROOT/$path" "$destination" || exit 2
  [ "$(hash_file "$destination")" = "$expected" ] || fail 2 "source changed after snapshot: $path"
}
inputs_encoded="$(printf '%s' "$INPUTS" | sh "$SELF/policy/format.sh" encode)"
verified_copy "$inputs_encoded" "$w/inputs"
if [ -e "$ROOT/compatibility-decisions.tsv" ] || [ -L "$ROOT/compatibility-decisions.tsv" ]; then
  verified_copy compatibility-decisions.tsv "$w/decisions"
else : > "$w/decisions"; fi
rc=0; sh "$SELF/policy/decisions.sh" --root "$ROOT" --snapshot "$w/snapshot" > "$w/decision-report" || rc=$?
[ "$rc" = 0 ] || fail "$rc" 'compatibility decisions did not verify'
rc=0; sh "$SELF/policy/source-inputs.sh" plan "$w/snapshot" "$w/inputs" "$w/decisions" > "$w/plan" || rc=$?
[ "$rc" = 0 ] || fail "$rc" 'source declarations do not cover observed inputs'
mkdir "$w/pins" "$w/patches" "$w/publish"
: > "$w/sources"; : > "$w/sets"; : > "$w/patches-records"; : > "$w/excluded"
decisions_hash="$(hash_file "$w/decisions")"
while IFS="$tab" read -r tag name verifier pin checksum url top; do
  case "$tag" in
    source)
      if [ "$verifier" = release-archive-split ]; then
        verified_copy "$pin" "$w/pins/$name.version"
        verified_copy "$checksum" "$w/pins/$name"
        sh "$SELF/policy/source-inputs.sh" pin-split "$w/pins/$name.version" "$w/pins/$name" "$url" "$top" > "$w/pins/$name.fields" || fail 2 "unsupported or malformed split release pins: $pin, $checksum"
        version_hash="$(hash_file "$w/pins/$name.version")" || exit 2
        printf '%s\t%s\n' "$pin" "$version_hash" > "$w/pins/$name.version-info"
        pin=$checksum
      else
        verified_copy "$pin" "$w/pins/$name"
        sh "$SELF/policy/source-inputs.sh" pin "$w/pins/$name" "$verifier" > "$w/pins/$name.fields" || fail 2 "unsupported or malformed pin: $pin"
      fi
      printf '%s\t%s\t%s\n' "$name" "$verifier" "$pin" >> "$w/sources"
      mkdir "$w/patches/$name"; printf '0\n' > "$w/patches/$name.count" ;;
    patch-set)
      directory=$verifier
      awk -F '\t' -v dir="$directory/" '$1=="subject" && index($2,dir)==1 && substr($2,length(dir)+1) !~ /\// && $2 ~ /[.]patch$/ {print $2 "\t" $5}' "$w/snapshot" > "$w/set-members"
      while IFS="$tab" read -r patch hash; do
        order="$(cat "$w/patches/$name.count")"; order=$((order+1)); printf '%s\n' "$order" > "$w/patches/$name.count"
        number="$(printf '%08d' "$order")"
        verified_copy "$patch" "$w/patches/$name/$number.patch"
        printf 'patch\t%s\t%s\t%s\t%s\n' "$name" "$patch" "$hash" "$order" >> "$w/patches-records"
      done < "$w/set-members"
      printf 'patch-set\t%s\t%s\t%s\n' "$name" "$directory" "$(hash_file "$w/set-members")" >> "$w/sets" ;;
    exclude)
      expected="$(awk -F '\t' -v p="$name" '$1=="subject" && $2==p {print $5}' "$w/snapshot")"
      printf 'excluded\t%s\t%s\t%s\n' "$name" "$expected" "$decisions_hash" >> "$w/excluded" ;;
  esac
done < "$w/plan"
printf 'schema\tshipyard-sources/v1\nidentity\ttree-profile\tshipyard-tree/v1\n' > "$w/manifest"
printf 'identity\tsource-snapshot-sha256\t%s\nidentity\tinputs-sha256\t%s\nidentity\tdecisions-sha256\t%s\n' "$(hash_file "$w/snapshot")" "$(hash_file "$w/inputs")" "$decisions_hash" >> "$w/manifest"
encode() { printf '%s' "$1" | sh "$SELF/policy/format.sh" encode; }
while IFS="$tab" read -r name verifier pin; do
  IFS="$tab" read -r repo ref commit archive_hash < "$w/pins/$name.fields" || exit 2
  case "$verifier" in
    release-archive|release-archive-split) sh "$SELF/fetch_pinned_source.sh" --release-archive "$repo" "$ref" "$archive_hash" "$commit" "$w/publish/$name" > "$w/fetch-log" || fail 1 "verified release archive failed: $name" ;;
    github-tarball) sh "$SELF/fetch_pinned_source.sh" "$repo" "$commit" "$archive_hash" "$w/publish/$name" > "$w/fetch-log" || fail 1 "verified fetch failed: $name" ;;
    git)
      sh "$SELF/clone_pinned.sh" "$repo" "$ref" "$commit" "$w/publish/$name" > "$w/fetch-log" || fail 1 "verified clone failed: $name"
      git -C "$w/publish/$name" ls-files -s > "$w/git-files" || exit 2
      if grep -q '^160000 ' "$w/git-files"; then fail 2 'submodule inputs require explicit registered preparation'; fi
      rm -rf "$w/publish/$name/.git" ;;
  esac
  if [ "$(cat "$w/patches/$name.count")" != 0 ]; then
    sh "$SELF/apply_patches.sh" "$w/publish/$name" "$w/patches/$name" > "$w/patch-log" || fail 1 "patch operation failed: $name"
  fi
  tree_hash="$(sh "$SELF/policy/tree-digest.sh" "$w/publish/$name")" || exit 2
  pin_hash="$(hash_file "$w/pins/$name")"
  printf 'source\t%s\t%s\t%s\t%s\n' "$name" "$pin_hash" "$verifier" "$tree_hash" >> "$w/manifest"
  case "$verifier" in
    release-archive|release-archive-split)
      printf 'release-pin\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$pin" "$pin_hash" "$(encode "$repo")" "$ref" "$archive_hash" "$commit" >> "$w/manifest"
      if [ "$verifier" = release-archive-split ];then
        IFS="$tab" read -r version_path version_hash < "$w/pins/$name.version-info" || exit 2
        printf 'release-version-pin\t%s\t%s\t%s\n' "$name" "$version_path" "$version_hash" >> "$w/manifest"
      fi ;;
    *) printf 'pin\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$pin" "$pin_hash" "$(encode "$repo")" "$commit" "$archive_hash" "$(encode "$ref")" >> "$w/manifest" ;;
  esac
done < "$w/sources"
cat "$w/sets" "$w/patches-records" "$w/excluded" >> "$w/manifest"
awk -F '\t' -v d="$decisions_hash" '{print "compat-unit\t" $3 "\t" $4 "\t" d}' "$w/patches-records" >> "$w/manifest"
printf 'end\t%s\n' "$(awk 'END {print NR-1}' "$w/manifest")" >> "$w/manifest"
sh "$SELF/policy/source-inputs.sh" validate-manifest "$w/manifest" || exit 2
cp "$w/manifest" "$w/publish/.shipyard-sources.tsv" || exit 2
sh "$SELF/source-provenance.sh" --manifest "$w/manifest" --out "$w/publish/.shipyard-provenance.txt" || exit 2
sh "$SELF/policy/snapshot.sh" --root "$ROOT" --require "$INPUTS" --out "$w/final-snapshot" || exit 2
cmp -s "$w/snapshot" "$w/final-snapshot" || fail 2 'source inputs changed during preparation'
pending="$(mktemp "$MANIFEST.pending.XXXXXX")" || exit 2
cp "$w/manifest" "$pending" || exit 2
[ ! -e "$OUT" ] && [ ! -L "$OUT" ] && [ ! -e "$MANIFEST" ] && [ ! -L "$MANIFEST" ] || exit 2
mv "$w/publish" "$OUT" || exit 2
published=1
mv "$pending" "$MANIFEST" || exit 2
pending=; finished=1
printf 'prepared sources: %s\n' "$OUT"
