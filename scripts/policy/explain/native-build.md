# native-build

State: implemented for the retained native stage of Recaulk `20261201.1` at
`1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb`. Other products and complete
cross-host build equivalence remain separate.

`build/build-lib.sh` completed on a MacPro6,1 running OS X 10.9.5. It used
Recaulk's pinned Clang `22.1.8-mavericks.35`, the pinned 10.9 SDK and
vendored MacPorts tree, and generated the Objective-C source receipt in the
same invocation. Shipyard's receipt generator used the pinned Drydock and
Clang `.37` libclang. The packaged AppKit stand-in still differs from the
local stage in its debug-map build path. The sandbox refused incidental
`xcrun` cache writes from GNU make. The stage procedure had no host install
step. [Exact Recaulk source](https://github.com/Mavergreen/recaulk/tree/1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb).

Replay the retained capture with `sh scripts/policy/native-recaulk-stage.sh
record EVIDENCE_DIR NEW_RECEIPT` and verify it with the same operands using
`verify`. Keep the new receipt outside the evidence directory. The evidence
holds the exact `source.tar.gz`, extracted `source/`, the source build's
`clang35` and `gnu-make`, its `sdk.tar.xz`, the receipt generator's
`receipt-libclang37` and `drydock-objc`, and the staged product root as
`stage/`. Keep the real `build.log` and the captured exit code in `process-status`.
Write the captured host as one tab-separated row in `host.tsv` with OS,
kernel, process architecture, hardware architecture, version, and model.
`invocation.tsv` uses three tab-separated key/value rows with keys `schema`,
`entrypoint`, and `shipyard-commit`. The schema value is
`shipyard-native-recaulk-invocation/v1`. The verifier checks the pinned input
bytes, both source inventories, the status and completion records, and the
staged outputs. A receipt grants no execution authority. Its host and status
claims come from the original capture.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-build-must-also-run-natively-on-10-9:2 (366–369)

Binding: Finding:  native-build: generally support real 10.9 native product builds with deliberate exceptions; CI modern-host only does not prohibit native developer builds.

> CI and day-to-day development happen on modern macOS, but a Mavergreen product's build must
> generally still work **natively on a real Mavericks box**, with occasional deliberate exceptions. That
> is not sentiment: a 10.9 build is the check that a Linux or modern-Mac build's inputs and assumptions are honest,
> and it is how the family avoids depending on a runner it can never reproduce.

### the-build-must-also-run-natively-on-10-9:8 (388–388)

Binding: Finding:  native-build: prefer plain shell over Homebrew dependency for native execution; preference rather than absolute prohibition.

> - Otherwise prefer plain shell over anything that arrived with Homebrew.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
