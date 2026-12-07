#!/bin/sh
# platform: host-agnostic
#   usage: pin_config_h.sh CONFIG_H MACRO=VALUE|MACRO=undef...
#          Pins macros in an autoconf config.h after configure wrote it: MACRO=VALUE makes the line
#          `#define MACRO VALUE`, MACRO=undef makes it `/* #undef MACRO */`, whichever of those two forms
#          configure wrote. A macro configure did not write in either form fails the whole call (exit 1)
#          and leaves CONFIG_H as it was, so a pin outlives no change of configure's. MACRO is a C
#          identifier; VALUE is one line. CONFIG_H is rewritten whole, never partly. Exit 2 on a usage error.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A Linux move of an autoconf
#       product" -- a cross configure guesses its run-time checks silently; the product pins what a native
#       10.9 configure decides (openssh's pin_config_h, lifted here)
set -eu
die() { echo "pin_config_h: $*" >&2; exit "${2:-1}"; }
[ "$#" -ge 2 ] || die "usage: pin_config_h.sh CONFIG_H MACRO=VALUE|MACRO=undef..." 2
h=$1; shift
[ -f "$h" ] && [ ! -h "$h" ] || die "$h is not a regular file"
nl='
'
for p in "$@"; do
  case "$p" in *=*) ;; *) die "'$p' is not MACRO=VALUE or MACRO=undef" 2 ;; esac
  m=${p%%=*}
  case "$m" in ''|[0-9]*|*[!A-Za-z0-9_]*) die "'$m' is not a C identifier" 2 ;; esac
  case "$p" in *"$nl"*) die "the value for $m holds a newline" 2 ;; esac
done
tmp=$(mktemp "$h.pin.XXXXXX")   # platform: 10.9 BSD mktemp requires a template
trap 'rm -f "$tmp" "$tmp.next"' EXIT
cp "$h" "$tmp"
for p in "$@"; do
  m=${p%%=*}; v=${p#*=}
  grep -Eq "^(#define $m( |\$)|/\\* #undef $m \\*/\$)" "$tmp" || die "$h has no $m to pin (configure wrote neither #define $m nor /* #undef $m */)"
  if [ "$v" = undef ]; then r="/* #undef $m */"; else r="#define $m $v"; fi
  # platform: awk compares strings, so a VALUE with sed's metacharacters (& \ |) is written as given
  M="$m" R="$r" awk '
    $0 == "/* #undef " ENVIRON["M"] " */" || $0 == "#define " ENVIRON["M"] ||
    index($0, "#define " ENVIRON["M"] " ") == 1 { print ENVIRON["R"]; next }
    { print }' "$tmp" > "$tmp.next"
  mv "$tmp.next" "$tmp"
done
mv "$tmp" "$h"
trap - EXIT
