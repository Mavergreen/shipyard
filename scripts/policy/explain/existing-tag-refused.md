# existing-tag-refused

Runner: `scripts/policy/workflow/publisher-retry.sh`. Tier: workflow.

The shared publishing job queues by version within the caller repository. A waiting job
checks the caller's exact tag after the preceding same-tag job exits. A refused guard
blocks all release attempts and their draft cleanup. The native model checks the queue
and the complete step outcomes. The real Git fixture checks free, lightweight and
annotated tags, including a tag on the caller's own checkout, and a repository it
cannot read. A refused tag requires a new dispatch to derive and build the next version.

GitHub Actions scopes the queue to jobs using the group. It permits up to 100
pending jobs. Direct tag writes and publishers using a different group fall outside
that queue.

```sh
sh scripts/policy/workflow/publisher-retry.sh --contract existing-tag-refused --workflow .github/workflows/publish-release.yml --out /tmp/publisher-tag.tsv
```

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### versioning:12 (819–822)

Binding: Finding:  existing-tag-refused/version-rechecked: concurrent counter derivations can collide; later publish refuses, next shipping push includes both, rename notes to new N; retain unreleased-change revisit.

> - **`counter`: two quick pushes can derive the same N.** Both runs see the same last tag; the later
>   one is refused at publish (the tag exists), and the next shipping push releases both changes under
>   the next N. Notes committed under the refused N must then be renamed to the N that push derives.
>   Revisit if a refused run ever leaves a change unreleased after the next shipping push.

### release-workflow:19 (1071–1075)

Binding: Finding:  existing-tag-refused: concurrent dispatches colliding N cause losing publish refusal and rebuild/re-dispatch; never relabel baked pkg/appcast version.

> - **Nothing replaced that lock, and nothing needed to.** Two dispatches can now compute the same
>   `-mavericks.(N+1)`; both build, and shipyard's `publish-release.yml` refuses the loser at publish time
>   with a message naming the tag. A wasted build with a red X beats a release that silently never happened.
>   The version is baked into the pkg's version, the pkg filename and the appcast's `<sparkle:version>`,
>   so a collision must **rebuild** — re-dispatch — and must never be relabeled.

### an-existing-tag-refuses-the-publish:2 (1590–1593)

Binding: Finding: existing-tag-refused/no-tag-trigger: any existing tag blocks including own, collision requires rebuild and redispatch, never tag trigger; revisit if needed release path returns.

> Any existing tag refuses the publish, with no exception for the run's own tag. Two runs can derive the
> same version and both build it; the loser publishes nothing and re-dispatches, since the version is
> already baked into its pkg and appcast. A pushed tag is a hand-chosen version, so no workflow triggers
> on one (check 40d). Revisit if a release path that needs a tag-triggered run returns.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
