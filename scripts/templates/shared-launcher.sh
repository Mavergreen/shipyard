# spec: shipyard scripts/templates/shared-launcher.sh begin -- the shared-launcher region; change the template, then run "sh $SHIPYARD_SCRIPTS/shared-launcher-splice.sh <this file>", never edit it here
# spec: shipyard tests/shared-launcher-test.sh -- the product defines note() and sets mg_cmd, mg_name, mg_dir and mg_repo (mg_first_run optional) before calling these.
shared_launcher() {
  sed -e "s|@CMD@|$mg_cmd|g" -e "s|@NAME@|$mg_name|g" -e "s|@DIR@|$mg_dir|g" -e "s|@REPO@|$mg_repo|g" <<'LAUNCHER'
#!/bin/sh
case ${XDG_DATA_HOME-} in
  /*) data=$XDG_DATA_HOME ;;
  *) case ${HOME-} in /*) data=$HOME/.local/share ;; *) data= ;; esac ;;
esac
archive=$data/@DIR@/current/bin/@CMD@
if [ -n "$data" ] && [ -f "$archive" ] && [ -x "$archive" ]; then
  exec "$archive" "$@"
fi
pkg=/usr/local/mavergreen/bin/@CMD@
if [ -f "$pkg" ] && [ -x "$pkg" ]; then exec "$pkg" "$@"; fi
echo '@CMD@: To install @NAME@ for Mavericks in this account, run' >&2
echo 'curl -fsSL https://github.com/@REPO@/releases/latest/download/install.sh | sh' >&2
exit 1
LAUNCHER
}

shared_instructions() {
  shared="${MAVERGREEN_INSTALL_ROOT-}/usr/local/bin/$mg_cmd"
  if [ -f "$shared" ] && [ -x "$shared" ] && shared_launcher | cmp -s - "$shared"; then
    note "The shared /usr/local/bin/$mg_cmd already exists. It prefers the current account’s standalone install over the package."
    return
  fi
  note "Alternatively, create /usr/local/bin/$mg_cmd for all users. It runs the current account’s standalone install or falls back to the system package."
  case ":$PATH:" in
    *:/usr/local/bin:*) ;;
    *) note "Your PATH also omits /usr/local/bin, so use /usr/local/bin/$mg_cmd directly." ;;
  esac
  if [ -e "$shared" ] || [ -L "$shared" ]; then
    note "Move the existing /usr/local/bin/$mg_cmd aside first if you intend to replace it."
  fi
  # spec: shipyard tests/shared-launcher-test.sh -- create the destination exclusively, including when an existing link is dangling.
  mg_end="$(printf '%s' "$mg_cmd" | tr '[:lower:]-' '[:upper:]_')"
  sed -e "s|@CMD@|$mg_cmd|g" -e "s|@END@|$mg_end|g" <<'COMMAND'
sudo /bin/mkdir -p /usr/local/bin && sudo /usr/bin/perl -MFcntl=:DEFAULT -e '
  umask 022;
  sysopen(F, "/usr/local/bin/@CMD@", O_WRONLY|O_CREAT|O_EXCL, 0755) or die "$!\n";
  print F <STDIN> or die "$!\n";
  close F or die "$!\n";
' <<'@END@'
COMMAND
  shared_launcher
  printf '%s\n' "$mg_end"
}

# spec: shipyard tests/shared-launcher-test.sh -- report_path TARGET LINK SHARE: done when PATH finds the installation, its link or the shared launcher; else the link left alone, or off PATH.
report_path() {
  selected="$(command -v "$mg_cmd" || :)"
  if [ "$selected" = "$1" ] || { [ "$selected" = "$2" ] && [ "$(readlink "$2" 2>/dev/null || :)" = "$1" ]; } ||
    { [ "$selected" = "${MAVERGREEN_INSTALL_ROOT-}/usr/local/bin/$mg_cmd" ] && shared_launcher | cmp -s - "$selected"; }; then
    note "done. Run $mg_cmd."
  elif [ "$(readlink "$2" 2>/dev/null || :)" != "$1" ]; then
    note "Leaving $2 alone. Put this installation first in this shell with"
    printf '%s\n' "export PATH='$(printf '%s' "$3/current/bin" | sed "s/'/'\\\\''/g")':\"\$PATH\""
    shared_instructions
    note "Run '$(printf '%s' "$1" | sed "s/'/'\\\\''/g")'"
  else
    note "Run ~/.local/bin/$mg_cmd directly, or put it first in this shell with"
    printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"'
    shared_instructions
  fi
  [ -z "${mg_first_run-}" ] || note "$mg_first_run"
}
# spec: shipyard scripts/templates/shared-launcher.sh end
