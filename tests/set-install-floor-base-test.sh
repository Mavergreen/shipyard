#!/bin/sh
# platform: host-agnostic
set -eu
# spec: scripts/build_component_pkg.sh -- direct fixture components model the canonical payload directory modes even under a group-writable caller umask.
umask 022
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
here="$(cd "$(dirname "$0")" && pwd)"
w="$(mktemp -d "${TMPDIR:-/tmp}/floor-base.XXXXXX")"; trap 'rm -rf "$w"' EXIT
fail() { echo "FAIL: $1"; exit 1; }
mkdir -p "$w/root/usr/local/mavergreen/x" "$w/c"; echo x > "$w/root/usr/local/mavergreen/x/f"
cat > "$w/root/usr/local/mavergreen/x/mavergreen.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>product</key><string>x</string>
  <key>identifier</key><string>dev.mavergreen.x</string>
  <key>version</key><string>1.0</string>
</dict></plist>
PLIST
SD="$(sh "$here/../scripts/fetch_stevedore.sh")" || fail "fetch_stevedore.sh failed -- the pkg block is the only gate for this seam, so it cannot be skipped"
"$SD" component --root "$w/root" --identifier dev.mavergreen.x --version 1.0 --install-location / --mtime "$SOURCE_DATE_EPOCH" --out "$w/c/x.pkg"
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out.pkg" --base-version 1.0.9 >/dev/null 2>&1 || fail "the archive must build"
"$SD" expand "$w/out.pkg" "$w/x"
[ -d "$w/x/mavergreen-base.pkg" ] || fail "the archive carries the base component"
first="$(sed -n 's/.*<line choice="\([^"]*\)".*/\1/p' "$w/x/Distribution" | grep -v '^default$' | head -1)"
[ "$first" = dev.mavergreen.base ] || fail "the base component is listed first, so its postinstall installs or upgrades the helper before the product's postinstall runs it: got $first"
grep -q 'os-version min="10.9.5"' "$w/x/Distribution" || fail "the floor is still enforced"

awk '{ n += gsub(/<line choice=/, "&"); if (gsub(/<line choice=/, "&") > 1) bad = 1 } END { exit !(n == 3 && !bad) }' "$w/x/Distribution" \
  || fail "the Distribution carries one <line choice=...> per line, so a line-oriented parse never depends on the packager reformatting it: $(grep -n 'line choice' "$w/x/Distribution")"

mkpart() {
  part_root="$w/${2%.pkg}-root"
  mkdir -p "$part_root/usr/local/mavergreen/x"
  printf 'part %s\n' "$2" > "$part_root/usr/local/mavergreen/x/${2%.pkg}"
  "$SD" component --root "${4:-$part_root}" --identifier "$1" --version 1.0 \
    --install-location "${5:-/}" --mtime "$SOURCE_DATE_EPOCH" ${3:+--scripts "$3"} --out "$w/c/$2"
}
choices() { sed -n 's/.*<line choice="\([^"]*\)".*/\1/p' "$1" | grep -v '^default$' | tr '\n' ' '; }
mkpart dev.mavergreen.x.part-2 x-2.pkg; mkpart dev.mavergreen.x.part-3 x-3.pkg
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-2.pkg" --out "$w/two.pkg" --base-version 1.0.9 > "$w/err" 2>&1 ||
  fail "an archive with two components must build: $(cat "$w/err")"
"$SD" expand "$w/two.pkg" "$w/x2"
[ "$(choices "$w/x2/Distribution")" = "dev.mavergreen.base dev.mavergreen.x dev.mavergreen.x.part-2 " ] \
  || fail "two components follow the base in the order given: $(choices "$w/x2/Distribution")"
[ -d "$w/x2/x-2.pkg" ] || fail "the part ships in the archive"
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-2.pkg" --component "$w/c/x-3.pkg" --out "$w/three.pkg" --base-version 1.0.9 > "$w/err" 2>&1 \
  || fail "an archive with three components must build: $(cat "$w/err")"
"$SD" expand "$w/three.pkg" "$w/x3"
[ "$(choices "$w/x3/Distribution")" = "dev.mavergreen.base dev.mavergreen.x dev.mavergreen.x.part-2 dev.mavergreen.x.part-3 " ] \
  || fail "three components follow the base in the order given: $(choices "$w/x3/Distribution")"

# spec: scripts/policy/explain/large-package-components.md -- only the first product component may own the installed manifest.
mkdir -p "$w/main-without-manifest" "$w/relocated-part"
printf 'main payload\n' > "$w/main-without-manifest/data"
cp "$w/root/usr/local/mavergreen/x/mavergreen.plist" "$w/relocated-part/mavergreen.plist"
"$SD" component --root "$w/main-without-manifest" --identifier dev.mavergreen.x --version 1.0 --install-location / \
  --mtime "$SOURCE_DATE_EPOCH" --out "$w/c/main-without-manifest.pkg"
mkpart dev.mavergreen.x.part-2 x-moved-manifest.pkg '' "$w/relocated-part" /usr/local/mavergreen/x
rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/main-without-manifest.pkg" \
  --component "$w/c/x-moved-manifest.pkg" --out "$w/moved-manifest.pkg" > "$w/err" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "a relocated part manifest must be refused (exit 2); got $rc"
grep -Fq 'installed product manifest must belong to dev.mavergreen.x' "$w/err" ||
  fail "the manifest ownership diagnostic must name the main component: $(cat "$w/err")"
[ ! -e "$w/moved-manifest.pkg" ] || fail 'a refused part manifest writes no output package'

mkpart dev.mavergreen.x.part-2 x-other-manifest.pkg '' "$w/relocated-part" /usr/local/mavergreen/other
rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-other-manifest.pkg" --out "$w/other-manifest.pkg" > "$w/err" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "a second product manifest in a part must be refused (exit 2); got $rc"
grep -Fq 'installed product manifest must belong to dev.mavergreen.x' "$w/err" ||
  fail "the additional manifest was not rejected for its component ownership: $(cat "$w/err")"
[ ! -e "$w/other-manifest.pkg" ] || fail 'a rejected second manifest writes no output package'

# spec: scripts/set_install_floor.sh -- different component install locations still share one installed namespace.
mkpart dev.mavergreen.x.part-2 x-conflict.pkg '' "$w/root/usr/local/mavergreen/x" /usr/local/mavergreen/x
rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-conflict.pkg" --out "$w/conflict.pkg" > "$w/err" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "overlapping installed files must be refused (exit 2); got $rc"
grep -Fq 'conflicting installed volume entry usr/local/mavergreen/x/f' "$w/err" ||
  fail "the overlap diagnostic must name the installed file: $(cat "$w/err")"
[ ! -e "$w/conflict.pkg" ] || fail "refusing an overlapping part leaves no output pkg"
cp "$w/two.pkg" "$w/conflict.pkg"
rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-conflict.pkg" --out "$w/conflict.pkg" > "$w/err" 2>&1 || rc=$?
[ "$rc" -eq 2 ] && cmp -s "$w/two.pkg" "$w/conflict.pkg" || fail "a rejected rebuild preserves the existing output"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-3.pkg" --component "$w/c/x-2.pkg" --out "$w/bad-order.pkg" >"$w/err" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "parts out of order are refused (exit 2); got $rc"
grep -q 'x-3.pkg.*expected dev.mavergreen.x.part-2' "$w/err" || fail "the refusal names the component and the identifier expected: $(cat "$w/err")"
[ ! -e "$w/bad-order.pkg" ] || fail "a refused part order writes no output pkg"

mkpart dev.mavergreen.x.extra x-extra.pkg; mkpart dev.mavergreen.xy.part-2 xy-2.pkg
for bad in x-extra.pkg xy-2.pkg; do
  rc=0
  sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
    --component "$w/c/$bad" --out "$w/bad-id.pkg" >"$w/err" 2>&1 || rc=$?
  [ "$rc" -eq 2 ] || fail "a part named other than <identifier>.part-2 is refused (exit 2): $bad got $rc"
  grep -q "$bad.*expected dev.mavergreen.x.part-2" "$w/err" || fail "the refusal names $bad and the identifier expected: $(cat "$w/err")"
  [ ! -e "$w/bad-id.pkg" ] || fail "a refused part identifier writes no output pkg"
done

mkdir -p "$w/scripts"; printf '#!/bin/sh\nexit 0\n' > "$w/scripts/postinstall"; chmod 755 "$w/scripts/postinstall"
mkpart dev.mavergreen.x.part-2 x-2s.pkg "$w/scripts"
rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --component "$w/c/x-2s.pkg" --out "$w/bad-s.pkg" >"$w/err" 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "a part carrying scripts is refused (exit 2); got $rc"
grep -q 'x-2s.pkg.*scripts' "$w/err" || fail "the refusal names the part: $(cat "$w/err")"
[ ! -e "$w/bad-s.pkg" ] || fail "a refused part with scripts writes no output pkg"

# spec: scripts/policy/explain/large-package-components.md -- publication rechecks real multipart package metadata independently of the writer.
scripts=$here/../scripts
mkdir -p "$w/layout-dist" "$w/layout-source"
printf '## Versioning\n\n- counter\n' > "$w/layout-source/INGREDIENTS.md"
layout_asset=mavericks-x-1.0.pkg
measure_layout() {
  layout_input=$1; layout_case=$2; layout_verdict=$3
  cp "$layout_input" "$w/layout-dist/$layout_asset"
  sh "$scripts/artifact-facts.sh" "$w/layout-dist" 1.0 "$w/layout-source" > "$w/$layout_case.facts" 2> "$w/err" ||
    fail "read $layout_case package facts: $(cat "$w/err")"
  layout_rc=0
  sh "$scripts/check-artifact-conformance.sh" --identity-observations "$w/$layout_case.observation" \
    < "$w/$layout_case.facts" > "$w/layout.log" 2>&1 || layout_rc=$?
  [ "$layout_rc" -le 1 ] && awk -F '\t' -v verdict="$layout_verdict" '
    $1=="result" && $2=="large-package-components" && $3==verdict {n++} END{exit n!=1}
  ' "$w/$layout_case.observation" || fail "$layout_case multipart verdict must be $layout_verdict: $(cat "$w/layout.log")"
}
measure_layout "$w/two.pkg" layout-ordered pass
measure_layout "$w/out.pkg" layout-single not-applicable
printf 'artifact\tmain\tpackage\t%s\tx86_64\t644\t-\n' "$layout_asset" > "$w/layout.inventory"
coverage=$scripts/policy/artifact-fact-coverage.awk
awk -F '\t' -f "$coverage" "$w/layout.inventory" FS=' ' "$w/layout-ordered.facts" || fail 'bind the multipart verdict to the actual part'
awk '$1!="multipart-package-layout"' "$w/layout-ordered.facts" > "$w/layout-omitted.facts"
if awk -F '\t' -f "$coverage" "$w/layout.inventory" FS=' ' "$w/layout-omitted.facts"; then fail 'coverage accepted an omitted multipart verdict'; fi

sh "$scripts/build-base-component.sh" --version 1.0.9 --out "$w/c/mavergreen-base.pkg" > "$w/err" 2>&1
repack_layout() {
  "$SD" product --distribution "$1" --package "$w/c/mavergreen-base.pkg" --package "$2" --package "$3" \
    --mtime "$SOURCE_DATE_EPOCH" --out "$4" > "$w/err" 2>&1 || fail "repack actual multipart layout: $(cat "$w/err")"
}
awk '/<line choice="dev[.]mavergreen[.]x"\// {primary=$0;next}
     {print} /<line choice="dev[.]mavergreen[.]x[.]part-2"\// {print primary}' "$w/x2/Distribution" > "$w/layout-reordered.xml"
repack_layout "$w/layout-reordered.xml" "$w/c/x.pkg" "$w/c/x-2.pkg" "$w/layout-reordered.pkg"
measure_layout "$w/layout-reordered.pkg" layout-reordered fail
grep -Fq 'component choices must order base, product, then numbered parts' "$w/layout.log" || fail 'reordered part diagnostic'
sed '/<choice id="dev[.]mavergreen[.]x[.]part-2"/s/visible="false"/visible="false" start_selected="false"/' \
  "$w/x2/Distribution" > "$w/layout-unselected.xml"
repack_layout "$w/layout-unselected.xml" "$w/c/x.pkg" "$w/c/x-2.pkg" "$w/layout-unselected.pkg"
measure_layout "$w/layout-unselected.pkg" layout-unselected fail
grep -Fq 'multipart choices must be selected and enabled' "$w/layout.log" || fail 'unselected part diagnostic'
sed 's/x-2[.]pkg/x-2s.pkg/' "$w/x2/Distribution" > "$w/layout-scripted.xml"
repack_layout "$w/layout-scripted.xml" "$w/c/x.pkg" "$w/c/x-2s.pkg" "$w/layout-scripted.pkg"
measure_layout "$w/layout-scripted.pkg" layout-scripted fail
grep -Fq 'additional part dev.mavergreen.x.part-2 carries installer scripts' "$w/layout.log" || fail 'scripted part diagnostic'
sed 's/#x[.]pkg/#main-without-manifest.pkg/;s/#x-2[.]pkg/#x-moved-manifest.pkg/' "$w/x2/Distribution" > "$w/layout-moved.xml"
repack_layout "$w/layout-moved.xml" "$w/c/main-without-manifest.pkg" "$w/c/x-moved-manifest.pkg" "$w/layout-moved.pkg"
measure_layout "$w/layout-moved.pkg" layout-moved fail
grep -Fq 'exactly one regular manifest must come from dev.mavergreen.x' "$w/layout.log" || fail 'manifest owner diagnostic'

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.base --title Base --component "$w/c/x.pkg" \
  --out "$w/out2.pkg" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--identifier dev.mavergreen.base must be refused as a usage error (exit 2), since the base is added automatically and a caller passing it as the product identifier would collide with it; got $rc"
[ ! -e "$w/out2.pkg" ] || fail "a refused --identifier dev.mavergreen.base must not write an output pkg"

mkdir -p "$w/res"; printf '<html><body>restart to finish</body></html>\n' > "$w/res/Conclusion.html"
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c.pkg" --base-version 1.0.9 --resources "$w/res" --conclusion Conclusion.html >/dev/null 2>&1 \
  || fail "an archive with a conclusion pane must build"
"$SD" expand "$w/out-c.pkg" "$w/xc"
grep -q '<conclusion file="Conclusion.html"' "$w/xc/Distribution" \
  || fail "--conclusion names the pane in the Distribution -- the only surface Installer shows after the scripts run"
[ -f "$w/xc/Resources/Conclusion.html" ] || fail "the conclusion file ships in the archive's Resources"
rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c2.pkg" --conclusion Conclusion.html >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion without --resources is a usage error (exit 2) -- the Distribution would name a file nothing ships; got $rc"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c3.pkg" --resources "$w/res" --conclusion "../Conclusion.html" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion is interpolated into the Distribution XML, so a value with a slash must be refused as a usage error; got $rc"
[ ! -e "$w/out-c3.pkg" ] || fail "a refused --conclusion must not write an output pkg"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c4.pkg" --resources "$w/res" --conclusion 'Conclusion".html' >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion is interpolated into the Distribution XML, so a value with a quote must be refused as a usage error; got $rc"
[ ! -e "$w/out-c4.pkg" ] || fail "a refused --conclusion must not write an output pkg"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c5.pkg" --resources "$w/res" --conclusion >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion given last with no value is a usage error (exit 2), not an unbound-variable crash; got $rc"
[ ! -e "$w/out-c5.pkg" ] || fail "a refused --conclusion with no value must not write an output pkg"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c6.pkg" --resources "$w/res" --conclusion 'a&b.html' >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion is interpolated into the Distribution XML, so a value with & must be refused as a usage error; got $rc"
[ ! -e "$w/out-c6.pkg" ] || fail "a refused --conclusion must not write an output pkg"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c7.pkg" --resources "$w/res" --conclusion 'a<b.html' >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion is interpolated into the Distribution XML, so a value with < must be refused as a usage error; got $rc"
[ ! -e "$w/out-c7.pkg" ] || fail "a refused --conclusion must not write an output pkg"

rc=0
sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" \
  --out "$w/out-c8.pkg" --resources "$w/res" --conclusion NoSuchFile.html >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "--conclusion naming a file absent from --resources is a usage error (exit 2), not a silently-broken pane; got $rc"
[ ! -e "$w/out-c8.pkg" ] || fail "a refused --conclusion for a missing file must not write an output pkg"

(umask 077; TMPDIR="$w/tmpa"; mkdir -p "$TMPDIR"; export TMPDIR; sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" --out "$w/seam-a.pkg" --base-version 1.0.9 >/dev/null 2>&1) || fail "the archive must build under umask 077"
(umask 022; TMPDIR="$w/tmpb-with-a-longer-name"; mkdir -p "$TMPDIR"; export TMPDIR; sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" --out "$w/seam-b.pkg" --base-version 1.0.9 >/dev/null 2>&1) || fail "the archive must build under umask 022"
cmp "$w/seam-a.pkg" "$w/seam-b.pkg" || fail "seam output ignores umask and TMPDIR"

mkdir -p "$w/res2"; cp "$w/res/Conclusion.html" "$w/res2/Conclusion.html"
for t in a b; do
  case $t in a) um=077;; b) um=022;; esac
  mkdir -p "$w/rtmp$t-xx"
  (umask $um; TMPDIR="$w/rtmp$t-xx"; export TMPDIR; sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x --title X --component "$w/c/x.pkg" --out "$w/rseam-$t.pkg" --base-version 1.0.9 --resources "$w/res2" --conclusion Conclusion.html >/dev/null 2>&1) || fail "the archive with a conclusion must build under umask $um"
done
cmp "$w/rseam-a.pkg" "$w/rseam-b.pkg" || fail "seam output with --resources and a conclusion ignores umask and TMPDIR"

# spec: scripts/policy/package-writer.sh -- nested component and archive writers share one resolved source epoch.
git init -q "$w/repo"
git -C "$w/repo" -c user.email=fixture@example.invalid -c user.name=Fixture commit --allow-empty -qm initial
mkdir "$w/bin"
REAL_GIT=$(command -v git)
EPOCH_READS="$w/epoch-reads"
export REAL_GIT EPOCH_READS
cat > "$w/bin/git" <<'GIT_SHIM'
#!/bin/sh
# spec: tests/set-install-floor-base-test.sh -- simulate HEAD advancing between the wrapper and base epoch reads.
case "$*" in
  *'log -1 --format=%ct HEAD --')
    if [ -s "$EPOCH_READS" ]; then printf '1700000001\n'; else printf '1700000000\n'; fi
    echo read >> "$EPOCH_READS"
    ;;
  *) exec "$REAL_GIT" "$@" ;;
esac
GIT_SHIM
chmod 0755 "$w/bin/git"
(
  unset SOURCE_DATE_EPOCH
  PATH="$w/bin:$PATH" MAVERICKS_ROOT="$w/repo" sh "$here/../scripts/set_install_floor.sh" --identifier dev.mavergreen.x \
    --title X --component "$w/c/x.pkg" --out "$w/resolved-epoch.pkg" --base-version 1.0.9
) > "$w/epoch-output" 2>&1 || { cat "$w/epoch-output"; fail "the wrapper must build with a checkout-derived epoch"; }
[ "$(cat "$EPOCH_READS")" = read ] || fail "the wrapper and base must share a single checkout epoch read"
cmp "$w/out.pkg" "$w/resolved-epoch.pkg" || fail "a checkout-derived epoch must give the same archive as the explicit epoch"

# spec: scripts/policy/explain/large-package-components.md -- the actual writer must refuse the aggregate boundary before publishing.
# platform: use sparse files on Linux so this fixture does not allocate 4 GiB on a Mavericks HFS+ volume.
if [ "$(uname -s)" = Linux ];then
  mkdir "$w/large"
  dd if=/dev/null of="$w/large/first" bs=1024 count=0 seek=2097152 2>/dev/null
  dd if=/dev/null of="$w/large/second" bs=1024 count=0 seek=2097152 2>/dev/null
  rc=0
  sh "$here/../scripts/build_component_pkg.sh" --root "$w/large" --identifier dev.mavergreen.x --version 1.0 \
    --install-location / --out "$w/oversize.pkg" > "$w/err" 2>&1 || rc=$?
  [ "$rc" -eq 2 ] && grep -Fq 'payload too large' "$w/err" ||
    fail "the actual component writer must refuse 4 GiB of payload: $(cat "$w/err")"
  [ ! -e "$w/oversize.pkg" ] || fail 'oversize payload published an output package'
fi

echo "PASS: set-install-floor-base"
