# producer-complete

State: implemented in the public artifact tier.

`shipyard-check --dist` checks the fact producer's exit and shell status, requires
observations for the complete source-planned distribution, and requires one
terminal completion record. A producer abort, incomplete stream, or unavailable
reader blocks the tier. The conformance consumer reports the abort reason.
No deviation can bypass completion.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### artifact-conformance-checked-at-package-time:4 (2579–2584)

Binding: Finding: EXAMPLE shell facts/checker canonical artifact-conformance-checked-at-package-time:3; reader overrides pinned clang, pipeline requires completion contract later.

> ```sh
> CL="$(sh build/fetch-clang22.sh)"
> export LIPO="$CL/bin/llvm-lipo" OTOOL="$CL/bin/llvm-otool" NM="$CL/bin/llvm-nm"
> facts="$(sh "$SHIPYARD_SCRIPTS/artifact-facts.sh" "$DIST" "$VER")"
> printf '%s\n' "$facts" | sh "$SHIPYARD_SCRIPTS/check-artifact-conformance.sh"
> ```

### artifact-conformance-checked-at-package-time:28 (2698–2707)

Binding: Finding:  producer-complete: artifact-facts emits end-of-facts only on success, consumer rejects missing sentinel without deviation, abort reason for deliberate give-up; failed producer in pipeline cannot pass.

> **A truncated fact stream fails.** The two scripts run as a pipeline
> (`artifact-facts.sh dist "$v" | check-artifact-conformance.sh`); a pipeline's exit status is its LAST
> command's and no workflow sets `pipefail`, so the producer dying does not fail the step — it just
> cuts the stream short, and every check here is a "stay quiet when there are no records" check. So
> `artifact-facts.sh` ends a successful run with an `end-of-facts` record and the checker refuses a
> stream that lacks it (no deviation can excuse that one, since deviations are emitted early enough to
> survive a truncation); a deliberate give-up emits `abort <reason>` first, so the operator reads why.
> A dist with an empty `RELEASE_NOTES.md` once printed "conformance: ok" while its appcast described
> other notes and pointed at another release's file — one added `exit 1` had switched the whole
> conformance layer off in the 8 repos that run it.

### artifact-conformance-checked-at-package-time:29 (2709–2716)

Binding: Finding:  producer-complete: fallible producer status must be checked before consumer or sentinel validated; POSIX pipelines and bash -e alone do not propagate upstream failure; reject empty capture when required.

> **The general rule, because this bites anywhere, not only here: never let a fallible producer's exit
> status travel through a pipe you rely on.** POSIX `sh` has no `pipefail` and GitHub's default `run:`
> shell is `bash -e {0}` — errexit *without* pipefail — so a producer that dies upstream of a pipe
> neither fails the step nor announces itself; it just makes its output shorter. Either **capture and
> check** before consuming (`x="$(producer)" || abort …; [ -n "$x" ] || abort …`, which is why
> `artifact-facts.sh` does not write `render-notes | shasum`: that would digest sha256-of-empty and
> pass) or **end the stream with a sentinel** the consumer refuses to do without. A check that can go
> quiet without going red is not a check.

### family-conventions-checked-not-just-written-down:61 (3525–3533)

Binding: Finding:  cannot-verify-blocked/producer-complete: unavailable prerequisites fail with remedy, report compared subjects not empty success, guard runtime patterns against empty glob alternative.

> **Cannot-verify is a FAILURE, never a pass.** Where a check needs something the environment may not
> have — a git checkout to ask what is tracked, `python3`, PyYAML — it fails and names what to install,
> rather than skipping. A gate that passes when it did not run is the exact rot the gate exists to
> prevent, and it is indistinguishable from a compliant repo in the log. The same rule applies to a
> check's *output*: an "ok" that also means "there were no records to compare" is a check nobody can
> trust the day the records stop shipping, so say what was compared. And **a pattern derived at runtime
> must be guarded against being empty**: a glob alternative built from an empty string — `*""*` —
> matches *every* string in every shell tested here, so one degenerate input turns the whole check into
> a silent no-op rather than a loud failure.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
