# repackage-caller

State: implemented for source-bound caller discovery and dispatch wiring.

Runner: `scripts/policy/workflow/repackage-caller.sh`. Tier: workflow.

The conventional workflow path takes precedence if it contains a typed
call to the shared repackage workflow. A uniquely identified alternate is
also supported. Multiple alternate candidates fail discovery. The caller
must watch explicit push paths on main, grant actions write, and target a
tracked release workflow with the requested boolean dispatch input.

The release-notes renderer has a compatibility selector for historical
callers. It gives the conventional `.github/workflows/repackage-on-ingredient-bump.yml`
precedence when a non-comment line in that file names the reusable workflow.
A placeholder falls through to alternate `.yml` candidates. A folded call
still qualifies, and multiple alternate candidates stop rendering with
the candidate names. This text selector does not certify authored workflow
semantics. Use the typed caller check above for that proof.

The check uses the same GitHub path matcher as the native ingredient pin
selector. It rejects watched CI-only GitHub files and requires the caller
to cover release-moving pins declared under `## Declared state`. A release
with no such declaration is checked against its actual tracked selectors
when a caller exists.

```sh
sh scripts/policy/workflow/repackage-caller.sh --root ROOT --out /tmp/repackage-caller.tsv
```

Evidence: `tests/policy-repackage-caller-test.sh` exercises the actual
public check with folded call references, placeholders, explicit
ingredients, own upstream, and trigger and destination mutations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### consuming-a-mavergreen-toolchain-auto-propagation:5 (2006–2013)

Binding: Finding: EXAMPLE YAML canonical consuming-a-mavergreen-toolchain-auto-propagation:4; main pin paths, actions write, shared caller and own-upstream exclusions are substantive requirements.

>   ```yaml
>   on: { push: { branches: [main], paths: [ <ingredient pin files, e.g. components/golang/version> ] } }
>   jobs:
>     repackage:
>       permissions: { actions: write }   # dispatch release.yml — reusable perms can't be elevated by the callee
>       uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
>       with: { own-upstream-paths: <path(s) meaning a NEW own upstream → N=1, excluded; omit if none> }
>   ```

### consuming-a-mavergreen-toolchain-auto-propagation:6 (2014–2022)

Binding: Finding: repackage-caller/ingredient-propagation: reusable workflow dispatches local_release=true only for ingredient not own upstream, release workflow computes N+1 and publishes inline; no token tag push, CI-only action changes excluded from caller paths.

>   The reusable workflow decides "ingredient changed and not the own upstream?" and, if so, **dispatches**
>   the consumer's `release.yml` via `gh workflow run … -f local_release=true`. It does NOT push a tag: a
>   `GITHUB_TOKEN`-pushed tag can't trigger `release.yml` (GitHub's recursion guard), whereas
>   `workflow_dispatch` IS `GITHUB_TOKEN`-triggerable. So the consumer's `release.yml` needs a
>   `workflow_dispatch` `local_release` input that computes `-mavericks.(N+1)` and **publishes inline** in
>   that same run (golang/legacysupport have it via `version.sh local`; dispatch-cut repos must add it —
>   the same fix repairs any `release-on-bump.yml` that relies on a pushed tag). CI-only bumps (`.github/**` action
>   `uses:`) aren't in the caller's `paths:`, so they never repackage. This automates the `-mavericks.N` axis,
>   driven by a dependency instead of a hand-run `local_release`.

### consuming-a-mavergreen-toolchain-auto-propagation:7 (2023–2033)

Binding: Finding: repackage-caller/notes-fail-closed: conventional caller path, content must name reusable workflow on noncomment continuation-capable line; placeholder falls through, ambiguous alternate callers fatal.

> - **Name that caller `.github/workflows/repackage-on-ingredient-bump.yml`.** The notes generator reads
>   the caller to learn this repo's ingredient pins, and the conventional path wins outright — a repo
>   that names it something else falls through to *discovery*, and discovery that finds more than one
>   candidate stops the release rather than guessing (an earlier-sorting decoy once reported its own
>   paths as the ingredients that moved: confidently wrong notes, the worse of the two failure shapes).
>   A candidate is recognised by **naming the reusable workflow on a line that is not a comment** — not
>   by a line matching `uses:.*<filename>`, because `uses: >-` with the URI on the continuation line is
>   a genuine call that puts the two on different lines, and anchoring on `uses:` read a wired-up repo
>   as having no caller and shipped "packaging changes only" over a real libressl bump, at exit 0.
>   Existence at the conventional path is only a name: a scaffolded placeholder that calls nothing falls
>   through the same content test rather than claiming this repo is wired up when it is not.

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
