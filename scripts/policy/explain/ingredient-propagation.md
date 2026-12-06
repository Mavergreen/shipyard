# ingredient-propagation

State: implemented for the shared repackage decision-to-dispatch authority.

Runner: `scripts/policy/workflow/repackage-propagation.sh --workflow FILE
--out NEW_REPORT`. Tier: workflow.

The source-bound check verifies that the shared workflow runs on a main push,
checks out full history, installs the shared decision helper, and uses the
caller token to dispatch the selected release workflow on main only after the
ingredient decision returns `DISPATCH`. It verifies the default
`local_release=true` input and the source of the pre-push commit. The fixture
runs the checked-in step against local Git histories with a recording GitHub
CLI substitute. Companion caller and version checks verify the consumer's
tracked ingredient filter, declared dispatch input, and mode selection.

For an upstream-triggered port, a change to a build ingredient does not
move its own upstream version. To ship those changes automatically,
configure the shared repackage caller to dispatch the consumer's release
workflow. This contract measures the caller, ingredient decision and
dispatch command. Downstream publication and any separate reconcile
model follow their own decision paths.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:9 (1030–1034)

Binding: Finding:  publish-predicted/ingredient-propagation: tailscale historical bump/repackage dispatches can release despite release.yml lacking main push; inspect effective triggers, do not infer solely from direct trigger.

> tailscale's `release.yml` has no `push: branches:[main]` trigger at all — only tags and
> `workflow_dispatch` — but a push to its `main` that moves `components/**` is still a release:
> `release-on-bump.yml` dispatches it with
> `upstream_release=true` the moment `components/tailscale/version` moves, so a new upstream still ships
> automatically there; `repackage-on-ingredient-bump.yml` does the same for an ingredient-only bump.

### consuming-a-mavergreen-toolchain-auto-propagation:4 (2003–2005)

Binding: Finding: ingredient-propagation: ingredient bump dispatches shared repackage workflow, not tag push, since own upstream auto-cut alone does not publish dependency changes.

> - **Auto-propagation via the shared reusable workflow (dispatch, NOT tag).** A toolchain bump alone does
>   NOT auto-cut a consumer release: the consumer's own auto-cut is driven by ITS upstream (N=1), not a
>   dependency. To ship the rebuilt product automatically, add a ~10-line caller:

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

Run `shipyard-check --list` for the current registry state.
