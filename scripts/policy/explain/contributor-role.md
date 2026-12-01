# contributor-role

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `contributor-access-who-may-push-to-main:1` (lines 715–715): ## Contributor access: who may push to `main`
- `contributor-access-who-may-push-to-main:2` (lines 717–720): A green-gated `main` (above) changes what "giving someone access" means: **the Write role is not direct-push to `main`.** A Write collaborator can push branches and open/merge PRs, but a *direct* push to `main` is rejected — the required ch
- `contributor-access-who-may-push-to-main:3` (lines 722–724): - **Gated contributor (the default — use it for outside contributors).** Grant Write; they work branch → PR → green build → merge (auto-merge lands it once green). Their changes stay behind the build gate.
- `contributor-access-who-may-push-to-main:4` (lines 725–727): ```sh gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=push # invite at Write ```
- `contributor-access-who-may-push-to-main:5` (lines 728–729): - **Direct-push contributor.** They must be **exempt from the required check**, and *how* depends on which protection `main` uses:
- `contributor-access-who-may-push-to-main:6` (lines 730–732): - **Ruleset** (org- or repo-level; the tell is a push that reports *"bypassed rule violations"*): add them to the ruleset's **bypass list**. Least privilege: give the **Maintain** role a bypass entry with mode **Always**, then grant Maintai
- `contributor-access-who-may-push-to-main:7` (lines 733–738): ```sh gh api -X PUT repos/OWNER/REPO/collaborators/USER -f permission=maintain gh api orgs/ORG/rulesets --jq '.[] | "\(.id)\t\(.name)"' # find the ruleset id (needs admin:org) gh api orgs/ORG/rulesets/<id> --jq '.bypass_actors' # inspect th
- `contributor-access-who-may-push-to-main:8` (lines 739–741): - **Classic branch protection** (`…/branches/main/protection` with `enforce_admins:false`, above): admins are already exempt, so granting **Admin** gives direct push — that is the "maintainers keep direct-push" this doc means.
- `contributor-access-who-may-push-to-main:9` (lines 742–743): - **Bypass mode is load-bearing:** **Always** = may push straight to `main`; **For pull requests only** = may only bypass a *PR merge*, never a raw push.
- `contributor-access-who-may-push-to-main:10` (lines 744–745): - **Org rulesets are org-wide:** editing the bypass list changes `main` across every `mavericks-*` repo unless the ruleset is scoped; use a repo-level ruleset for per-repo control.
- `contributor-access-who-may-push-to-main:11` (lines 746–747): - **The trade-off:** adding someone to bypass removes the build gate for *their own* direct commits — the protection you just built. Default to Write + PR; reserve bypass/admin for trusted maintainers.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
