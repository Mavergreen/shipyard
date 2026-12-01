# comment-reason

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-comments.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `comments-cite-a-reason-or-they-don-t-exist:1` (lines 3218–3218): ## Comments cite a reason, or they don't exist
- `comments-cite-a-reason-or-they-don-t-exist:2` (lines 3220–3223): **Default: no comment.** Prefer making the code say it instead — a named function, a named variable, a test whose FAIL message is the sentence you were about to write in a comment. A comment is the one artifact in a repo that can be confide
- `comments-cite-a-reason-or-they-don-t-exist:3` (lines 3225–3226): **The test that decides: only things that can't be expressed as tests.** Two shapes an author reaches for a comment to justify, and the conversion for each:
- `comments-cite-a-reason-or-they-don-t-exist:4` (lines 3228–3232): - *"This looks redundant, but it's load-bearing"* → write the mutation-verified test that fails when the line is deleted, then delete the comment. **Mutation-verify it, don't just read it**: break the behaviour the comment was protecting an
- `comments-cite-a-reason-or-they-don-t-exist:5` (lines 3233–3234): - *A wire-format or compatibility warning* ("this must stay in sync with…", "a stale value here reads as valid") → write the golden test that pins the format, then delete the comment.
- `comments-cite-a-reason-or-they-don-t-exist:6` (lines 3236–3238): **A conversion moves the knowledge, it does not drop it.** The *why* goes into the new test's FAIL message, so it's still there the moment someone needs it — a test that fails with only "assertion failed" has thrown the comment's content aw
- `comments-cite-a-reason-or-they-don-t-exist:7` (lines 3240–3241): **When a comment survives that question, it cites one of two reasons — the set is closed, and only Amitai extends it:**
- `comments-cite-a-reason-or-they-don-t-exist:8` (lines 3243–3247): - **`# platform:`** — an external fact about the platform or a tool, and only that: BSD `mktemp` needs a template, `lipo -archs` is absent on 10.9, Rosetta's `uname -m` lies, `gh release list --json` has no `body` field. Free prose on the t
- `comments-cite-a-reason-or-they-don-t-exist:9` (lines 3248–3254): - **`# spec:`** — a pointer to where a decision lives, and the **tag line itself must carry a locatable citation**: a path, a filename with a known extension, a `YYYY-MM-DD` date, or a numbered decision/check/ruling (`check 14`, `decision 3
- `comments-cite-a-reason-or-they-don-t-exist:10` (lines 3256–3257): An unrecognised tag fails the gate, and the failure says so directly: **propose a new reason to Amitai, do not invent a tag.**
- `comments-cite-a-reason-or-they-don-t-exist:11` (lines 3259–3262): **No budget, no density target.** There is no per-file cap, no ratio, no repo-wide ceiling. A cap rewards cramming several facts onto one line, and it makes deleting a *needed* comment the cheapest way to pass a count. Rarity is supposed to
- `comments-cite-a-reason-or-they-don-t-exist:12` (lines 3264–3274): **Exempt, structurally: shebangs, machine directives, `# usage:` blocks, and heredoc bodies** — `#!`, `# shellcheck …`, a `# usage:` block, and the payload of a heredoc (`package-pkg.sh` writes a whole script inside one; a shell can't open 
- `comments-cite-a-reason-or-they-don-t-exist:13` (lines 3276–3279): **The gate checks that a reason is cited, never that it's true.** All three false claims that prompted this convention — a parser claim, a conformance-checker claim, a stale-marker claim, each wrong and each sounding authoritative — would h
- `comments-cite-a-reason-or-they-don-t-exist:14` (lines 3281–3292): **Enforced by `scripts/check-comments.sh`, run as check 15 below.** Optional paths, defaulting to every tracked `*.sh` and `*.yml`; exits 0 clean, 1 on any untagged or unrecognised comment, 2 on a usage error (a path named on the command li
- `family-conventions-checked-not-just-written-down:25` (lines 3378–3378): | **15.** Every comment cites `# platform:` or `# spec:`, delegated to `check-comments.sh`; **opt-in**, only in a repo with its own `comment-reasons` file | See "Comments cite a reason", above, for the full rule. Three false claims that rea

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
