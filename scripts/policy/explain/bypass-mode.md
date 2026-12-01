# bypass-mode

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### contributor-access-who-may-push-to-main:6 (730–732)

Binding: Finding:  bypass-mode/contributor-role: ruleset least privilege Maintain role with Always bypass, not Admin; scope correctly.

>   - **Ruleset** (org- or repo-level; the tell is a push that reports *"bypassed rule violations"*):
>     add them to the ruleset's **bypass list**. Least privilege: give the **Maintain** role a bypass
>     entry with mode **Always**, then grant Maintain — not admin.

### contributor-access-who-may-push-to-main:7 (733–738)

Binding: Finding: EXAMPLE adds Maintain, discovers/inspects ruleset then adds Always bypass. Canonical :6, not generic :2; never replace existing bypass actors blindly.

>     ```sh
>     gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=maintain
>     gh api orgs/ORG/rulesets --jq '.[] | "\(.id)\t\(.name)"'   # find the ruleset id (needs admin:org)
>     gh api orgs/ORG/rulesets/<id> --jq '.bypass_actors'        # inspect the bypass list, then ADD a
>     #   Maintain-role entry (mode Always) via Settings → Rules, or PATCH this ruleset's bypass_actors
>     ```

### contributor-access-who-may-push-to-main:9 (742–743)

Binding: Finding:  bypass-mode: Always permits raw push; PR-only bypass does not. Preserve modes.

> - **Bypass mode is load-bearing:** **Always** = may push straight to `main`; **For pull requests only**
>   = may only bypass a *PR merge*, never a raw push.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
