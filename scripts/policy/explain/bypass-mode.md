# bypass-mode

State: planned migration; this entry does not claim portable enforcement.

The native [bypass receipt](bypass-scope.md) compares the effective
repository permission and the selected ruleset actor's configured mode with
explicit expectations. Always applies to raw pushes within that ruleset.
PR-only applies to eligible pull request merges. The report leaves the
actor's effective direct-push authorization across all rules unproven.
A numeric RepositoryRole actor identity remains a supplied expectation.

Native verifier: scripts/policy/bypass-report.sh. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### contributor-access-who-may-push-to-main:6 (736–738)

Binding: Finding:  bypass-mode/contributor-role: ruleset least privilege Maintain role with Always bypass, not Admin; scope correctly.

>   - **Ruleset** (org- or repo-level; the tell is a push that reports *"bypassed rule violations"*):
>     add them to the ruleset's **bypass list**. Least privilege: give the **Maintain** role a bypass
>     entry with mode **Always**, then grant Maintain — not admin.

### contributor-access-who-may-push-to-main:7 (739–744)

Binding: Finding: EXAMPLE adds Maintain, discovers/inspects ruleset then adds Always bypass. Canonical :6, not generic :2; never replace existing bypass actors blindly.

>     ```sh
>     gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=maintain
>     gh api orgs/ORG/rulesets --jq '.[] | "\(.id)\t\(.name)"'   # find the ruleset id (needs admin:org)
>     gh api orgs/ORG/rulesets/<id> --jq '.bypass_actors'        # inspect the bypass list, then ADD a
>     #   Maintain-role entry (mode Always) via Settings → Rules, or PATCH this ruleset's bypass_actors
>     ```

### contributor-access-who-may-push-to-main:9 (748–749)

Binding: Finding:  bypass-mode: Always permits raw push; PR-only bypass does not. Preserve modes.

> - **Bypass mode is load-bearing:** **Always** = may push straight to `main`; **For pull requests only**
>   = may only bypass a *PR merge*, never a raw push.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
