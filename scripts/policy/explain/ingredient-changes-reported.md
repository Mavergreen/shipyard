# ingredient-changes-reported

State: implemented for appcast release workflows with a same-tree shared publisher.

Runner: `scripts/policy/workflow/ingredient-notes-route.sh --root PRODUCT
--entry .github/workflows/release.yml --out NEW_REPORT`. Tier: workflow.

The shared renderer selects ingredient changes using the caller's pin ownership
and the portable release baseline. The workflow check reuses the source-bound
notes transfer proof, then verifies that a required shared appcast command
reads the same generated path before its containing directory is uploaded. A
known rewrite of the notes fails. An intervening command or publisher whose
source cannot be bound yields a blocked result.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### consuming-a-mavergreen-toolchain-auto-propagation:9 (2040–2058)

Binding: Finding: ingredient-changes-reported/comparison-shared/ingredient-tracked: notes show each changed pin and component/key, literal/removal/patch/blob distinctions, previous tags via portable ver_cmp and trigger-derived pin list minus own-upstream; same body appcast/release, globs must match. RULING blanket ingredient-notes || true is superseded by current generator/publisher fail-closed path; preserve identities, per-key/patch/blob and portable baseline clauses. Adjudication: Ingredient identities, per-key/patch/blob changes, portable comparison and caller-derived pin ownership are retained. The older blanket || true clause is superseded by current generator/publisher fail-closed validation.

> - **Say which ingredient moved.** A repackage exists to ship a new input, so its notes must name that
>   input — "rebuilt with the current ingredients (see components/)" tells a reader nothing.
>   `ingredient-notes.sh <prev-tag> <pin>...` renders `- **name**: old -> new` for whole-file pins,
>   per-key bullets for `KEY=VALUE` pins (literals only — a rewritten `$(...)` is a code change, not an
>   ingredient change — and it reports keys that were *removed*), subject + `+N/-M lines` for `*.patch`
>   pins (a patch is baked into the product, and a byte count says nothing about one), and a size delta
>   for other opaque blobs. A pin under `components/<name>/` is **always** prefixed with its component
>   name (`- **golang / REF**: …`), never only when this run happens to be ambiguous: those files share
>   one set of key names (`REPO`/`REF`/`DIGEST`/`BASE`), so a bare `REF` bullet that reads fine today is
>   silently misattributed the day a second component moves in the same release.
>   `previous-release-tag.sh` supplies the baseline (ordering by `lib.sh`'s `ver_cmp`, so 1.102.0 >
>   1.98.8 and N=10 > N=9 — **not `sort -V`**, which 10.9's BSD sort does not have: with `-V` the script
>   worked in CI and died on the platform the family targets) and
>   `ingredient-pins.sh` the pin list — **derived from the caller's own `paths:` minus
>   `own-upstream-paths`**, so the repackage trigger and the notes cannot drift. Append the section to the
>   notes file and publish that ONE file as both the appcast `--notes-file` and the Release `body_path`
>   (an empty Release body is easy to ship without noticing — tailscale did, for every release).
>   `check-ingredient-pins.sh` in CI fails a declaration whose globs match nothing. Notes are prose:
>   every call site uses `|| true`, but warn on stderr rather than dropping the section in silence.

### new-project-checklist:9 (3839–3849)

Binding: Finding:  ingredient-tracked/repackage-caller/ingredient-changes-reported/fetch-pinned: file pins + managers for baked inputs, documented untracked reason, repackage caller only if file pins; CI-only tools pinned and managed without repackage, exclude them from trigger/cache, wire pin check and notes.

> 8. If the repo bakes in build ingredients (anything it's built WITH, not the upstream it ports): make
>    each pin a **file**, give each a Renovate customManager, add the `repackage-on-ingredient-bump`
>    caller, and record the lot in `INGREDIENTS.md` — including any ingredient you deliberately left
>    untracked and why. No file-based ingredient pins → no caller (say that in `INGREDIENTS.md` too).
>    A tool a build or test only installs (a test's compiler, longboat) is pinned the same way, with a
>    Renovate manager but no repackage, and listed as CI only; check 28 fails a fetch of whatever is
>    newest. Where a repackage trigger or a cache key watches `components/**`, exclude that pin
>    (`'!components/longboat/**'`), or its every bump cuts a release and empties the cache (rust,
>    2026-10-18).
>    Wire `ingredient-notes.sh` into the notes step and `check-ingredient-pins.sh` into CI so releases
>    state which ingredient moved.

Run `shipyard-check --list` for the current registry state.
