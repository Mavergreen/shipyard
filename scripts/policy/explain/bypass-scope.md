# bypass-scope

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### contributor-access-who-may-push-to-main:5 (734–735)

Binding: Finding:  bypass-scope: direct push contributor must be exempt from required check; mechanism depends on protection.

> - **Direct-push contributor.** They must be **exempt from the required check**, and *how* depends on
>   which protection `main` uses:

### contributor-access-who-may-push-to-main:7 (739–744)

Binding: Finding: EXAMPLE adds Maintain, discovers/inspects ruleset then adds Always bypass. Canonical :6, not generic :2; never replace existing bypass actors blindly.

>     ```sh
>     gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=maintain
>     gh api orgs/ORG/rulesets --jq '.[] | "\(.id)\t\(.name)"'   # find the ruleset id (needs admin:org)
>     gh api orgs/ORG/rulesets/<id> --jq '.bypass_actors'        # inspect the bypass list, then ADD a
>     #   Maintain-role entry (mode Always) via Settings → Rules, or PATCH this ruleset's bypass_actors
>     ```

### contributor-access-who-may-push-to-main:8 (745–747)

Binding: Finding:  contributor-role/bypass-scope: classic protection enforce_admins false permits admins direct push; distinct from ruleset least privilege.

>   - **Classic branch protection** (`…/branches/main/protection` with `enforce_admins:false`, above):
>     admins are already exempt, so granting **Admin** gives direct push — that is the "maintainers keep
>     direct-push" this doc means.

### contributor-access-who-may-push-to-main:10 (750–751)

Binding: Finding:  bypass-scope: org ruleset bypass affects all scoped repositories; use repo-level rule for per-repo control.

> - **Org rulesets are org-wide:** editing the bypass list changes `main` across every `mavericks-*` repo
>   unless the ruleset is scoped; use a repo-level ruleset for per-repo control.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
