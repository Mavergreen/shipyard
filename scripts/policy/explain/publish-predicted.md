# publish-predicted

State: implemented for a verified direct-main counter or port recipe
with its locally observed tags. Indirect provider routes retain their
separate source and outcome evidence.

Runner: `scripts/policy/workflow/main-publish-prediction.sh` via
`scripts/lifecycle-preflight.sh`. Tier: decision.

The verified direct-main scope covers Shipyard's counter and the supported
direct port recipe with locally observed tags. The preflight reports a
blocked finding when a tracked conventional release workflow lacks a
verified recipe. That finding calls for review of the authored version
decision and any dispatch route before proposing the main push.

For its generated shared source port, the native release plan checks the
tracked version recipe and the publisher's direct dependency on its checked
tag and decision. A main workflow dispatch can publish. Other refs remain
feedback-only. Dispatches through other workflows and provider outcomes
require their own evidence.

For Shipyard's own counter release, push preflight binds the main revision,
the tracked shipping recipe and helper closure, the direct publisher, and a
locally observed predecessor. Its guarded Git comparison distinguishes shipping changes
from documentation-only updates. The result covers the direct route and
the observed local tags.

For a verified direct port recipe, the same preflight compares the
prepared automatic version decision to the exact checked local tag.
The planner distinguishes an existing tag from an unminted upstream
without requiring a declared-state manifest for this observation.

The upstream-dispatch source report matches supplied main-push paths against
the tracked release-on-bump workflow. It verifies the exact same-repository
dispatch to the target's boolean upstream-release input and reports the
target's direct push applicability separately. With `--upstream-checkout`
the report also evaluates the exact reviewed Tailscale forward-only recipe.
It reads immutable `VERSION.txt` bytes at the tracked upstream tag and
digest and compares the numeric upstream against the newest observed local
port tag. The report names the selected commit, raw version digest, local
tag digest and yes/no prediction. An unavailable checkout, changed recipe
or incomplete local tag baseline blocks the optional comparison. Native lifecycle push preflight derives the caller's changed paths from the
bound base and proposed main commit. An applicable route requires the
optional upstream checkout to report a decision. Excluded paths affect
only this named upstream route. Provider execution and the complete
remote tag set require separate observations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### pushing-is-a-request-for-ci-feedback-not-a-save-button:5 (988–989)

Binding: Finding:  publish-predicted: determine whether auto-cut main push releases before push, including upstream without release.

> - **Before pushing to `main` in an auto-cut repo, know whether this push releases.** If `UPSTREAM_VERSION`
>   has no release yet, it does.

### release-workflow:9 (1030–1034)

Binding: Finding:  publish-predicted/ingredient-propagation: tailscale historical bump/repackage dispatches can release despite release.yml lacking main push; inspect effective triggers, do not infer solely from direct trigger.

> tailscale's `release.yml` has no `push: branches:[main]` trigger at all — only tags and
> `workflow_dispatch` — but a push to its `main` that moves `components/**` is still a release:
> `release-on-bump.yml` dispatches it with
> `upstream_release=true` the moment `components/tailscale/version` moves, so a new upstream still ships
> automatically there; `repackage-on-ingredient-bump.yml` does the same for an ingredient-only bump.

### release-workflow:10 (1036–1037)

Binding: Finding:  publish-predicted: inspect actual version step before main push if release model unknown.

> If you cannot say from memory which column a repo is in, read its `release.yml` `ver`/version step
> before you push to its `main` — in the left column, that push is a release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
