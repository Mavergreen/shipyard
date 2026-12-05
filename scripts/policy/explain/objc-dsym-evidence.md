# objc-dsym-evidence

State: implemented. When a strict build supplies a dSYM, the pinned analyzer
matches it to the artifact and uses it to resolve inline frames. The guard
requires a completed verdict to carry the supplied DWARF bytes' SHA-256.
Strict analysis without dSYM evidence remains supported.

Home: `scripts/objc-compat.sh` and `scripts/policy/objc-dsym-report.sh`.
Fixture: `tests/objc-dsym-evidence-test.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:5 (494–518)

Binding: Retain all strict analyzer, bound schema2/build/link-map/object evidence, opt-in and exception/migration conditions; named artifact dSYM additionally resolves inlined sends, without unconditional dSYM requirement.

>   - **Objective-C sends are measured, not listed (opt-in until every product is measured).** By default
>     the guard's Objective-C check is a short selector list (`labelColor` and friends): it catches only what
>     it names, and Codex 0.165.0 aborted on 10.9 on a send no list held. A repo opts in with
>     `mavericks_assert_binary_compatible(<target> OBJC_STRICT)`, or `MAVERGREEN_OBJC_STRICT=1` for
>     `assert_binary_compatible.sh`: the guard then runs the strict analyzer (`scripts/objc-compat.sh`, the pinned
>     Drydock's `drydock-objc`) on each binary's x86_64 slice against that release's reference set
>     (`scripts/objc-reference-dir.sh`), on a Mac and on x86_64 Linux alike (Drydock 0.7.0 on; the same binary
>     gets a byte-identical report on either), and any send it finds
>     unsupported or unresolved fails, and one it cannot examine fails as cannot-measure. A binary whose
>     receivers need build evidence (a Rust objc2 binding, an Objective-C provider such as Recaulk's) passes it
>     through `MAVERGREEN_OBJC_BUILD_EVIDENCE`, `MAVERGREEN_OBJC_PROVIDER_PREFIX` and
>     `MAVERGREEN_OBJC_SOURCE_RECEIPT`. Schema-2 evidence keys each review to the files it cites, not to a
>     revision: the build fills its symbols from the artifact with `scripts/objc-resolve.sh`, and the guard hashes
>     the cited files under `MAVERGREEN_OBJC_SOURCE_ROOT` (the prepared tree, whose digest
>     `scripts/objc-build-evidence.sh --tree-digest-only` prints), `MAVERGREEN_OBJC_CRATE_SOURCES` and
>     `MAVERGREEN_OBJC_SDK_ROOT`, so a bump that leaves them unchanged keeps its review. `MAVERGREEN_OBJC_ROOT_KIND=volume` says
>     `MAVERGREEN_OBJC_ROOT` is a staged volume as installed at `/` (default `tree`). Bytes the analyzer cannot decode
>     are read from their objects when `MAVERGREEN_OBJC_LINK_MAP` (the map the evidence names) and
>     `MAVERGREEN_OBJC_OBJECT_DIRS` (colon-separated directories of the placed archives) are set, and inlined sends
>     resolve through the artifact's dSYM when `MAVERGREEN_OBJC_DSYM` names it. Opted in,
>     `MAVERICKS_POST_10_9_SELECTORS` and `MAVERICKS_ALLOW_SELECTORS` fail when set (a selector string neither
>     proves a send nor proves a guard), and a guarded send is excused only by a reviewed
>     `- objc-api:<glob>: evidence=<file>#<record id> <reason>` deviation; not opted in, an analyzer knob fails
>     rather than be ignored. The default flips once every family product's binaries have been measured, with
>     today's findings grandfathered (maintainer, 2026-11-07).

The fixture builds a real inlined Objective-C send and proves resolution,
unsupported-send rejection, and refusal of a dSYM from a different build.
