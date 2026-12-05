# queue-local

State: implemented for the published Shipyard conventions plugin checkout.

`shipyard-check --root .` verifies that the marketplace selects its tracked
plugin and that the plugin registers the shipped `PreToolUse` permission hook
for issue and pull request creation. The hook's decision must ask for express
permission and give the ignored `.superpowers/QUEUE.md` location. Its tracked
regression suite runs on the required strict Linux test host.

Maintainers and agents place authorized work items in the local queue. The
checkout check certifies the shipped hook's configuration and declared decision.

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

### where-superpowers-working-files-go:3 (3333–3339)

Binding: Finding:  queue-local: work items with evidence in local QUEUE not GitHub issues; agent issue/PR creation only explicit maintainer permission, hook requests it, read ignored queue by name; session instructions govern authorization.

> **Work items go in `.superpowers/QUEUE.md`, never in GitHub issues.** "Queue it", "add it to the
> backlog", "note that for later" all mean a new entry there, with its evidence. Issues are for the
> product's users to file; an agent opens an issue or a pull request only with the maintainer's express
> permission for that one. The plugin's PreToolUse hook (`hooks/work-items-go-in-the-queue.sh`) asks the
> maintainer before any `gh issue create`, `gh pr create` or MCP create_issue/create_pull_request on a
> Mavergreen repo. A `grep` for an existing backlog skips the gitignored `.superpowers/`, so read
> `.superpowers/QUEUE.md` by name (container-tools filed two issues on 2026-10-18 after such a grep).

See `tests/policy-queue-local-test.sh` for the source binding and
`tests/work-items-hook-test.sh` for the actual hook's permission requests.
