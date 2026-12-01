# publish-predicted

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:5 (982–983)

Binding: Finding:  publish-predicted: determine whether auto-cut main push releases before push, including upstream without release.

> - **Before pushing to `main` in an auto-cut repo, know whether this push releases.** If `UPSTREAM_VERSION`
>   has no release yet, it does.

### release-workflow:9 (1024–1028)

Binding: Finding:  publish-predicted/ingredient-propagation: tailscale historical bump/repackage dispatches can release despite release.yml lacking main push; inspect effective triggers, do not infer solely from direct trigger.

> tailscale's `release.yml` has no `push: branches:[main]` trigger at all — only tags and
> `workflow_dispatch` — but a push to its `main` that moves `components/**` is still a release:
> `release-on-bump.yml` dispatches it with
> `upstream_release=true` the moment `components/tailscale/version` moves, so a new upstream still ships
> automatically there; `repackage-on-ingredient-bump.yml` does the same for an ingredient-only bump.

### release-workflow:10 (1030–1031)

Binding: Finding:  publish-predicted: inspect actual version step before main push if release model unknown.

> If you cannot say from memory which column a repo is in, read its `release.yml` `ver`/version step
> before you push to its `main` — in the left column, that push is a release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
