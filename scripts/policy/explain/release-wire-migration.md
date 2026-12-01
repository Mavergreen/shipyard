# release-wire-migration

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-state.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `a-release-is-a-declared-state-not-an-event:1` (lines 1365–1365): ### A release is a declared state, not an event
- `a-release-is-a-declared-state-not-an-event:2` (lines 1367–1370): A release is the realisation of a declared state, not the side effect of an event. The design spec was a superpowers working file and is not tracked; this section is its durable form. It changes what "should this push publish" means: not "d
- `a-release-is-a-declared-state-not-an-event:3` (lines 1372–1374): **The declared state EXCLUDES the source tree.** That is what makes "a push causes CI feedback and almost never a release" a *property of the design* rather than a rule somebody has to remember: an ordinary commit moves no declared input, s
- `a-release-is-a-declared-state-not-an-event:4` (lines 1376–1412): - **A product declares its state in a `## Declared state` section of `INGREDIENTS.md`**: `- <name>: <path>` or `- <name>: <path>:<KEY>`, one entry per line, names **canonical** so renaming a pin file can't move the digest. Exactly one entry
- `a-release-is-a-declared-state-not-an-event:5` (lines 1413–1450): - **`sh "$SHIPYARD_SCRIPTS/release-state.sh" [--root DIR] [--ref REV] [--render]` renders the declaration canonically and hashes it** → `v1:sha256:<hex>` (`--render` prints the canonical bytes instead, for debugging and the golden test). `r
- `a-release-is-a-declared-state-not-an-event:6` (lines 1451–1460): - **A version match is NEVER a state match, and `release-needed.sh` does not look at the version.** `version.sh auto` returns the *existing* tag's `N` whenever the upstream already has one, so it maps every declared state of a given upstrea
- `a-release-is-a-declared-state-not-an-event:7` (lines 1461–1467): - **Two rules an implementer otherwise gets wrong.** An automatic publish also requires `refs/heads/main` — the digest says whether a state *should* be released, not whether it is *declared*; a `workflow_dispatch` may target any ref, becaus
- `a-release-is-a-declared-state-not-an-event:8` (lines 1468–1471): - **shipyard itself does not adopt this.** Its version is `v<line>.N` (scheme `counter`), so its own state changes on every push, and every push already publishes by design (see "Release workflow" above and shipyard's own `INGREDIENTS.md`).

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
