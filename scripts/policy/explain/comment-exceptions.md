# comment-exceptions

State: implemented for opted-in repository comment review.

Runner: `scripts/policy/rules/comment-contract.sh`. Tier: decision.

The linter recognizes shebangs, machine directives, header usage
blocks and shell heredoc payloads. Whether a comment is necessary
or correct remains a review decision.

Family check 15 accepts at most one repo-wide comments deviation.
Under `## Conformance deviations` in `INGREDIENTS.md`, write
`- comments: <reason>`. The parser requires a reason and rejects
scoped forms, including a literal wildcard, and duplicate rows.
An accepted deviation turns off check 15 for the checkout.

Run `sh scripts/check-comments.sh --contract comment-exceptions`
to inspect structural exemptions. Run
`sh scripts/check-family-conventions.sh` to check the repo-wide
declaration through the same entry point used in CI.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:12 (3296–3306)

Binding: Finding:  comment-exceptions: shebang/directives/usage/heredoc exempt structurally; trailing inline comments outside scanner due parser limit, not sanctioned hiding places; usage contract only, do not infer prose correctness.

> **Exempt, structurally: shebangs, machine directives, `# usage:` blocks, and heredoc bodies** — `#!`,
> `# shellcheck …`, a `# usage:` block, and the payload of a heredoc (`package-pkg.sh` writes a whole
> script inside one; a shell can't open a heredoc from inside a comment, so the scanner doesn't read one
> as commentary either). **These are limitations, not sanctioned homes for prose that would fail as a
> whole-line comment.** An inline trailing comment (`cmd # because…`) sits outside the gate for the same
> reason: finding a `#` reliably inside a shell line needs a parser, not a regex, and that gap is tolerated
> rather than offered as a place to move rationale that couldn't earn its own `# platform:`/`# spec:`
> line. `# usage:` blocks are exempt because they carry the *contract* a reader needs before running a
> script — what to pass, what comes back — not because they're a home for design rationale; a few have
> absorbed some anyway, and nothing mechanical catches it. Say it plainly: this is the one exemption
> nobody can police.

### comments-cite-a-reason-or-they-don-t-exist:14 (3313–3324)

Binding: Finding:  comment-reason/comment-exceptions: explicit paths or tracked sh/yml default, 0 clean 1 violations 2 unreadable named path; opt-in local comment-reasons, repo-wide reasoned comments deviation only, scoped form fails.

> **Enforced by `scripts/check-comments.sh`, run as check 15 below.** Optional paths, defaulting to every
> tracked `*.sh` and `*.yml`; exits 0 clean, 1 on any untagged or unrecognised comment, 2 on a usage error
> (a path named on the command line that isn't a readable file — a typo'd glob must not read as "clean").
> **It is opt-in, by a repo-local `comment-reasons` file** (one recognised tag per line: `platform`,
> `spec`). `check-family-conventions.sh` runs in all fourteen consumer repos through the moving `@v1` tag,
> so a check that fired the day it landed would redden every consumer at once — a repo adopts by sweeping
> its own tree and committing its own `comment-reasons`; until then check 15 exits 0 in that repo,
> silently. A repo that wants one declared exception states it under `INGREDIENTS.md`'s `## Conformance
> deviations`, in the same `- comments: <reason>` line shape `check-artifact-conformance.sh` already
> reads — but not its grammar: that checker's `<check>:<glob>` scoping is rejected here, not honoured, so
> the deviation is repo-wide, takes no glob, and a scoped form (`- comments:vendor/* …`) fails the gate
> rather than narrowing it.

### family-conventions-checked-not-just-written-down:25 (3410–3410)

Binding: Finding:  comment-reason/comment-exceptions: check15 opt-in comment-reasons, platform/spec tags, repo-wide comments deviation.

> | **15.** Every comment cites `# platform:` or `# spec:`, delegated to `check-comments.sh`; **opt-in**, only in a repo with its own `comment-reasons` file | See "Comments cite a reason", above, for the full rule. Three false claims that reached review — each confidently wrong, each living in a comment rather than in code — are the reason this check exists at all: a comment is the one artifact that stays wrong while every test passes. Opt-in so `@v1` reaching all fourteen consumers doesn't redden a repo that hasn't swept yet; a swept repo states one declared exception under `INGREDIENTS.md`'s `## Conformance deviations` (`- comments: <reason>`) |

Run `shipyard-check --list` to discover this decision contract.
