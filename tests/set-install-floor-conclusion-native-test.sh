#!/bin/sh
# platform: macOS-only -- read-only Installer RestartAction metadata queries on native 10.9; never installs a package
# spec: scripts/set_install_floor.sh header -- native 10.9 queries read static metadata; opposing
#       script returns document that this CLI query does not evaluate onConclusionScript.
set -eu
[ "$(uname -s)" = Darwin ] || { echo 'needs native macOS Installer'; exit 77; }
case "$(sw_vers -productVersion)" in 10.9|10.9.*) ;; *) echo 'requires native 10.9 query behavior'; exit 77;; esac
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
FLOOR=${FLOOR_TEST_SCRIPT:-$ROOT/scripts/set_install_floor.sh}
T=$(mktemp -d "${TMPDIR:-/tmp}/floor-conclusion-native.XXXXXX")
trap 'rm -rf "$T"' EXIT
SOURCE_DATE_EPOCH=1700000000; export SOURCE_DATE_EPOCH
SD=$(sh "$ROOT/scripts/fetch_stevedore.sh")
fail() { echo "FAIL: $*" >&2; exit 1; }
mkdir -p "$T/root/usr/local/mavergreen/conclusion" "$T/scripts"
printf fixture > "$T/root/usr/local/mavergreen/conclusion/file"
printf '#!/bin/sh\ntouch "%s/INSTALLATION-MUST-NOT-RUN"\n' "$T" > "$T/scripts/postinstall"
chmod +x "$T/scripts/postinstall"
"$SD" component --root "$T/root" --scripts "$T/scripts" --identifier dev.mavergreen.conclusion --version 1.0 --install-location / --mtime "$SOURCE_DATE_EPOCH" --out "$T/main.pkg"
n=0
query() {
  want=$1; shift; n=$((n + 1))
  sh "$FLOOR" --identifier dev.mavergreen.conclusion --title Conclusion --component "$T/main.pkg" --base-version 1.0.9 --out "$T/query-$n.pkg" "$@" >"$T/build.log" 2>&1 || { cat "$T/build.log" >&2; fail 'query fixture build'; }
  got=$(/usr/sbin/installer -query RestartAction -pkg "$T/query-$n.pkg" 2>"$T/query.log") || { cat "$T/query.log" >&2; fail 'Installer metadata query'; }
  [ "$got" = "$want" ] || { cat "$T/query.log" >&2; fail "Installer returned '$got', expected '$want'"; }
  [ ! -e "$T/INSTALLATION-MUST-NOT-RUN" ] || fail 'Installer ran component postinstall'
  printf 'PASS: native query %s -> %s\n' "$n" "$got"
}
for action in RequireRestart RecommendRestart RequireLogout None; do query "$action" --on-conclusion "$action"; done
query None
for action in None RequireRestart RequireLogout RecommendRestart; do
  printf 'return "%s";\n' "$action" > "$T/constant.js"
  query RequireRestart --on-conclusion RequireRestart --on-conclusion-script "$T/constant.js"
done
cat > "$T/dynamic.js" <<'JS'
if (system.compareVersions(system.version.ProductVersion, "10.9") >= 0 &&
    system.compareVersions(system.version.ProductVersion, "10.10") < 0) {
    return "RequireLogout";
}
return "RequireRestart";
JS
query None --on-conclusion None --on-conclusion-script "$T/dynamic.js"
printf 'try { throw new Error("fixture"); } catch (e) { return "RequireRestart"; }\n' > "$T/catch.js"
query None --on-conclusion None --on-conclusion-script "$T/catch.js"
echo 'PASS: native Installer queried static metadata only; conclusion JS was not evaluated and no component script ran'
