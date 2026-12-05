# recaulk-no-sdk-symbol

State: planned; no executable enforcement is claimed.

Contract: librecaulk.a defines no symbol exported by the pinned10.9 SDK; intentional system overrides live in the separate override library.

Intended home: `scripts/check-artifact-conformance.sh`.

Recaulk revision `a892cb0` deliberately lists hidden image-local definitions
of SDK-exported names, including `_posix_spawn`, `_pselect`, and `_fma`, in
`build/image-local-shadows.txt`. Its `tests/rule-backfills-add-only.sh` rejects
unlisted, visible, and retired entries. The current Recaulk rule requires a
source decision before Shipyard can enforce this blanket prohibition.

The published Recaulk `20261201.1` archive has exactly the 25 declared hidden
symbol definitions in its overlap with the measured 10.9 SDK exports. The
final archive also contains one visible overlap, `_sysconf` in the MacPorts
member `mp-sysconf.o`. The package's `system-overrides.txt` names that member.
The tagged rule 1 test passes and rejects removing the `_posix_spawn` shadow
declaration. Its overlap check reads the intermediate Recaulk backfill archive
before MacPorts members are added, leaving the final `_sysconf` definition
outside that test's scope.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### where-family-authored-10-9-back-fills-live-headers-polyfill-symbols:6 (555–556)

Binding: Finding:  NEW recaulk-no-sdk-symbol: librecaulk.a defines no pinned 10.9 SDK-exported symbol; such overrides go src/overrides.

>    - **Rule 1:** `librecaulk.a` defines no symbol the pinned 10.9 SDK's libraries already export; such code
>      belongs in `src/overrides/`.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
