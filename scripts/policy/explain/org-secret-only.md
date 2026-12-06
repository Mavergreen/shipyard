# org-secret-only

State: implemented in the explicit remote tier.

A complete repository Actions secret inventory must contain no repository copy of `MAVERICKS_VM_KEY`, `PINS_BOT_PRIVATE_KEY`, or `SPARKLE_PRIVATE_KEY`. Fleet reports only those reserved names. An incomplete or denied inventory blocks the check. The policy reports a conflict for separate resolution and issues no secret write intent.

The public-repository check is separate from organization secret eligibility. For a signing secret with selected access, the exact repository must appear in the organization's selection. Runtime delivery and key validity require their own evidence.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. These historical excerpts predate the current distinction between
the public-repository requirement and coverage by the organization's secret access settings.

### mavergreen-project-conventions:7 (54–59)

Binding: Organization secrets require public visibility; do not prescribe setup of or create shadowing repository secrets.

> **A repo has no secrets to set. Never list one as a setup or release step.** `SPARKLE_PRIVATE_KEY`,
> `MAVERICKS_VM_KEY` and `PINS_BOT_PRIVATE_KEY` are ORGANIZATION secrets, and every public Mavergreen
> repo already sees them; `gh api repos/Mavergreen/<repo>/actions/organization-secrets --jq
> '[.secrets[].name]'` shows it. Agents keep telling the maintainer to add them to a new repo; that is
> wrong. Never add a repo-level secret of those names either: it shadows the org one, so a key rotation
> would miss that repo. The repo must be public for them to arrive (see "Creating a family repo").

### multiple-upstream-lines:14 (971–972)

Binding: Finding:  org-secret-only/repo-public: org SPARKLE_PRIVATE_KEY already visible to public repo; no repo secret setup.

> 6. Nothing to set for `SPARKLE_PRIVATE_KEY`: it is an org secret every public repo already sees (see
>    Sparkle updater).

### sparkle-updater:4 (2160–2165)

Binding: Finding: org-secret-only/repo-public: SPARKLE_PRIVATE_KEY organization secret visible to public repos, private may list but receive empty; never configure or shadow repo secret.

> - **`SPARKLE_PRIVATE_KEY` is an ORGANIZATION secret, visible to every public Mavergreen repo: a new repo
>   sets nothing.** It keeps being listed as a per-repo setup step; it is not one. A private repo gets it
>   empty, on the org's free plan, though
>   `gh api repos/Mavergreen/<repo>/actions/organization-secrets --jq '[.secrets[].name]'` lists it all
>   the same: so check the repo is public (see "Creating a family repo"). Never add a
>   repo-level secret of the same name: it shadows the org one, so a key rotation would miss that repo.

### creating-a-family-repo:7 (3777–3778)

Binding: Finding:  org-secret-only/repo-public: no repo setup for org Sparkle/VM/pins secrets, public access.

> 5. No secrets: the repo already sees the org's `SPARKLE_PRIVATE_KEY`, `MAVERICKS_VM_KEY` and
>    `PINS_BOT_PRIVATE_KEY`, because it is public. Do not tell the maintainer to set any.

### new-project-checklist:7 (3832–3837)

Binding: Finding:  upstream-notes-hook/notes-files/notes-sentence/updater/org-secret-only: port hook, per-tag one-sentence changes files, no new legacy prose README, updater target, no repo secret setup.

> 6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see
>    Release notes); no `release-notes/README.md`, since each release adds its own
>    `release-notes/<TAG>/`, whose notes are `release-notes/<TAG>/changes/<slug>` files of one sentence
>    each, checked by `check-release-sentence.sh` (see Release notes), never a prose
>    `release-notes/<TAG>.md`; Sparkle updater target. (`SPARKLE_PRIVATE_KEY` is an org secret the
>    new repo already sees, being public -- set nothing; see Sparkle updater.)

### common-mistakes:2 (3982–3983)

Binding: Organization secrets must not be listed as repository setup.

> - Telling the maintainer to add `SPARKLE_PRIVATE_KEY` or `MAVERICKS_VM_KEY` to a repo → they are org
>   secrets every public repo already has; a repo-level copy would shadow the org's.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
