# recaulk-no-sdk-symbol

State: implemented for the reviewed Recaulk `20261201.1` static archive
and the exact export inventory selected by its tagged 10.9 SDK reader. The
released archive fails this check for its visible `_sysconf` definition.

Contract: librecaulk.a defines no symbol exported by the pinned10.9 SDK; intentional system overrides live in the separate override library.

Implementation: `scripts/policy/verify-recaulk-sdk-archive.sh`.

Run `sh scripts/policy/verify-recaulk-sdk-archive.sh PACKAGE SDK_EXPORT_LIST NEW_REPORT`.
Generate the inventory with the tagged `sdk_exports` function against
Shipyard's pinned 10.9 SDK with its LLVM `nm`.
That reader's selected libraries yield 22,812 export names with SHA-256
`a7beae8d4194e228b09e1b2f64de1351c59048e584ce9daa8a7eae19ce706a97`.
The verifier pins those bytes, the published package and the tagged source's
image-local declaration. It measures the final archive's external definitions
and recognizes an exact declared hidden exception only while both source and
package name its current `(member, symbol)` overlap. Other overlaps and stale
entries fail. [Tagged SDK reader](https://github.com/Mavergreen/recaulk/blob/1ade7d41ea3705507fa7756f6df9d80d1fe1e4bb/build/sdk-exports.sh).

Recaulk revision `a892cb0` deliberately lists hidden image-local definitions
of SDK-exported names, including `_posix_spawn`, `_pselect`, and `_fma`, in
`build/image-local-shadows.txt`. Its `tests/rule-backfills-add-only.sh` rejects
unlisted, visible, and retired entries. The packaged `system-overrides.txt`
discloses overlaps. Acceptance of a hidden definition comes from its exact
image-local source declaration.

The published Recaulk `20261201.1` archive has exactly the 25 declared hidden
symbol definitions in its overlap with the measured 10.9 SDK exports. The
final archive also contains one visible overlap, `_sysconf` in the MacPorts
member `mp-sysconf.o`. The package discloses that overlap. The image-local
source declarations contain no accepted exception for it. The final archive
report SHA-256 is `cef4201add686193af2b394384f362ae1edd1484f6abdcc71fddc5c82fc1e702`.
The tagged rule 1 test passes and rejects removing the `_posix_spawn` shadow
declaration. Its overlap check reads the intermediate Recaulk backfill archive
before MacPorts members are added, leaving the final `_sysconf` definition
outside that test's scope. Whole-image definitions and future release artifact
bindings require separate checks.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:6 (555–556)

Binding: Finding:  NEW recaulk-no-sdk-symbol: librecaulk.a defines no pinned 10.9 SDK-exported symbol; such overrides go src/overrides.

>    - **Rule 1:** `librecaulk.a` defines no symbol the pinned 10.9 SDK's libraries already export; such code
>      belongs in `src/overrides/`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
