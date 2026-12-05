#!/bin/sh
# platform: host-agnostic
#   usage: sdk-pins-test.sh
#          The family's SDK rule, pins and content exemption, exercised on their exit statuses.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning"
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/../scripts/sdk-pins.sh"
yes() { shipyard_sdk_rule "$@" >/dev/null || { echo "FAIL: should comply: $*"; exit 1; }; }
no()  { if shipyard_sdk_rule "$@" >/dev/null; then echo "FAIL: should violate: $*"; exit 1; fi; }

yes x86_64 EXECUTE 10.9 10.9
no  x86_64 EXECUTE 10.9 26.5      # the audit's blind spot: minos right, SDK the runner's
no  x86_64 EXECUTE 10.13 10.9
yes arm64 EXECUTE 11.0 11.3
no  arm64 EXECUTE 11.0 26.5
no  arm64 EXECUTE 26.0 26.5       # clang-cross today
yes x86_64 DYLIB 10.9 10.9
yes x86_64 KEXTBUNDLE - -         # kexts record no version (spec D6)
no  arm64 KEXTBUNDLE - -
yes x86_64 OBJECT 10.9 n/a        # a 10.9-SDK archive member cannot record its SDK
no  x86_64 OBJECT 10.7 n/a
no  arm64 OBJECT 11.0 n/a         # arm64 SDK has SDKSettings.json, so no n/a allowance
no  x86_64 EXECUTE 10.9 n/a       # only an OBJECT gets the n/a allowance
yes x86_64 OBJECT - -            # 10.9's native pre-Xcode-7 clang writes no version-min into a .o
no  x86_64 OBJECT - 26.5         # an SDK with no minos is not "no load command"
no  x86_64 OBJECT 10.9 -
no  x86_64 EXECUTE - -           # only an OBJECT gets the no-load-command allowance
no  arm64 OBJECT - -             # an arm64 member always records its SDK
no  i386 OBJECT 10.7 26.5
no  arm64e OBJECT 11.0 26.5
why="$(shipyard_sdk_rule x86_64 EXECUTE 10.9 26.5 || true)"
printf '%s' "$why" | grep -q 'sdk 26.5' || { echo "FAIL: a violation must say what was recorded: $why"; exit 1; }

set -- $(shipyard_sdk_pin arm64)
[ "$2" = cd4f08a75577145b8f05245a2975f7c81401d75e9535dcffbb879ee1deefcbf4 ] || { echo "FAIL: arm64 pin sha: $2"; exit 1; }
[ "$4" = MacOSX11.3.sdk ] || { echo "FAIL: arm64 sdk dir: $4"; exit 1; }
set -- $(shipyard_sdk_pin x86_64)
[ "$2" = fcf88ce8ff0dd3248b97f4eb81c7909f2cc786725de277f4d05a2b935cc49de0 ] || { echo "FAIL: x86_64 pin sha: $2"; exit 1; }
if shipyard_sdk_pin i386 >/dev/null; then echo "FAIL: i386 has no pin"; exit 1; fi
[ "$(shipyard_sdk_settings_json x86_64)" = '{"CanonicalName":"macosx10.9","MaximumDeploymentTarget":"10.9","Version":"10.9"}' ] \
  || { echo "FAIL: x86_64 SDKSettings.json: $(shipyard_sdk_settings_json x86_64 2>&1)"; exit 1; }
if shipyard_sdk_settings_json arm64 >/dev/null; then echo "FAIL: the 11.3 SDK ships its own SDKSettings.json"; exit 1; fi
if shipyard_sdk_settings_json i386 >/dev/null; then echo "FAIL: i386 has no pin"; exit 1; fi

[ "$(shipyard_sdk_versions | tr '\n' ' ')" = "10.1.5 10.2.8 10.3.9 10.4u 10.5 10.6 10.7 10.8 10.9 10.10 10.11 10.12 10.13 10.14 10.15 11.1 11.3 12.0 12.1 12.3 13.0 13.1 13.3 14.0 14.2 14.4 14.5 15.0 15.1 15.2 15.4 15.5 26.0 26.1 " ] \
  || { echo "FAIL: versions: $(shipyard_sdk_versions)"; exit 1; }
for v in $(shipyard_sdk_versions); do
  pin="$(shipyard_sdk_pin_version "$v")" || { echo "FAIL: listed version $v has no pin"; exit 1; }
  set -- $pin
  [ "$#" -eq 4 ] || { echo "FAIL: $v's pin must be four words: $pin"; exit 1; }
  case "$1" in https://*/"$3") ;; *) echo "FAIL: $v's URL must end in its tarball $3: $1"; exit 1 ;; esac
  printf '%s\n' "$2" | grep -qx '[0-9a-f]\{64\}' || { echo "FAIL: $v's sha256 must be 64 hex digits: $2"; exit 1; }
  case "$4" in MacOSX*.sdk) ;; *) echo "FAIL: $v's SDK dir must be a MacOSX*.sdk: $4"; exit 1 ;; esac
  case "$v" in
    10.9|11.3) ;;
    *) for a in x86_64 arm64; do no "$a" EXECUTE "$(shipyard_sdk_floor "$a")" "$v"; no "$a" OBJECT "$(shipyard_sdk_floor "$a")" "$v"; done ;;
  esac
done
set -- $(shipyard_sdk_pin_version 10.14)
[ "$*" = "https://github.com/joseluisq/macosx-sdks/releases/download/10.14/MacOSX10.14.sdk.tar.bz2 c70022ac6561a700d5d1348e675c5b0bcc29d13e6a6cee764a1de222248b882e MacOSX10.14.sdk.tar.bz2 MacOSX10.14.sdk" ] \
  || { echo "FAIL: 10.14 pin: $*"; exit 1; }
set -- $(shipyard_sdk_pin_version 13.0)
[ "$*" = "https://github.com/joseluisq/macosx-sdks/releases/download/13.0/MacOSX13.0.sdk.tar.xz 6e9bd8683866afb310f538757744c606a924f5ba9baa71550ce337eb2695d1a2 MacOSX13.0.sdk.tar.xz MacOSX13.sdk" ] \
  || { echo "FAIL: 13.0 pin: $*"; exit 1; }
set -- $(shipyard_sdk_pin_version 26.0)
[ "$2" = 07ccaa2891454713c3a230dd87283f76124193309d9a7617ebee45354c9302d2 ] && [ "$4" = MacOSX26.0.sdk ] || { echo "FAIL: 26.0 pin: $*"; exit 1; }
[ "$(shipyard_sdk_pin x86_64)" = "$(shipyard_sdk_pin_version 10.9)" ] || { echo "FAIL: x86_64 pin is not 10.9's"; exit 1; }
[ "$(shipyard_sdk_pin arm64)" = "$(shipyard_sdk_pin_version 11.3)" ] || { echo "FAIL: arm64 pin is not 11.3's"; exit 1; }
set -- $(shipyard_sdk_pin_version 10.6)
[ "$*" = "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.6/MacOSX10.6.tar.bz2 d21434680b451b86aaaa9c1e56a0ce5f6da30256d3b872574dfe9055e9634a5c MacOSX10.6.tar.bz2 MacOSX10.6.sdk" ] \
  || { echo "FAIL: 10.6 pin: $*"; exit 1; }
set -- $(shipyard_sdk_pin_version 10.4u)
[ "$2" = 592721c6e3490f4216221794f3d79f0bfc0f7e2ef72020eaeddd3610bcba4ee1 ] && [ "$4" = MacOSX10.4u.sdk ] || { echo "FAIL: 10.4u pin: $*"; exit 1; }
set -- $(shipyard_sdk_pin_version 26.1)
[ "$2" = beee7212d265a6d2867d0236cc069314b38d5fb3486a6515734e76fa210c784c ] || { echo "FAIL: 26.1 pin sha: $2"; exit 1; }
[ "$4" = MacOSX26.1.sdk ] || { echo "FAIL: 26.1 sdk dir: $4"; exit 1; }
if shipyard_sdk_pin_version 10.0 >/dev/null; then echo "FAIL: 10.0 has no pin"; exit 1; fi
no  x86_64 EXECUTE 10.9 26.1      # a fetch-only SDK is no arch's build target
no  arm64 EXECUTE 11.0 26.1

short() { [ "$(shipyard_sdk_short "$1")" = "$2" ] || { echo "FAIL: short name of $1 must be $2, got: $(shipyard_sdk_short "$1" 2>&1)"; exit 1; }; }
noshort() {
  if out="$(shipyard_sdk_short "$1")"; then echo "FAIL: [$1] must have no short name, got: $out"; exit 1; fi
  [ -z "$out" ] || { echo "FAIL: a refused [$1] must print nothing, got: $out"; exit 1; }
}
short 10.9 sdk10-9
short 11.3 sdk11-3
short 26.1 sdk26-1
short 10.15 sdk10-15
short 10.1.5 sdk10-1-5
short 10.4u sdk10-4u
short 10.4U sdk10-4u
short 27 sdk27
for v in '' . .10.9 10.9. 10..9 '10 9' ' 10.9' '10.9 ' 10.9uu 10.9- u 10_9 1x.9 10.9/ 'sdk10.9' '10.9
'; do noshort "$v"; done
for v in $(shipyard_sdk_versions); do shipyard_sdk_short "$v" >/dev/null || { echo "FAIL: listed version $v has no short name"; exit 1; }; done

shipyard_sdk_exempt_sha256 4ea4718635b69a7746078674aba2af31249d20e3155010bd06f1e9d5487c94b2 || { echo "FAIL: Sparkle fileop is exempt"; exit 1; }
if shipyard_sdk_exempt_sha256 0000000000000000000000000000000000000000000000000000000000000000; then echo "FAIL: arbitrary bytes are not exempt"; exit 1; fi
if shipyard_sdk_exempt_sha256 ''; then echo "FAIL: an empty digest is not exempt"; exit 1; fi
if shipyard_sdk_exempt_sha256 '[0-9a-f]*'; then echo "FAIL: a pattern is not an SDK exemption digest"; exit 1; fi

echo "PASS: sdk-pins"
