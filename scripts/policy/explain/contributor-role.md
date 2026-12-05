# contributor-role

State: implemented for exact supplied Fleet contributor role receipt verification.

Use Fleet's read-only review preflight with --collaborator and
--authored-thread to collect the exact actor, thread and effective role.
Pass the exact JSON to the native operation:

    sh scripts/policy/remote.sh contributor-report --repo OWNER/REPO \
      --thread pull:NUMBER --actor LOGIN --actor-id ID \
      --expected-role write --readback-sha256 SHA256

Use issue:NUMBER for an issue. This verifies the supplied human account and
thread, provider association, and an independently observed effective
repository role. The expected role can be write, maintain or admin. A
different observed built-in role fails the comparison. Unreadable roles
and custom role names block. The report preserves MEMBER and COLLABORATOR
as distinct association labels and grants no execution authority. Private
organization membership, grant origin, direct push, and bypass scope
require their own proof.

Native verifier: scripts/policy/contributor-report.sh. Tier: remote.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### contributor-access-who-may-push-to-main:2 (723–726)

Binding: The supplied receipt checks the exact human, thread and effective
repository role. Actual direct push and bypass remain separate observations.

> A green-gated `main` (above) changes what "giving someone access" means: **the Write role is not
> direct-push to `main`.** A Write collaborator can push branches and open/merge PRs, but a *direct*
> push to `main` is rejected — the required check is unmet and they are not exempt. Direct push is a
> separate, deliberate grant. Decide per person:

### contributor-access-who-may-push-to-main:3 (728–730)

Binding: Finding:  contributor-role/pr-build-required: outside contributors default Write, branch to PR to green build and merge.

> - **Gated contributor (the default — use it for outside contributors).** Grant Write; they work
>   branch → PR → green build → merge (auto-merge lands it once green). Their changes stay behind the
>   build gate.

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

### contributor-access-who-may-push-to-main:8 (745–747)

Binding: Finding:  contributor-role/bypass-scope: classic protection enforce_admins false permits admins direct push; distinct from ruleset least privilege.

>   - **Classic branch protection** (`…/branches/main/protection` with `enforce_admins:false`, above):
>     admins are already exempt, so granting **Admin** gives direct push — that is the "maintainers keep
>     direct-push" this doc means.

### contributor-access-who-may-push-to-main:11 (752–753)

Binding: Finding:  contributor-role: default Write + PR; reserve bypass/Admin for trusted maintainers, since it removes build gate for own direct commits.

> - **The trade-off:** adding someone to bypass removes the build gate for *their own* direct commits —
>   the protection you just built. Default to Write + PR; reserve bypass/admin for trusted maintainers.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
