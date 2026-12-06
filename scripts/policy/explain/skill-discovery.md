# skill-discovery

State: implemented in newly generated scaffold projects. The owned project settings identify the Mavergreen Shipyard marketplace and its conventions plugin, with no skill copied into the project. The ordinary and strict scaffold checks verify the tracked project settings and refuse a local `.claude/skills/mavergreen-conventions/SKILL.md` shadow. Other project skills remain available. Existing manifests without the discovery marker retain their original owned files. Installing the plugin in a contributor’s account remains a separate user action.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: decision.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### preamble:1 (1–4)

Binding: Invoke the conventions skill for its declared task scope; route queued work into ignored local working files rather than GitHub issues.

> ---
> name: mavergreen-conventions
> description: Use when creating or modifying a Mavergreen project — its release workflow, Renovate/automerge config, versioning, shipyard usage, or Sparkle updater — when deciding whether a deviation from the family conventions is warranted, or when asked to queue, track or note a work item, backlog entry, todo, bug or feature for later (it goes in .superpowers/QUEUE.md, never a GitHub issue).
> ---

### new-project-checklist:11 (3854–3855)

Binding: Finding:  skill-discovery/plugin-install-user: commit project settings for marketplace and enabled plugin, never copy SKILL.md.

> 10. Check in `.claude/settings.json` pointing at the `mavergreen` marketplace (hosted in
>    `mavericks-shipyard`) so contributors' agents load these conventions — do NOT copy the SKILL.md:

### executable-convention-discovery:2 (4003–4008)

Binding: Discover the implemented checkout slice and its limits; retain existing gates until their replacements are implemented and adopted.

> `shipyard-check --root .` (source: `sh scripts/policy-check.sh --root .`) exposes
> the executable checkout slice. `--list` reports implemented and deferred contracts;
> `--explain RULE` gives rationale. README's Executable conventions entry documents
> inputs, compatibility decisions and original-input staging. Keep the existing
> gates until their replacements are implemented and adopted; the inventory alone
> does not enforce a contract.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
