# first-readme-reviewed

State: implemented in lifecycle preflight and the shared publisher. The check requires complete release history and inspects the README at the proposed release commit when no earlier release exists. The marker records that review remains due.

The scaffold puts the review marker in visible README prose below the
project heading. The shared publisher checks the committed README at
`target-commitish` (or `github.sha`) against the exact checked-out caller
revision. It refuses an absent, linked or still-marked README on the first
release. The marker match is the literal phrase
`not been read or edited by a human`. Its removal is a human attestation.

The publisher uses its job token to read the Releases API and treats an
unreadable or malformed release response as blocked. An existing release
satisfies the first-release exception. An unrelated tag leaves the README
requirement in force.

Runner: `scripts/policy/lifecycle-plan.sh`. Publish gate: `scripts/publish-check-readme.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:15 (973–973)

Binding: Finding:  first-readme-reviewed: human-reviewed README before first release.

> 7. Get a README a human has read (`publish-release.yml` refuses a first release without one).

### publishing-a-release:5 (1523–1525)

Binding: Finding: first-readme-reviewed: first release refused while human-review marker remains visible prose under README heading, not HTML comment.

> - **A repo's FIRST EVER release needs a README a human has read.** `publish-release.yml` refuses it
>   while the README still carries the generated marker line — plain visible prose under the heading,
>   not an HTML comment, so it renders on the repo's front page:

### publishing-a-release:7 (1532–1550)

Historical description of the earlier publishing workflow. The current checkout and verification are described above.

Binding: Finding: first-readme-reviewed: new README marker removed after human reads/edits; existing release not arbitrary tag exempts first-release check; authenticated Releases API and README at target commit, missing README fails, no git-author proof.

>   A new repo ships that line; a human reads the README, makes it say what the project is, and
>   deletes it. The gate keys on the substring `not been read or edited by a human`, so the wording
>   around it is yours. Only the first release is gated — "has released before" is read as "has any
>   release" (the Releases API, `gh api repos/<repo>/releases?per_page=1`), because a repo that has
>   published has a README somebody shipped. **Not "has any tag"**: an earlier version of the check
>   tested that, and it fails open — a repo carrying an unrelated tag (a `backup/*` from a rebase, an
>   old annotation, anything a human pushed once) looks like it has already published and the gate
>   silently switches itself off, the worst behaviour available to a guard. Three such tags were found
>   sitting in one family checkout. This job checks out shipyard, never the calling repo, so there is
>   no working tree to read locally; `GH_TOKEN` is the job's own token, because the unauthenticated
>   API limit (60/hour) is shared across every runner's outbound IP and an authenticated read is the
>   difference between a guard and a coin flip. The README itself is fetched at the commit being
>   released (`target-commitish`, defaulting to `github.sha`), not the default branch's head — the
>   release is cut from that commit, and that is the README the release will be read beside; a missing
>   README is the underlying script's to refuse, so an empty fetch still runs it. Nothing inspects git
>   authorship: it cannot tell a human's edit from an assistant committing a human's words, and the
>   publish job has no checkout of your repo to inspect anyway. The point is narrow and worth it — the
>   README is the page every visitor lands on, and nobody reads their own front door until something
>   makes them.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
