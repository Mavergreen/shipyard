# platform: host-agnostic
#   usage: . sdk-pins.sh     (sourced; defines the eight functions below)
#          shipyard_sdk_versions                              every fetchable SDK version, one per line
#          shipyard_sdk_pin_version <version>                 "<url> <sha256> <tarball> <sdk-dir>"; 1 if unknown
#          shipyard_sdk_short <version>                       the SDK product's short name: sdk, then the version
#                                                             with dots as hyphens, lowercased (10.4u -> sdk10-4u);
#                                                             1 and nothing printed unless [0-9]+(.[0-9]+)*[a-zA-Z]?
#          shipyard_sdk_pin <arch>                            <arch>'s build-target pin, same shape; 1 if unknown
#          shipyard_sdk_floor <arch>                          the minos an <arch> slice records; 1 if unknown
#          shipyard_sdk_settings_json <arch>                  the SDKSettings.json fetch_sdk.sh puts in the SDK sibling; 1 if none
#          shipyard_sdk_rule <arch> <filetype> <minos> <sdk>  0 if compliant, else prints why and returns 1
#          shipyard_sdk_exempt_sha256 <sha256>                0 if the bytes are a pinned third-party file
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "SDK pinning" -- the ONE place
#       the pins and the per-arch rule live; fetch_sdk.sh, assert_binary_compatible.sh and
#       check-artifact-conformance.sh all source it, so the three cannot disagree.

shipyard_sdk_versions() { printf '%s\n' 10.1.5 10.2.8 10.3.9 10.4u 10.5 10.6 10.7 10.8 10.9 10.10 10.11 10.12 10.13 10.14 10.15 11.1 11.3 12.0 12.1 12.3 13.0 13.1 13.3 \
  14.0 14.2 14.4 14.5 15.0 15.1 15.2 15.4 15.5 26.0 26.1; }

shipyard_sdk_short() {
  case "$1" in
    *[a-zA-Z]) _sk_num="${1%?}"; _sk_suf="${1#"$_sk_num"}" ;;
    *) _sk_num="$1"; _sk_suf="" ;;
  esac
  case "$_sk_num" in ''|.*|*.|*..*|*[!0-9.]*) return 1 ;; esac
  printf 'sdk%s%s\n' "$(printf '%s' "$_sk_num" | tr . -)" "$(printf '%s' "$_sk_suf" | tr 'A-Z' 'a-z')"
}

# spec: MavericksSDKMetadata.cmake and MavericksHostTools.cmake read the "<arch>) echo" lines as text.
shipyard_sdk_pin() {
  case "$1" in
    x86_64) echo "https://github.com/phracker/MacOSX-SDKs/releases/download/11.3/MacOSX10.9.sdk.tar.xz fcf88ce8ff0dd3248b97f4eb81c7909f2cc786725de277f4d05a2b935cc49de0 MacOSX10.9.sdk.tar.xz MacOSX10.9.sdk" ;;
    # platform: phracker publishes no checksum; this one was recorded on first download (2026-09-24)
    #           and cross-checked against joseluisq/macosx-sdks 11.3, whose published sha256 verified:
    #           every .tbd and framework header in the two was identical.
    arm64)  echo "https://github.com/phracker/MacOSX-SDKs/releases/download/11.3/MacOSX11.3.sdk.tar.xz cd4f08a75577145b8f05245a2975f7c81401d75e9535dcffbb879ee1deefcbf4 MacOSX11.3.sdk.tar.xz MacOSX11.3.sdk" ;;
    *) return 1 ;;
  esac
}

shipyard_sdk_pin_version() {
  case "$1" in
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 1.0 CD (7B85).
    10.1.5) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.1.5/MacOSX10.1.5.tar.bz2 ca8234946c84223c3ba48825ff8059633d4d3380715c22f1de90bbf698413b75 MacOSX10.1.5.tar.bz2 MacOSX10.1.5.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 2.5 DVD.
    10.2.8) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.2.8/MacOSX10.2.8.tar.bz2 632ba763412f8b26d596e6b9c35a50027360536bcb4aabe8d50879ee1a8749f1 MacOSX10.2.8.tar.bz2 MacOSX10.2.8.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 3.1.4 (7W98), except four AppleDouble ._ resource-fork files of CFM stubs.
    10.3.9) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.3.9/MacOSX10.3.9.tar.bz2 7a626f3005e1ec56bb6a5295139186ce978c29b6824c36ee22d845343eac3bda MacOSX10.3.9.tar.bz2 MacOSX10.3.9.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 3.2.1 and 3.2.6 (10.4.11), except four AppleDouble ._ files.
    10.4u) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.4u/MacOSX10.4u.tar.bz2 592721c6e3490f4216221794f3d79f0bfc0f7e2ef72020eaeddd3610bcba4ee1 MacOSX10.4u.tar.bz2 MacOSX10.4u.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 3.2.6 (10.5.8 9L31a).
    10.5) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.5/MacOSX10.5.tar.bz2 4dd02a43626d6552cae69664e776bede7bafbe0707ba8a0ce39a1e046f42d65e MacOSX10.5.tar.bz2 MacOSX10.5.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 4.3 (10.6.8 10K549).
    10.6) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.6/MacOSX10.6.tar.bz2 d21434680b451b86aaaa9c1e56a0ce5f6da30256d3b872574dfe9055e9634a5c MacOSX10.6.tar.bz2 MacOSX10.6.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 4.4.1 and 4.6.3 (10.7.4 11E52).
    10.7) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.7/MacOSX10.7.tar.bz2 2ad189eac14c6e2096be2e17475203b16f60b3fdb946d493d902c7bb064e79d3 MacOSX10.7.tar.bz2 MacOSX10.7.sdk" ;;
    # platform: alexey-lysiuk; the sha256 is recorded on download; every file matches Apple's Xcode 5.0.2 (10.8.5 12F37).
    10.8) echo "https://github.com/alexey-lysiuk/macos-sdk/releases/download/10.8/MacOSX10.8.tar.bz2 dbae2a96e163826851f7af8cd4a6ad501fb614011cdf7b80304cd5da8c84cd79 MacOSX10.8.tar.bz2 MacOSX10.8.sdk" ;;
    10.9) shipyard_sdk_pin x86_64 ;;
    # platform: every version but 10.9 and 11.3 is fetch-only, no arch's build target; each sha256 is the one its
    #           joseluisq/macosx-sdks release's sha256sum.txt publishes.
    10.10) echo "https://github.com/joseluisq/macosx-sdks/releases/download/10.10/MacOSX10.10.sdk.tar.xz bfc056a5ad80403d72d7a50319bdd106545ea5936af2c343a517f96bdec4caee MacOSX10.10.sdk.tar.xz MacOSX10.10.sdk" ;;
    10.11) echo "https://github.com/joseluisq/macosx-sdks/releases/download/10.11/MacOSX10.11.sdk.tar.xz 994b7a737a9f5e797af62463e1d540fca99e33b4c1448ad11ba1548424d26807 MacOSX10.11.sdk.tar.xz MacOSX10.11.sdk" ;;
    10.12) echo "https://github.com/joseluisq/macosx-sdks/releases/download/10.12/MacOSX10.12.sdk.tar.xz 53f552170d0789bef2cd6d3dfa8f710b84843d7601175f041f302618b51d5a13 MacOSX10.12.sdk.tar.xz MacOSX10.12.sdk" ;;
    10.13) echo "https://github.com/joseluisq/macosx-sdks/releases/download/10.13/MacOSX10.13.sdk.tar.xz 9d3eddc34a510198694f5ec7cfbdebaee4c0c7ba68ad1d957cb566649c9a0f84 MacOSX10.13.sdk.tar.xz MacOSX10.13.sdk" ;;
    10.14) echo "https://github.com/joseluisq/macosx-sdks/releases/download/10.14/MacOSX10.14.sdk.tar.bz2 c70022ac6561a700d5d1348e675c5b0bcc29d13e6a6cee764a1de222248b882e MacOSX10.14.sdk.tar.bz2 MacOSX10.14.sdk" ;;
    10.15) echo "https://github.com/joseluisq/macosx-sdks/releases/download/10.15/MacOSX10.15.sdk.tar.xz aee7b132a4b10cc26ab9904706412fd0907f5b8b660251e465647d8763f9f009 MacOSX10.15.sdk.tar.xz MacOSX10.15.sdk" ;;
    11.1) echo "https://github.com/joseluisq/macosx-sdks/releases/download/11.1/MacOSX11.1.sdk.tar.xz 97a916b0b68aae9dcd32b7d12422ede3e5f34db8e169fa63bfb18ec410b8f5d9 MacOSX11.1.sdk.tar.xz MacOSX11.1.sdk" ;;
    11.3) shipyard_sdk_pin arm64 ;;
    12.0) echo "https://github.com/joseluisq/macosx-sdks/releases/download/12.0/MacOSX12.0.sdk.tar.xz ac07f28c09e6a3b09a1c01f1535ee71abe8017beaedd09181c8f08936a510ffd MacOSX12.0.sdk.tar.xz MacOSX12.0.sdk" ;;
    12.1) echo "https://github.com/joseluisq/macosx-sdks/releases/download/12.1/MacOSX12.1.sdk.tar.xz a1a6d4340faa7d2744f1fc63b093226da90681288507446b98795a26a6ade4bb MacOSX12.1.sdk.tar.xz MacOSX12.1.sdk" ;;
    12.3) echo "https://github.com/joseluisq/macosx-sdks/releases/download/12.3/MacOSX12.3.sdk.tar.xz 3abd261ceb483c44295a6623fdffe5d44fc4ac2c872526576ec5ab5ad0f6e26c MacOSX12.3.sdk.tar.xz MacOSX12.3.sdk" ;;
    # platform: joseluisq's 13.0 archive unpacks to MacOSX13.sdk; its sha256sum.txt names it MacOSX13.sdk.tar.xz.
    13.0) echo "https://github.com/joseluisq/macosx-sdks/releases/download/13.0/MacOSX13.0.sdk.tar.xz 6e9bd8683866afb310f538757744c606a924f5ba9baa71550ce337eb2695d1a2 MacOSX13.0.sdk.tar.xz MacOSX13.sdk" ;;
    13.1) echo "https://github.com/joseluisq/macosx-sdks/releases/download/13.1/MacOSX13.1.sdk.tar.xz efa167d0e463e40f9a3f3e95a2d4f265552834442872341d5669d3264ba9b702 MacOSX13.1.sdk.tar.xz MacOSX13.1.sdk" ;;
    13.3) echo "https://github.com/joseluisq/macosx-sdks/releases/download/13.3/MacOSX13.3.sdk.tar.xz 518e35eae6039b3f64e8025f4525c1c43786cc5cf39459d609852faf091e34be MacOSX13.3.sdk.tar.xz MacOSX13.3.sdk" ;;
    14.0) echo "https://github.com/joseluisq/macosx-sdks/releases/download/14.0/MacOSX14.0.sdk.tar.xz 5e4d3be6b445f0eacc0333ff2117e93e4433d8c4fe44053a14f735033a98aaa9 MacOSX14.0.sdk.tar.xz MacOSX14.0.sdk" ;;
    14.2) echo "https://github.com/joseluisq/macosx-sdks/releases/download/14.2/MacOSX14.2.sdk.tar.xz f8d1eef4657df91d3ea8a8ee810d3e14e0291032a64d6643e8add4c5155e6f60 MacOSX14.2.sdk.tar.xz MacOSX14.2.sdk" ;;
    14.4) echo "https://github.com/joseluisq/macosx-sdks/releases/download/14.4/MacOSX14.4.sdk.tar.xz 5170364da96521a8cfeb4c7b8ffa810f82bd7494bd7a93653b6054101ac6cbe7 MacOSX14.4.sdk.tar.xz MacOSX14.4.sdk" ;;
    14.5) echo "https://github.com/joseluisq/macosx-sdks/releases/download/14.5/MacOSX14.5.sdk.tar.xz 6e146275d19f027faa2e8354da5e0267513abf013b8f16ad65a231653a2b1c5d MacOSX14.5.sdk.tar.xz MacOSX14.5.sdk" ;;
    15.0) echo "https://github.com/joseluisq/macosx-sdks/releases/download/15.0/MacOSX15.0.sdk.tar.xz 9df0293776fdc8a2060281faef929bf2fe1874c1f9368993e7a4ef87b1207f98 MacOSX15.0.sdk.tar.xz MacOSX15.0.sdk" ;;
    15.1) echo "https://github.com/joseluisq/macosx-sdks/releases/download/15.1/MacOSX15.1.sdk.tar.xz 8792422534fec12b7237bca3988ff1033fc73f718bb2751493778247b5bf0d2d MacOSX15.1.sdk.tar.xz MacOSX15.1.sdk" ;;
    15.2) echo "https://github.com/joseluisq/macosx-sdks/releases/download/15.2/MacOSX15.2.sdk.tar.xz b090a2bd6b0566616da8bdb9a88ab84e842fd3f44ff4be6a3d795a599d462a0e MacOSX15.2.sdk.tar.xz MacOSX15.2.sdk" ;;
    15.4) echo "https://github.com/joseluisq/macosx-sdks/releases/download/15.4/MacOSX15.4.sdk.tar.xz a0b7b66912ac0da0e45b304a332bacdbe58ca172220820d425edb28213962f81 MacOSX15.4.sdk.tar.xz MacOSX15.4.sdk" ;;
    15.5) echo "https://github.com/joseluisq/macosx-sdks/releases/download/15.5/MacOSX15.5.sdk.tar.xz c15cf0f3f17d714d1aa5a642da8e118db53d79429eb015771ba816aa7c6c1cbd MacOSX15.5.sdk.tar.xz MacOSX15.5.sdk" ;;
    26.0) echo "https://github.com/joseluisq/macosx-sdks/releases/download/26.0/MacOSX26.0.sdk.tar.xz 07ccaa2891454713c3a230dd87283f76124193309d9a7617ebee45354c9302d2 MacOSX26.0.sdk.tar.xz MacOSX26.0.sdk" ;;
    26.1) echo "https://github.com/joseluisq/macosx-sdks/releases/download/26.1/MacOSX26.1.sdk.tar.xz beee7212d265a6d2867d0236cc069314b38d5fb3486a6515734e76fa210c784c MacOSX26.1.sdk.tar.xz MacOSX26.1.sdk" ;;
    *) return 1 ;;
  esac
}

shipyard_sdk_settings_json() {
  case "$1" in
    # platform: the 10.9 SDK ships only SDKSettings.plist, and swiftc takes the SDK version only from
    #           SDKSettings.json (clang::parseDarwinSDKInfo), so without one it links sdk n/a. LLVM 22's
    #           clang/lib/Basic/DarwinSDKInfo.cpp requires Version and MaximumDeploymentTarget, and a
    #           CanonicalName naming the platform when SupportedTargets is absent; the values are the
    #           plist's own.
    x86_64) echo '{"CanonicalName":"macosx10.9","MaximumDeploymentTarget":"10.9","Version":"10.9"}' ;;
    *) return 1 ;;
  esac
}

shipyard_sdk_floor() {
  case "$1" in
    x86_64) echo 10.9 ;;
    arm64)  echo 11.0 ;;
    *) return 1 ;;
  esac
}

shipyard_sdk_rule() {  # $1 arch, $2 filetype, $3 minos, $4 sdk
  if [ "$2" = KEXTBUNDLE ]; then
    [ "$1" = x86_64 ] && return 0
    echo "a kext must be x86_64, not $1"; return 1
  fi
  _sdk_pin="$(shipyard_sdk_pin "$1")" || {
    echo "arch $1 has no pinned SDK (only x86_64 and arm64 do)"
    return 1
  }
  _want_sdk="${_sdk_pin##* }"
  _want_sdk="${_want_sdk#MacOSX}"
  _want_sdk="${_want_sdk%.sdk}"
  _want_min="$(shipyard_sdk_floor "$1")"
  # platform: an object file (a static archive's member, x86_64 only) may record sdk "n/a" when
  #           compiled against a 10.9 SDK with no SDKSettings.json to read a version from (Apple ships
  #           none; the sibling fetch_sdk.sh makes on request has one) -- so a member can prove its minos but not its SDK. The 11.3 arm64 SDK includes
  #           SDKSettings.json, so arm64 members must record their SDK version.
  [ "$1" = x86_64 ] && [ "$2" = OBJECT ] && [ "$4" = n/a ] && [ "$3" = "$_want_min" ] && return 0
  # platform: OS X 10.9's own clang (pre-Xcode 7) writes no version-min load command into a
  #           relocatable .o at all -- only into what it links -- so a static archive built natively on
  #           10.9 has members recording neither minos nor sdk, though every compile passed the pinned
  #           10.9 SDK and -mmacosx-version-min=10.9. Every modern toolchain writes one, so an x86_64
  #           member with no version load command can only come from a 10.9-era toolchain.
  [ "$1" = x86_64 ] && [ "$2" = OBJECT ] && [ "$3" = - ] && [ "$4" = - ] && return 0
  [ "$3" = "$_want_min" ] && [ "$4" = "$_want_sdk" ] && return 0
  echo "$1 records minos $3 sdk $4; the pin is minos $_want_min sdk $_want_sdk"; return 1
}

# platform: Sparkle 1.27.3 is prebuilt upstream against SDK 12.0 and embedded verbatim in every updater;
#           exempted by CONTENT, so only these exact bytes pass -- a patched or different Sparkle does not.
SHIPYARD_SDK_EXEMPT_SHA256='95ad6ce1558b1ffef550455bf9aa05ad6686d434279631d170ab92fb3747c93f
afc568f0d8d2a93eb9e59cda546cafab0a14cc60a4d78b4c611800d33ad5dced
4ea4718635b69a7746078674aba2af31249d20e3155010bd06f1e9d5487c94b2'
shipyard_sdk_exempt_sha256() { [ -n "$1" ] && printf '%s\n' "$SHIPYARD_SDK_EXEMPT_SHA256" | grep -Fqx -- "$1"; }
