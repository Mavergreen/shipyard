# publish-eligible

State: implemented for source-bound workflow graph scenarios. Tier: workflow.

`workflow/model.sh graph --scope publish-eligible` binds signing and publishing
operations to the source trigger, a successful reviewed version step and its
actual output name. A positive decision permits publishing on a main push or
an explicit dispatch. The graph checks the current workflow triggers through
the native event reader. The scenario set covers shipping and idle main pushes,
branch and tag pushes, ordinary and fork pull requests, privileged PR events,
schedules, main and other-ref dispatches, and a dispatch that declines to ship.
The report describes the source graph under those declared scenario values.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:3 (1015–1017)

Binding: Finding:  release-model-declared/publish-eligible: auto-cut on main new upstream with build-derived decision, when Renovate merge itself should release.

> - **Auto-cut on main** — a push to `main` whose upstream has no release yet cuts
>   `<upstream>-mavericks.1` by itself. The publish decision lives in the build job
>   (`steps.ver.outputs.release`). Use this when Renovate merging the bump should *itself* release.

### release-workflow:14 (1048–1050)

Binding: Finding:  publish-eligible/version-mode-shared: version step computes version and rel; force rel=no except main push or explicit dispatch, output full/tag/release; reconcile later release-version shared derivation.

> - A **`ver` step** (id `ver`) runs `version.sh auto|local`, then **forces `rel=no` unless this run is a
>   push to `refs/heads/main` or an explicit `workflow_dispatch`** (so PRs and non-main-branch pushes never
>   publish); writes `VERSION`; sets outputs `full`/`tag`/`release`.

### release-workflow:21 (1085–1086)

Binding: Finding:  publish-eligible/signing-no-key-exposure: sign/appcast and publish only when release=yes, fork PR resolves no and cannot access private signing key.

> - Sign/appcast and publish steps gate on `steps.ver.outputs.release == 'yes'`. Fork PRs never touch
>   `SPARKLE_PRIVATE_KEY` (they resolve `release=no`).

### skip-a-build-of-a-tree-that-is-already-green:3 (1336–1355)

Binding: Finding: EXAMPLE YAML canonical skip-a-build-of-a-tree-that-is-already-green:2; checkout/install/publish decision precede action, read permissions and exact jobs, build guarded by reuse.

> ```yaml
>   version:
>     permissions: { contents: read, actions: read }
>     outputs:
>       reuse: ${{ steps.same-tree.outputs.reuse }}
>     steps:
>       - uses: actions/checkout@v7
>       - uses: Mavergreen/shipyard/.github/actions/install@v1
>       # ... the step with id: ver that sets outputs.publish (true/false or yes/no) ...
>       - id: same-tree
>         uses: Mavergreen/shipyard/.github/actions/same-tree@v1
>         with:
>           publish: ${{ steps.ver.outputs.publish }}
>           require-jobs: |
>             build-cross
>             build (x86_64)
>   build:
>     needs: version
>     if: ${{ needs.version.outputs.reuse == '' }}
> ```

### a-release-is-a-declared-state-not-an-event:7 (1476–1482)

Binding: Finding: publish-eligible/release-wire-migration: automatic publishing main only, human dispatch any ref; wire format bump recomputes and rerecords tag digests, never republish; unreadable marker blocks until migration.

> - **Two rules an implementer otherwise gets wrong.** An automatic publish also requires
>   `refs/heads/main` — the digest says whether a state *should* be released, not whether it is
>   *declared*; a `workflow_dispatch` may target any ref, because a human choosing one IS the
>   declaration. And the rendering is a **wire format**: changing it invalidates every recorded digest,
>   so a format bump means recompute, never republish — recompute each affected release's digest with
>   `--ref <tag>` and re-record it. Until then `release-needed.sh` refuses to publish rather than read
>   an unreadable marker as an absent one.

### common-mistakes:7 (3991–3991)

Binding: PR builds resolve release=no and do not publish.

> - Adding a PR trigger without the `rel=no unless main` guard → a PR build tries to publish.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
