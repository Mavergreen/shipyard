#!/bin/sh
# 10.9 guest only. Real fd .51 -> .52 upgrade with the candidate base postinstall.
set -u
[ "$(id -un)" = vagrant ] && [ "$(sw_vers -productVersion | cut -d. -f1,2)" = 10.9 ] || { echo "not the guest" >&2; exit 2; }
OLD=pkgs/fd-10.5.0-mavericks.51.pkg; REL=pkgs/fd-10.5.0-mavericks.52.pkg; NEW=/tmp/fd-52-candidate-base.pkg
H=/usr/local/bin/mavergreen; M=/usr/local/mavergreen/.base/installed-version; P=/usr/local/mavergreen/fd
sh swap-base.sh "$REL" base-postinstall.sh "$NEW" || exit 2
shasum -a 256 "$OLD" "$REL" "$NEW"
state() {
  echo "--- STATE $1"
  echo "fd on PATH dir: $(ls -l /usr/local/mavergreen/bin/fd 2>&1)"
  /usr/local/mavergreen/bin/fd --version; echo "fd --version rc=$?"
  echo "fd prefix: $(ls "$P" 2>&1 | tr '\n' ' ')"
  echo "fd manifest version: $(/usr/libexec/PlistBuddy -c 'Print :version' "$P/mavergreen.plist" 2>&1)"
  echo "updater app: $(ls -d '/Library/Application Support/Mavergreen/fd-updater.app' 2>&1)"
  echo "helper: $(sed -n 's/^MAVERGREEN_VERSION=//p' "$H" 2>&1)"
  echo "marker: $(cat "$M" 2>&1)"
  echo ".base: $(ls /usr/local/mavergreen/.base 2>&1 | tr '\n' ' ')"
  for r in dev.mavergreen.fd dev.mavergreen.base; do echo "receipt $r: $(pkgutil --pkg-info "$r" 2>&1 | sed -n 's/^version: //p')"; done
}
inst() {
  n=$(wc -l < /var/log/install.log)
  sudo installer -verboseR -pkg "$1" -target /; rc=$?
  echo "INSTALLER_EXIT $2 = $rc"
  echo "--- install.log $2"; sleep 1
  sudo tail -n +$((n + 1)) /var/log/install.log | grep -vE 'Registered bundle|Touched bundle' | tail -n 90
}
setup() {  # a working released fd .51, then a newer helper and marker content $1
  sudo rm -rf "$P" /usr/local/mavergreen/bin/fd "$H" /usr/local/mavergreen/.base '/Library/Application Support/Mavergreen/fd-updater.app'
  for r in dev.mavergreen.fd dev.mavergreen.base; do sudo pkgutil --forget "$r" >/dev/null 2>&1; done
  sudo installer -pkg "$OLD" -target / >/dev/null || { echo "SETUP FAILED"; exit 2; }
  sed 's/^MAVERGREEN_VERSION="[0-9.]*"$/MAVERGREEN_VERSION="9.0.0"/' "$H" > /tmp/h9
  grep -q '^MAVERGREEN_VERSION="9.0.0"$' /tmp/h9 || { echo "SETUP FAILED: stamp"; exit 2; }
  sudo cp /tmp/h9 "$H"; sudo chmod 755 "$H"
  printf '%s\n' "$1" | sudo tee "$M" >/dev/null
  /usr/local/mavergreen/bin/fd --version >/dev/null || { echo "SETUP FAILED: fd .51 does not run"; exit 2; }
}
echo "######## A control: candidate base, newer helper, good marker"
setup 9.0.0; state A-before; inst "$NEW" A; state A-after
echo "######## B candidate base, newer helper, malformed marker"
setup 'garbage!'; state B-before; inst "$NEW" B; state B-after
echo "######## B2 retry after the marker is removed"
sudo rm -f "$M"; inst "$NEW" B2; state B2-after
echo "######## C released base, newer helper, malformed marker"
setup 'garbage!'; state C-before; inst "$REL" C; state C-after
echo "######## D candidate, older helper, a directory at paths.d/mavergreen"
setup 9.0.0; sed 's/^MAVERGREEN_VERSION="[0-9.]*"$/MAVERGREEN_VERSION="1.0.1"/' /tmp/h9 | sudo tee "$H" >/dev/null; echo 1.0.1 | sudo tee "$M" >/dev/null
sudo rm -f /etc/paths.d/mavergreen; sudo mkdir /etc/paths.d/mavergreen
state D-before; inst "$NEW" D; state D-after; sudo rmdir /etc/paths.d/mavergreen
echo "######## E candidate repairs a stale marker, then the released base must not downgrade"
setup 1.0.9; state E-before; inst "$NEW" E; state E-after; inst "$REL" E2; state E2-after
echo "ALL SCENARIOS RAN"
