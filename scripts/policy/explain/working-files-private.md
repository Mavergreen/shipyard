# working-files-private

State: implemented in the portable checkout slice. Existing gates remain active.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `where-superpowers-working-files-go:1` (lines 3294–3294): ## Where superpowers working files go
- `where-superpowers-working-files-go:2` (lines 3296–3299): Specs go in `.superpowers/specs/`, plans in `.superpowers/plans/`, subagent-driven-development ledgers in `.superpowers/sdd/` (its default), and a repo's backlog in `.superpowers/QUEUE.md`. All of `.superpowers/` is gitignored and never com
- `where-superpowers-working-files-go:3` (lines 3301–3307): **Work items go in `.superpowers/QUEUE.md`, never in GitHub issues.** "Queue it", "add it to the backlog", "note that for later" all mean a new entry there, with its evidence. Issues are for the product's users to file; an agent opens an is
- `where-superpowers-working-files-go:4` (lines 3309–3313): They are ephemeral: a plan describes a transition, not a system, and is wrong about the system it produced once the transition lands. So no tracked file cites one of them, or a plan task, review finding or round: write the reason in, where 
- `family-conventions-checked-not-just-written-down:34` (lines 3387–3387): | **27.** `.gitignore` has a line ignoring `.superpowers/` and one ignoring `.idea/` (`.superpowers/`, `/.superpowers/`, `.superpowers` or `/.superpowers`, likewise for `.idea`), no file is tracked under `.superpowers/`, `docs/superpowers/`

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
