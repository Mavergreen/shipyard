# ingredient-tracked

State: implemented for the tracked paths selected by a repackage workflow. For canonical Git clone pins, the shared check verifies that one supported Renovate manager targets the file and captures the matching remote, ref and commit digest together. The CI Git pin check uses Shipyard’s Renovate reader and reports unavailable evidence when Python is absent. Ordinary tracked pin checks remain native. A live Renovate run and the inventory of inputs baked into a product require separate evidence.

Existing or intended home: `scripts/check-ingredient-pins.sh`. Tier: operation.

Ordinary family conventions Check 9 fails an `INGREDIENTS.md` line containing
❌ unless it also contains the word `untrackable` or `Untrackable`. A longer
word such as `untrackableish` fails. The gate names the affected line and asks
the author to configure Renovate or explain why the input is untrackable.
The token check does not determine whether that explanation is sufficient.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:20 (644–648)

Binding: Finding:  ingredient-tracked: every build ingredient auto-updatable, custom manager where native managers do not reach; ❌ row needs untrackable reason.

> **Every build ingredient must be able to auto-update — wire a customManager when the standard managers
> don't reach it.** An ingredient nobody tracks goes stale silently and nothing reports it: swift-runtime
> pinned `swift-toolchain` at `6.3.3-mavericks.1` while that repo shipped `.3`, for months, because
> moving the pin meant a human fetching and pasting two SHA256s. `check-family-conventions.sh` fails an
> `INGREDIENTS.md` row marked ❌ unless it says **untrackable**.

### renovate-automerge:29 (685–698)

Binding: Finding: EXAMPLE JSON illustrates custom manager and conditional exception, canonical :30–:33 and automerge-exception; sample patch-only automerge is not family default; inspect manager semantics rather than treating unrelated :20 ingredient tracking as duplicate.

> ```json
> "customManagers": [{
>   "customType": "regex",
>   "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
>   "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
>   "depNameTemplate": "acme/foo",
>   "datasourceTemplate": "github-tags",
>   "extractVersionTemplate": "^v(?<version>.+)$"
> }],
> "packageRules": [
>   {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["patch"], "automerge": true},
>   {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["minor","major"], "automerge": false}
> ]
> ```

### renovate-automerge:32 (703–704)

Binding: Finding:  ingredient-tracked: dedicated bare pin whole-file match or marker on inline shared file, not blanket ban on inline pins.

> - Track the pin in a dedicated bare file (`UPSTREAM_VERSION` = `1.4.2`) matched whole-file, **or** an
>   inline value carrying a marker comment (`… # some-marker`) when it lives in a shared file.

### renovate-automerge:34 (713–719)

Binding: Finding:  ingredient-tracked/renovate-manager-current: custom manager tracks upstream through green-gated bump/release; adapt datasource; native github-actions manager tracks uses pins without custom manager.

> **This customManager is the release trigger** — it's how the package auto-updates when upstream does:
> Renovate bumps the pin → the green-gated build merges → the workflow cuts the release. Author it to fit how
> upstream publishes; if no standard datasource fits (a versioned download URL, a components file), write a
> custom regex manager + the closest datasource (`git-refs`, a `custom.regex` match) — container-tools tracks
> a `components/*/version` file this way. **GitHub Actions pins** (`uses: …@vN`, including `shipyard/…@v1`)
> need no custom config: Renovate's built-in github-actions manager updates them through the same green-gate +
> patch-automerge — that's the intended auto-update for the workflow's actions.

### consuming-a-mavergreen-toolchain-auto-propagation:2 (1994–1998)

Binding: Finding: ingredient-tracked/toolchain-pinned: pin consumed product in tracked file with Renovate github-releases, not workflow env; recaulk manager comes from shared preset, no local duplicate.

> A repo built WITH another MM product (e.g. the go126 toolchain) pins it in a **file** (not workflow env),
> e.g. `components/golang/version`, tracked by a Renovate customManager (`github-releases` on
> `Mavergreen/golang`). Renovate bumps the pin; the green-gated build rebuilds the product with the new
> toolchain and automerges. A pin on `components/recaulk/version` is tracked by the shared preset; add no
> repo-local manager. Two things to wire deliberately:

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

### consuming-a-mavergreen-toolchain-auto-propagation:10 (2059–2065)

Binding: Finding: ingredients-present/ingredient-tracked: record every baked input, pin, Renovate status and bump effect; track every trackable input, explain untrackable and compensating reproducibility controls, never fragile tracker just to fill cell.

> - **Track every trackable ingredient; document the ones you can't.** An ingredient with neither a
>   Renovate customManager nor a written reason is a silent staleness hole — the product ships built from
>   an input nobody is watching. Give each repo an `INGREDIENTS.md`: every input baked into the artifact,
>   where it's pinned, its Renovate status, and what a bump does. Where no clean datasource exists (a
>   rolling URL with no version, a moving `@v1` tag), say so and say what compensates — vendoring plus a
>   hash pin keeps builds reproducible even when nothing is watching upstream. Don't invent a fragile
>   tracker (scraping a download page for a date) just to fill a cell.

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:3 (2102–2103)

Binding: Finding: ingredient-tracked/source-digest-pinned: Renovate git-refs/currentDigest manager moves REF and DIGEST together in pin file.

> Renovate keeps `REF` + `DIGEST` in sync with a `git-refs`/`currentDigest` customManager, so a bump
> updates both and the pin auto-advances. The pin file carries both, e.g. `components/foo/version`:

### git-sources-digest-pin-don-t-tofu-and-don-t-hand-roll-the-clone:5 (2110–2115)

Binding: Finding: EXAMPLE manager JSON canonical same section :3; managerFilePatterns and currentValue/currentDigest capture same pin, not unrelated section.

> ```json
> { "customType": "regex",
>   "managerFilePatterns": ["/^components/[^/]+/version$/"],
>   "matchStrings": ["REPO=(?<packageName>\\S+?)\\.git\\s+REF=(?<currentValue>\\S+)\\s+DIGEST=(?<currentDigest>[0-9a-f]{40})"],
>   "datasourceTemplate": "git-refs" }
> ```

### family-conventions-checked-not-just-written-down:14 (3399–3399)

Binding: Finding:  ingredient-tracked: check9 ❌ requires untrackable explanation.

> | **9.** No `INGREDIENTS.md` row marked ❌ unless it says **untrackable** | An ingredient nobody tracks goes stale silently; a bare ❌ reads as an oversight rather than a decision |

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

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
