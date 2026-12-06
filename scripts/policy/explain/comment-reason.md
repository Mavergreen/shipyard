# comment-reason

State: implemented for opted-in repository comment review.

Runner: `scripts/policy/rules/comment-contract.sh`. Tier: decision.

The linter accepts only the configured subset of the two recognised reasons, platform and spec. An untagged comment, an unknown tag, an empty platform reason or a registry attempting to add a third tag is refused. A reviewer still judges whether a claimed platform fact is true and worth retaining.

In a product checkout with `.github/workflows/release.yml`, family
check 15 runs the linter when the checkout has a regular
`comment-reasons` file. List one recognized reason per line. A
product without the file can adopt the rule after its comment sweep.

Run `sh scripts/check-comments.sh [path...]` from an opted-in
checkout. With no paths the linter reads tracked shell and YAML
inputs ending in `.sh` or `.yml` outside verified vendored trees.
It exits 0 for a clean scan, 1 for findings and 2 for a usage or
inventory error, including a named path it cannot read. It asks Git
for unquoted UTF-8 names and refuses a path Git still quotes.

Use `--contract comment-reason` to select the recognized-reason
check. Check 15 also reads the optional repo-wide deviation covered
by `shipyard-check --explain comment-exceptions`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### comments-cite-a-reason-or-they-don-t-exist:7 (3272–3273)

Binding: Finding:  comment-reason: surviving reason set platform/spec closed, only maintainer extends it.

> **When a comment survives that question, it cites one of two reasons — the set is closed, and only
> Amitai extends it:**

### comments-cite-a-reason-or-they-don-t-exist:8 (3275–3279)

Binding: Finding:  comment-reason: platform tag cites external platform/tool fact only, decision goes in test failure or separately cited spec, not fact tag.

> - **`# platform:`** — an external fact about the platform or a tool, and only that: BSD `mktemp` needs a
>   template, `lipo -archs` is absent on 10.9, Rosetta's `uname -m` lies, `gh release list --json` has no
>   `body` field. Free prose on the tag line. The *decision* such a fact justifies is not this comment —
>   it belongs in a `fail()`/FAIL message, its own separately-cited `# spec:`, or nowhere. Packing "…and
>   that's why we do X" onto the same line is exactly how a closed set drifts into a catch-all.

### comments-cite-a-reason-or-they-don-t-exist:10 (3288–3289)

Binding: Finding:  comment-reason: unknown tag fails and asks to propose new reason to maintainer, not invent tag.

> An unrecognised tag fails the gate, and the failure says so directly: **propose a new reason to Amitai,
> do not invent a tag.**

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

### new-project-checklist:3 (3817–3820)

Binding: Finding:  comment-reason: new projects commit comment-reasons platform/spec from first commit, opt in gate rather than incur comment debt.

> 2. `comment-reasons` (one recognised tag per line: `platform`, `spec`), from the first commit — see
>    "Comments cite a reason", above. A new project has no comment debt to sweep, so it does not start by
>    writing file headers explaining what the code does and sweeping them out later; it starts with the
>    file in place and check 15 already green.

Run `shipyard-check --list` to discover this decision contract.
