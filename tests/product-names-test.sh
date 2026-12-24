#!/bin/sh
# platform: host-agnostic
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/product-name.sh"
fail() { echo "FAIL: $1"; exit 1; }

sh "$S" check || fail "the committed registry must be valid"
[ "$(sh "$S" identifier shipyard)" = dev.mavergreen.mavericks-shipyard ] \
  || fail "shipyard must be registered to the pkg identifier its receipt carries"
[ "$(sh "$S" identifier node24)" = dev.mavergreen.nodejs.node24 ] \
  || fail "node24 must be registered to the pkg identifier its receipt carries"
[ "$(sh "$S" feed paseo)" = https://github.com/Mavergreen/paseo/releases/latest/download/paseo.xml ] ||
  fail "Paseo updater must read the family release feed"
for product in brotli libpng harfbuzz freetype openal-soft shaderc minecraft curl paseo; do
  [ "$(sh "$S" identifier "$product")" = "dev.mavergreen.$product" ] || fail "$product package identifier"
  [ "$(sh "$S" repo "$product")" = "$product" ] || fail "$product repository"
done
sh "$S" identifier no-such-product >/dev/null && fail "an unregistered name must exit non-zero"

[ "$(sh "$S" repo go126)" = golang-126 ] && [ "$(sh "$S" repo go126-cross)" = golang-126 ] \
  || fail "a line's native and cross products live in one repo, named <product>-<line>"
[ "$(sh "$S" repo trackpad2)" = magic-trackpad2 ] || fail "a short name need not be its repo's name"
[ "$(sh "$S" shorts golang-126 | tr '\n' ' ')" = 'go126 go126-cross ' ] \
  || fail "shorts lists every short name one repo ships, in registry order"
sh "$S" shorts golang >/dev/null 2>&1 && fail "a repo the registry does not name ships no short name"
[ "$(sh "$S" updater-bundle-id go126)" = dev.mavergreen.golang.go126.updater ] \
  || fail "an updater's bundle id is its pkg identifier plus .updater"
[ "$(sh "$S" agent-label clang22-cross)" = dev.mavergreen.clang.clang22-cross-updatecheck ] \
  || fail "an update-check job's label is its pkg identifier plus -updatecheck"
[ "$(sh "$S" updater-app shipyard)" = 'Library/Application Support/Mavergreen/shipyard-updater.app' ] \
  || fail "an updater is <short name>-updater.app, so two lines never install the same one"
[ "$(sh "$S" feed go126-cross)" = https://github.com/Mavergreen/golang-126/releases/latest/download/go126-cross.xml ] \
  || fail "a feed is <short name>.xml on its repo's latest release"
[ "$(sh "$S" feed trackpad2)" = https://github.com/Mavergreen/magic-trackpad2/releases/latest/download/trackpad2.xml ] \
  || fail "a feed is named for the short name, and served from the registered repo"
[ "$(sh "$S" identifier iterm2)" = dev.mavergreen.iterm2 ] && [ "$(sh "$S" repo iterm2)" = iterm2 ] \
  || fail "iterm2 is registered: its updater bundle id is derived here (iTerm2 plan C0)"
[ "$(sh "$S" updater-bundle-id iterm2)" = dev.mavergreen.iterm2.updater ] \
  || fail "the iTerm2 updater bundle id is dev.mavergreen.iterm2.updater"
[ "$(sh "$S" updater-app iterm2)" = 'Library/Application Support/Mavergreen/iterm2-updater.app' ] \
  || fail "the iTerm2 updater app is iterm2-updater.app"
[ "$(sh "$S" feed recaulk)" = https://github.com/Mavergreen/recaulk/releases/latest/download/recaulk.xml ] \
  || fail "recaulk is registered, and its feed is recaulk.xml on its repo's latest release"
sh "$S" identifier legacysupport >/dev/null 2>&1 \
  && fail "legacysupport is retired: Recaulk replaced it in the registry"
[ "$(sh "$S" shorts clang-22 | tr '\n' ' ')" = 'clang22 clang22-cross libcxx22 ' ] \
  || fail "clang-22 ships the toolchain, its cross variant and the C++ runtime"
[ "$(sh "$S" feed libcxx22)" = https://github.com/Mavergreen/clang-22/releases/latest/download/libcxx22.xml ] \
  || fail "libcxx22's feed is libcxx22.xml on clang-22's latest release"
[ "$(sh "$S" identifier libcxx22)" = dev.mavergreen.clang.libcxx22 ] \
  || fail "libcxx22 is identified dev.mavergreen.clang.libcxx22"
[ "$(sh "$S" agent-label libcxx22)" = dev.mavergreen.clang.libcxx22-updatecheck ] \
  || fail "libcxx22's update-check label is its identifier plus -updatecheck"
[ "$(sh "$S" identifier icu)" = dev.mavergreen.icu ] || fail "icu is identified dev.mavergreen.icu"
[ "$(sh "$S" feed icu)" = https://github.com/Mavergreen/icu/releases/latest/download/icu.xml ] \
  || fail "icu's feed is icu.xml on its repo's latest release"
[ "$(sh "$S" identifier cmake)" = dev.mavergreen.cmake ] || fail "cmake is identified dev.mavergreen.cmake"
[ "$(sh "$S" repo cmake)" = cmake ] || fail "cmake lives in the cmake repo"
[ "$(sh "$S" identifier remill)" = dev.mavergreen.remill ] && [ "$(sh "$S" repo remill)" = remill ] \
  || fail "remill is registered to the remill repo, whose host archives are judged as its own"
[ "$(sh "$S" feed cmake)" = https://github.com/Mavergreen/cmake/releases/latest/download/cmake.xml ] \
  || fail "cmake's feed is cmake.xml on its repo's latest release"
[ "$(sh "$S" updater-bundle-id cmake)" = dev.mavergreen.cmake.updater ] \
  || fail "cmake's updater bundle id is its identifier plus .updater"
for q in repo updater-bundle-id agent-label updater-app feed; do
  sh "$S" "$q" no-such-product >/dev/null 2>&1 && fail "$q of an unregistered name must exit non-zero"
done
[ "$(sh "$S" provisioner sdk10-9)" = 'longboat sdk install 10.9' ] \
  || fail "sdk10-9 is provisioned by running longboat, not by installing a release pkg"
for v in $(sh -c '. "$1/sdk-pins.sh"; shipyard_sdk_versions' x "$here/../scripts"); do
  n="$(sh -c '. "$1/sdk-pins.sh"; shipyard_sdk_short "$2"' x "$here/../scripts" "$v")"
  [ "$(sh "$S" identifier "$n")" = "dev.mavergreen.longboat.$n" ] && [ "$(sh "$S" repo "$n")" = longboat ] \
    || fail "SDK $v is registered as $n, the name shipyard_sdk_short gives it, shipped by longboat"
done
sh "$S" identifier sdk261 >/dev/null 2>&1 && fail "sdk261 was never released, so sdk26-1 replaces it outright"
[ "$(sh "$S" provisioner sdk109)" = 'longboat sdk install 10.9 --as sdk109' ] \
  || fail "sdk109 is still provisioned by longboat, under its own registered name"
sh "$S" provisioner longboat >/dev/null 2>&1 && fail "a product with no provisioner must exit 1"
sh "$S" provisioner no-such-product >/dev/null 2>&1 && fail "an unregistered name has no provisioner"
rc=0; sh "$S" provisioner >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] || fail "provisioner with no name is a usage error, exit 2: rc $rc"

w="$(mktemp -d "${TMPDIR:-/tmp}/product-names.XXXXXX")"; trap 'rm -rf "$w"' EXIT
printf 'a dev.mavergreen.a r\na dev.mavergreen.b r\n' > "$w/dup-name"
MAVERGREEN_PRODUCT_NAMES="$w/dup-name" sh "$S" check 2>/dev/null \
  && fail "two identifiers under one short name must be refused -- the name is what people type"
printf 'a dev.mavergreen.a r\nb dev.mavergreen.a r\n' > "$w/dup-id"
MAVERGREEN_PRODUCT_NAMES="$w/dup-id" sh "$S" check 2>/dev/null \
  && fail "one identifier under two names must be refused -- a receipt has one tree"
printf 'Go126 dev.mavergreen.golang.go126 golang-126\n' > "$w/bad"
MAVERGREEN_PRODUCT_NAMES="$w/bad" sh "$S" check 2>/dev/null \
  && fail "a name outside [a-z0-9-] must be refused -- it becomes a path in a preinstall's rm -rf"
for r in var bin sbin share mavergreen system-replace base; do
  printf '%s dev.mavergreen.%s-x r\n' "$r" "$r" > "$w/reserved"
  MAVERGREEN_PRODUCT_NAMES="$w/reserved" sh "$S" check 2>/dev/null \
    && fail "short name '$r' must be refused -- the install layout reserves it (the link farm, var/, the helper and its base component)"
done
printf 'x dev.mavergreen.base r\n' > "$w/base-id"
MAVERGREEN_PRODUCT_NAMES="$w/base-id" sh "$S" check 2>/dev/null \
  && fail "identifier dev.mavergreen.base must be refused -- it is the helper component every archive carries"
printf 'a dev.mavergreen.a\n' > "$w/two-col"
MAVERGREEN_PRODUCT_NAMES="$w/two-col" sh "$S" check 2>/dev/null \
  && fail "a row with no repo must be refused -- every feed URL is derived from it"
printf 'a dev.mavergreen.a Bad_Repo\n' > "$w/bad-repo"
MAVERGREEN_PRODUCT_NAMES="$w/bad-repo" sh "$S" check 2>/dev/null \
  && fail "a repo outside [a-z0-9-] must be refused -- it becomes part of every feed URL"
printf 'go127 dev.mavergreen.go127 golang-127\n' > "$w/lined-id"
MAVERGREEN_PRODUCT_NAMES="$w/lined-id" sh "$S" check 2>/dev/null \
  && fail "a product in a line repo is identified dev.mavergreen.<product>.<short name>"
printf '# none\n' > "$w/no-prov"
printf '# none\n' > "$w/no-up"; MAVERGREEN_UPSTREAM_PATHS="$w/no-up"; export MAVERGREEN_UPSTREAM_PATHS
printf '# comment\n\ngo127 dev.mavergreen.golang.go127 golang-127\nx dev.mavergreen.x one\ny dev.mavergreen.y one\n' > "$w/good"
MAVERGREEN_PRODUCT_NAMES="$w/good" MAVERGREEN_PRODUCT_PROVISIONERS="$w/no-prov" sh "$S" check \
  || fail "comments, blank lines, a lined identifier and many short names in one repo are all allowed"
printf 'var dev.mavergreen.var-x v\n-x dev.mavergreen.dash d\nBad dev.mavergreen.bad b\n' > "$w/unsafe"
for n in var -x Bad; do
  for q in identifier repo feed updater-app; do
    MAVERGREEN_PRODUCT_NAMES="$w/unsafe" sh "$S" "$q" "$n" >/dev/null 2>&1 \
      && fail "$q must refuse '$n' even when a hand-edited registry lists it"
  done
done

printf 'x dev.mavergreen.base r\nb dev.mavergreen.b Bad_Repo\n' > "$w/unsafe-row"
for q in identifier repo updater-bundle-id agent-label updater-app feed; do
  MAVERGREEN_PRODUCT_NAMES="$w/unsafe-row" sh "$S" "$q" x >/dev/null 2>&1 \
    && fail "$q must refuse a row carrying dev.mavergreen.base -- that is the helper component, not a product"
done
MAVERGREEN_PRODUCT_NAMES="$w/unsafe-row" sh "$S" shorts r >/dev/null 2>&1 \
  && fail "shorts must not name a row carrying dev.mavergreen.base"
for q in repo feed; do
  MAVERGREEN_PRODUCT_NAMES="$w/unsafe-row" sh "$S" "$q" b >/dev/null 2>&1 \
    && fail "$q must refuse a repo outside [a-z0-9-] even when a hand-edited registry lists it"
done
for q in repo feed; do
  rc=0; err="$(MAVERGREEN_PRODUCT_NAMES="$w/unsafe-row" sh "$S" "$q" b 2>&1 >/dev/null)" || rc=$?
  [ "$rc" -eq 2 ] && [ -n "$err" ] \
    || fail "$q of a registered name whose row is malformed must exit 2 and say why -- exit 1 means not registered: rc $rc [$err]"
  rc=0; err="$(MAVERGREEN_PRODUCT_NAMES="$w/two-col" sh "$S" "$q" a 2>&1 >/dev/null)" || rc=$?
  [ "$rc" -eq 2 ] && [ -n "$err" ] \
    || fail "$q of a registered name whose row has no repo must exit 2 and say why: rc $rc [$err]"
done

printf 'sdk10-9 longboat sdk install 10.9\n' > "$w/prov-good"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/prov-good" sh "$S" check || fail "the committed provisioner row is valid"
printf 'sdk10-9 nosuchprovider sdk install 10.9\n' > "$w/prov-bad-provider"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/prov-bad-provider" sh "$S" check 2>/dev/null \
  && fail "a provisioner whose provider is not a registered short name must be refused"
printf 'nosuchproduct longboat sdk install 10.9\n' > "$w/prov-bad-short"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/prov-bad-short" sh "$S" check 2>/dev/null \
  && fail "a provisioner for an unregistered product must be refused"
printf 'sdk10-9\n' > "$w/prov-no-cmd"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/prov-no-cmd" sh "$S" check 2>/dev/null \
  && fail "a provisioner row with no command must be refused"
printf 'sdk10-9 longboat a\nsdk10-9 longboat b\n' > "$w/prov-dup"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/prov-dup" sh "$S" check 2>/dev/null \
  && fail "two provisioners for one product must be refused"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/prov-no-cmd" sh "$S" provisioner sdk10-9 >/dev/null 2>&1 \
  && fail "a provisioner row with no command must not answer"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/absent" sh "$S" provisioner sdk10-9 >/dev/null 2>&1 \
  && fail "a missing provisioner file must fail, not read as empty"
MAVERGREEN_PRODUCT_PROVISIONERS="$w/absent" sh "$S" check >/dev/null 2>&1 \
  && fail "check must fail when the provisioner file is missing"

printf 'foo-cross dev.mavergreen.foo-cross foo\n' > "$w/new-cross"
err="$(MAVERGREEN_PRODUCT_NAMES="$w/new-cross" MAVERGREEN_PRODUCT_PROVISIONERS="$w/no-prov" sh "$S" check 2>&1 >/dev/null)" \
  && fail "a new *-cross short name must be refused -- one toolchain targets every arch"
case "$err" in
  *"product-names: foo-cross: a product is never named *-cross; one toolchain targets every arch (see the conventions skill, \"The toolchain\")"*) ;;
  *) fail "the refusal must name the product and the rule: [$err]" ;;
esac
printf 'rust-cross dev.mavergreen.rust.rust-cross rust\n' > "$w/listed-cross"
MAVERGREEN_PRODUCT_NAMES="$w/listed-cross" MAVERGREEN_PRODUCT_PROVISIONERS="$w/no-prov" sh "$S" check \
  || fail "a *-cross name the retiring list holds stays registered until its family merges"
printf '# none\n' > "$w/empty-retiring"
MAVERGREEN_RETIRING_CROSS_NAMES="$w/empty-retiring" MAVERGREEN_PRODUCT_NAMES="$w/listed-cross" MAVERGREEN_PRODUCT_PROVISIONERS="$w/no-prov" sh "$S" check 2>/dev/null \
  && fail "with the retiring list empty, every *-cross name is refused"
RET="$here/../scripts/retiring-cross-names"
[ -f "$RET" ] || fail "scripts/retiring-cross-names must exist"
stale=0
retiring="$(sed -e '/^[[:space:]]*#/d' -e '/^[[:space:]]*$/d' "$RET")" || fail "cannot read $RET"
for n in $retiring; do
  sh "$S" identifier "$n" >/dev/null 2>&1 || { echo "FAIL: retiring-cross-names lists $n, which is no longer registered: drop it"; stale=1; }
done
[ "$stale" -eq 0 ] || exit 1

missing_registry() {
  err="$(MAVERGREEN_PRODUCT_NAMES="$w/absent" sh "$S" "$@" 2>&1 >/dev/null)" \
    && fail "$1 must fail when the registry is missing, not read it as empty"
  [ -n "$err" ] || fail "$1 must say why when the registry is missing"
}
missing_registry check
missing_registry identifier shipyard
missing_registry shorts shipyard
echo "PASS: product-names"
