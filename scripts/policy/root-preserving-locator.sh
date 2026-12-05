# platform: host-agnostic
# spec: scripts/policy/explain/root-derived.md -- current and former shared locator bytes preserve the caller's root bindings.
shipyard_root_preserving_locator() {
 if cmp -s "$1" "$SELF/../templates/msc.sh";then return 0;fi
 locator_digest=$(shasum -a 256 < "$1") || return 2
 [ "${locator_digest%% *}" = 31f2236e301c132994151d3c93768c63965c355e91b4b72809e81fd9caf61308 ]
}
