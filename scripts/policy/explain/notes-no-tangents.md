# notes-no-tangents

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `release-notes:26` (lines 1749–1750): **Writing rules** for the sentences, which the check cannot test (from the `i-have-adhd` skill, MIT; its file disables model invocation, so agents cannot load it):
- `release-notes:27` (lines 1751–1752): - Lead with the effect on the user, or the action they take: "Stop now stays stopped until you start Docker again." not "Fixed an issue where...".
- `release-notes:28` (lines 1753–1753): - One bounded thing per sentence; a second change is a second file.
- `release-notes:29` (lines 1754–1754): - Concrete: name the menu item, command or program; no "various", "some", "improvements".
- `release-notes:30` (lines 1755–1755): - No tangents, no reasons, no history; before → now when the old behaviour was visible.
- `release-notes:31` (lines 1757–1759): Known limits, install steps and usage belong in the repo's README, not in a release. The human-edit mark `<!-- edited by a human -->` is retired: `release-notes.sh` neither requires nor writes it, and `check-release-notes.sh` still refuses 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
