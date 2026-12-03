# platform: host-agnostic
# spec: tests/policy-compatibility-batch-test.sh and tests/policy-compatibility-context-test.sh -- strict framed adapters reject ambient unframed analyzer/provider/architecture policy.
shipyard_compatibility_ambient() {
case "${MAVERGREEN_OBJC_STRICT-}" in ''|1);;*)return 2;;esac
for batch_knob in MAVERGREEN_OBJC_ROOT MAVERGREEN_OBJC_REFERENCES MAVERGREEN_OBJC_BUILD_EVIDENCE MAVERGREEN_OBJC_PROVIDER_PREFIX MAVERGREEN_OBJC_SOURCE_RECEIPT MAVERGREEN_OBJC_SOURCE_ROOT MAVERGREEN_OBJC_CRATE_SOURCES MAVERGREEN_OBJC_SDK_ROOT MAVERGREEN_OBJC_LINK_MAP MAVERGREEN_OBJC_OBJECT_DIRS MAVERGREEN_OBJC_DSYM MAVERGREEN_OBJC_ROOT_KIND MAVERICKS_ALLOW_ARCHS MAVERICKS_POST_10_9_SELECTORS MAVERICKS_ALLOW_SELECTORS MAVERICKS_POST_10_9_SYMBOLS MAVERICKS_ALLOW_GUARDED_WEAK MAVERICKS_REQUIRE_DEFINED_SYMBOLS OBJC_COMPAT MAVERGREEN_DRYDOCK_PREFIX;do
 eval "batch_value=\${$batch_knob-}"
 [ -z "$batch_value" ] || { printf 'compat batch: unsupported ambient input %s\n' "$batch_knob" >&2;return 2; }
done
return 0
}
