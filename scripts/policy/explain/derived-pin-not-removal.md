# derived-pin-not-removal

State: implemented in the native notes renderer through the ingredient renderer. It discloses a pin that became computed only when another literal pin moved.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:46 (1892–1900)

Binding: Finding: derived-pin-not-removal: literal becoming computed is still used, report computed not removed; does not create ingredient section alone, accompanies real moved pin.

> - **A pin that stops being a literal is still a real ingredient — just no longer a movable one.**
>   swift-runtime's `build.sh` pin `SWIFT_TAG` used to be a literal `KEY=VALUE` line and is now a DERIVED
>   expression (`SWIFT_TAG="swift-${SWIFT_VERSION}-RELEASE"`), exactly what "derive, never repeat" (above)
>   asks for. That used to read in the notes as `removed` — the same false statement in the other
>   direction from the `pins.env` false-positive above. It now reads
>   `still used, now computed rather than pinned (was <old value>)`, and never opens a
>   `### Build ingredients` section by itself: a pure derive-refactor with no literal pin actually
>   moving must still produce no section and no "rebuilt because build ingredients moved" claim — only
>   a real move earns the section, and the derived-pin bullet rides along with it when one does.

### consolidation-backlog:14 (3968–3971)

Binding: Finding:  derived-pin-not-removal: completed derived pin rendering, never opens ingredients section by itself.

> - [x] swift-runtime's `build.sh` pin `SWIFT_TAG` no longer reads as falsely *removed* now that it is a
>       derived expression rather than a literal — done 2026-09-12: it reports
>       `still used, now computed rather than pinned (was <old value>)`, and never opens a
>       `### Build ingredients` section by itself. See Release notes, above

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
