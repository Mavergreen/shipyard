#!/bin/sh
# platform: host-agnostic
#   usage: shared-launcher-test.sh
#          scripts/templates/shared-launcher.sh is the region every agent installer (claude-code,
#          codex-cli, pi, antigravity-cli) carries between its markers: shared_launcher (the
#          /usr/local/bin/<cmd> that prefers the account's archive, then the pkg), shared_instructions
#          (the sudo/perl O_EXCL command that creates it) and report_path (the four-way PATH ending).
#          It runs here with a stub note() and a demo product, and the paths a test cannot write
#          (/usr/local) rewritten into a scratch directory. scripts/shared-launcher-splice.sh puts it in
#          an installer and refuses anything but one begin and one end marker. Exit 0 clean, 1 on failure.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/.." && pwd)"
T="$root/scripts/templates/shared-launcher.sh"
S="$root/scripts/shared-launcher-splice.sh"
[ -f "$T" ] || { echo "FAIL: no $T"; exit 1; }
[ -f "$S" ] || { echo "FAIL: no $S"; exit 1; }
_tmp="${TMPDIR:-/tmp}"
w="$(mktemp -d "${_tmp%/}/shared-launcher-test.XXXXXX")"; trap 'rm -rf "$w"' EXIT
w="$(cd -P "$w" && pwd)"
fails=0
fail() { echo "FAIL: $*"; fails=$((fails + 1)); }

sh -n "$T" || fail "the template is not valid sh"
grep -q 'defines note()' "$T" || fail "the template must say, in one line, that the product defines note()"
first="$(sed -n 1p "$T")"; last="$(sed -n '$p' "$T")"
case "$first" in "# spec: shipyard scripts/templates/shared-launcher.sh begin"*) ;; *) fail "the template's first line must be its begin marker; got: $first" ;; esac
case "$last" in "# spec: shipyard scripts/templates/shared-launcher.sh end"*) ;; *) fail "the template's last line must be its end marker; got: $last" ;; esac
out="$(env -i PATH=/usr/bin:/bin sh -c ". '$T'" 2>&1)" || fail "sourcing the template with nothing set must succeed: $out"
[ -z "$out" ] || fail "sourcing the template must only define functions; it printed: $out"

cat > "$w/run.sh" <<EOF
set -eu
note() { printf 'NOTE: %s\n' "\$*"; }
mg_cmd=\${MG_CMD:-demo} mg_name='Demo Tool' mg_dir=demo-tool mg_repo=Mavergreen/demo-tool
mg_first_run=\${MG_FIRST_RUN-}
. '$T'
"\$@"
EOF
run() { sh "$w/run.sh" "$@"; }

# spec: scripts/templates/shared-launcher.sh shared_launcher -- the account's archive ($XDG_DATA_HOME when absolute, else ~/.local/share), then the pkg, then the install command
run shared_launcher > "$w/launcher.raw"
grep -q '^archive=\$data/demo-tool/current/bin/demo$' "$w/launcher.raw" || fail "the launcher must name the product's archive: $(cat "$w/launcher.raw")"
grep -q "curl -fsSL https://github.com/Mavergreen/demo-tool/releases/latest/download/install.sh | sh" "$w/launcher.raw" \
  || fail "the launcher must name the product's install command"
grep -q "demo: To install Demo Tool for Mavericks in this account, run" "$w/launcher.raw" || fail "the launcher must name the product"
grep -q '@[A-Z]*@' "$w/launcher.raw" && fail "the launcher kept a placeholder: $(grep '@[A-Z]*@' "$w/launcher.raw")"
sed "s#/usr/local/mavergreen/bin/#$w/pkg/bin/#" "$w/launcher.raw" > "$w/launcher"; chmod 755 "$w/launcher"
fake() { mkdir -p "$(dirname "$1")"; printf '#!/bin/sh\necho %s "$@"\n' "$2" > "$1"; chmod 755 "$1"; }
fake "$w/xdg/demo-tool/current/bin/demo" xdg-archive
fake "$w/home/.local/share/demo-tool/current/bin/demo" home-archive
launch() { env -i PATH=/usr/bin:/bin "$@" "$w/launcher" arg 2>&1; }
[ "$(launch HOME="$w/home" XDG_DATA_HOME="$w/xdg")" = "xdg-archive arg" ] || fail "an absolute XDG_DATA_HOME's archive must run first"
[ "$(launch HOME="$w/home")" = "home-archive arg" ] || fail "with no XDG_DATA_HOME, ~/.local/share's archive must run"
[ "$(launch HOME="$w/home" XDG_DATA_HOME=rel/xdg)" = "home-archive arg" ] || fail "a relative XDG_DATA_HOME must be ignored"
# spec: QUEUE 347, ruling 1 -- XDG_DATA_HOME set, the archive still under ~/.local/share from before: the pkg runs, else the install command, never silence
fake "$w/pkg/bin/demo" pkg
[ "$(launch HOME="$w/home" XDG_DATA_HOME="$w/empty")" = "pkg arg" ] || fail "an archive outside XDG_DATA_HOME must fall through to the pkg"
rm -rf "$w/pkg"
if got="$(launch HOME="$w/home" XDG_DATA_HOME="$w/empty")"; then fail "no archive at XDG_DATA_HOME and no pkg must exit nonzero"; fi
printf '%s' "$got" | grep -q 'releases/latest/download/install.sh | sh' || fail "with nothing to run the launcher must print the install command; got: $got"
if got="$(launch HOME=relative)"; then fail "no absolute HOME, XDG_DATA_HOME or pkg must exit nonzero"; fi
printf '%s' "$got" | grep -q 'To install Demo Tool' || fail "a relative HOME must give the install message; got: $got"

# spec: scripts/templates/shared-launcher.sh shared_instructions -- a command that creates /usr/local/bin/<cmd> exclusively, as root, holding the launcher
R="$w/root"; mkdir -p "$R"
instr() { env -i PATH="${P:-/usr/bin:/bin}" HOME="$w/home" MAVERGREEN_INSTALL_ROOT="$R" MG_CMD="${MG_CMD:-demo}" sh "$w/run.sh" shared_instructions; }
instr > "$w/i1"
grep -q '^NOTE: Alternatively, create /usr/local/bin/demo for all users' "$w/i1" || fail "the instructions must offer /usr/local/bin/demo: $(cat "$w/i1")"
grep -q '^NOTE: Your PATH also omits /usr/local/bin, so use /usr/local/bin/demo directly.$' "$w/i1" || fail "a PATH without /usr/local/bin must be named"
P=/usr/local/bin:/usr/bin:/bin instr > "$w/i2"
grep -q 'PATH also omits' "$w/i2" && fail "a PATH with /usr/local/bin must not be called one that omits it"
sed -n '/^sudo /,$p' "$w/i1" > "$w/cmd"
[ "$(sed -n '$p' "$w/cmd")" = DEMO ] || fail "the command's here-document must end with DEMO; got: $(sed -n '$p' "$w/cmd")"
sed -e 's/sudo //g' -e "s#/usr/local/bin#$R/usr/local/bin#g" "$w/cmd" > "$w/cmd.local"
(umask 077; sh "$w/cmd.local") || fail "the printed command (sudo dropped, the root moved) must succeed, under any umask"
run shared_launcher | cmp -s - "$R/usr/local/bin/demo" || fail "the command must write exactly the launcher"
mode="$(ls -l "$R/usr/local/bin/demo" | cut -c1-10)"
[ "$mode" = "-rwxr-xr-x" ] || fail "the launcher must be 0755; got $mode"
instr > "$w/i3"
grep -q '^NOTE: The shared /usr/local/bin/demo already exists.' "$w/i3" || fail "an identical launcher must be reported as present: $(cat "$w/i3")"
grep -q '^sudo ' "$w/i3" && fail "an identical launcher must not be offered again"
rm "$R/usr/local/bin/demo"; ln -s "$w/nowhere" "$R/usr/local/bin/demo"
instr > "$w/i4"
grep -q '^NOTE: Move the existing /usr/local/bin/demo aside first' "$w/i4" || fail "a dangling link must be named"
if sh "$w/cmd.local" 2>/dev/null; then fail "the command must refuse a dangling link (O_EXCL)"; fi
[ -L "$R/usr/local/bin/demo" ] && [ ! -e "$w/nowhere" ] || fail "the refused command must leave the link and create nothing through it"
rm "$R/usr/local/bin/demo"
MG_CMD=demo-x instr | sed -n '$p' | grep -qx 'DEMO_X' || fail "a command with a dash must end its here-document with DEMO_X"

# spec: scripts/templates/shared-launcher.sh report_path TARGET LINK SHARE -- the four-way ending: the installation is what PATH finds, or the link is left alone, or the link is off PATH
share="$w/home/.local/share/demo-tool"; target="$share/current/bin/demo"; link="$w/home/.local/bin/demo"
mkdir -p "$(dirname "$link")"; ln -sfn "$target" "$link"
rp() { env -i PATH="$1" HOME="$w/home" MAVERGREEN_INSTALL_ROOT="$R" MG_FIRST_RUN="${FR-}" sh "$w/run.sh" report_path "$target" "$link" "$share"; }
[ "$(rp "$share/current/bin:/usr/bin:/bin")" = "NOTE: done. Run demo." ] || fail "the target first on PATH must be done"
[ "$(rp "$w/home/.local/bin:/usr/bin:/bin")" = "NOTE: done. Run demo." ] || fail "the link to the target first on PATH must be done"
mkdir -p "$R/usr/local/bin"; run shared_launcher > "$R/usr/local/bin/demo"; chmod 755 "$R/usr/local/bin/demo"
[ "$(rp "$R/usr/local/bin:/usr/bin:/bin")" = "NOTE: done. Run demo." ] || fail "the shared launcher first on PATH must be done"
echo '#!/bin/sh' > "$R/usr/local/bin/demo"
rp "$R/usr/local/bin:/usr/bin:/bin" | grep -q '^NOTE: Run ~/.local/bin/demo directly' || fail "another /usr/local/bin/demo first on PATH must not be done"
rm "$R/usr/local/bin/demo"
got="$(rp /usr/bin:/bin)"
printf '%s\n' "$got" | grep -q '^NOTE: Run ~/.local/bin/demo directly, or put it first in this shell with$' || fail "a link off PATH must say so: $got"
printf '%s\n' "$got" | grep -qx 'export PATH="$HOME/.local/bin:$PATH"' || fail "a link off PATH must print the export: $got"
printf '%s\n' "$got" | grep -q '^NOTE: Alternatively, create /usr/local/bin/demo' || fail "a link off PATH must offer the shared launcher: $got"
FR="Its first run downloads Demo." got="$(rp "$share/current/bin:/usr/bin:/bin")"
[ "$got" = "$(printf 'NOTE: done. Run demo.\nNOTE: Its first run downloads Demo.')" ] || fail "mg_first_run must follow the ending: $got"
ln -sfn "$w/elsewhere" "$link"
got="$(rp /usr/bin:/bin)"
printf '%s\n' "$got" | grep -q "^NOTE: Leaving $link alone. Put this installation first in this shell with$" || fail "a link elsewhere must be left alone: $got"
printf '%s\n' "$got" | grep -q "^NOTE: Run '$target'$" || fail "a link elsewhere must name the target: $got"
q="$w/it's"; mkdir -p "$q/current/bin"
line="$(env -i PATH=/usr/bin:/bin HOME="$w/home" MAVERGREEN_INSTALL_ROOT="$R" sh "$w/run.sh" report_path "$q/current/bin/demo" "$link" "$q" | grep '^export PATH=')"
got="$(env -i PATH=/usr/bin:/bin sh -c "$line; printf '%s' \"\$PATH\"")"
[ "$got" = "$q/current/bin:/usr/bin:/bin" ] || fail "a share with a quote must give a working export; got: $got"

# spec: scripts/shared-launcher-splice.sh FILE -- the region between one begin and one end marker becomes the template; anything else is refused
B="$first"; E="$last"
printf '#!/bin/sh\nbefore\n%s\nold region\n%s\nafter\n' "$B" "$E" > "$w/inst.sh"; chmod 750 "$w/inst.sh"
sh "$S" "$w/inst.sh" || fail "a file with one region must splice"
{ printf '#!/bin/sh\nbefore\n'; cat "$T"; printf 'after\n'; } | cmp -s - "$w/inst.sh" || fail "the splice must replace exactly the region: $(diff "$w/inst.sh" "$T" | head -5)"
[ "$(ls -l "$w/inst.sh" | cut -c1-10)" = "-rwxr-x---" ] || fail "the splice must keep the file's mode"
{ cat "$T"; printf 'tail\n'; } > "$w/top.sh"; sh "$S" "$w/top.sh" || fail "a region on line 1 must splice"
{ cat "$T"; printf 'tail\n'; } | cmp -s - "$w/top.sh" || fail "a region on line 1 must not gain a line: $(head -2 "$w/top.sh")"
cp "$w/inst.sh" "$w/once"; sh "$S" "$w/inst.sh" && cmp -s "$w/once" "$w/inst.sh" || fail "a second splice must change nothing"
refuse() {
  printf '%s\n' "$2" | tr '|' '\n' | sed -e "s|^BEGIN\$|$B|" -e "s|^END\$|$E|" > "$w/bad.sh"; cp "$w/bad.sh" "$w/bad.orig"
  if msg="$(sh "$S" "$w/bad.sh" 2>&1)"; then fail "$1 must be refused"; fi
  printf '%s' "$msg" | grep -q "$3" || fail "$1 must say '$3'; got: $msg"
  cmp -s "$w/bad.sh" "$w/bad.orig" || fail "$1 must leave the file unchanged"
}
refuse "a missing end marker" 'a|BEGIN|b' 'no end marker'
refuse "two begin markers" 'BEGIN|BEGIN|x|END' 'more than one begin marker'
refuse "no markers" 'a|b' 'no begin marker'
refuse "an end before the begin" 'END|BEGIN' 'end marker before'
refuse "two end markers" 'BEGIN|END|END' 'more than one end marker'
if sh "$S" "$w/absent.sh" 2>/dev/null; then fail "a missing file must be refused"; fi
if sh "$S" 2>/dev/null; then fail "no argument must be refused"; fi

[ "$fails" -eq 0 ] || { echo "shared-launcher-test: $fails failure(s)"; exit 1; }
echo "shared-launcher-test: ok"
