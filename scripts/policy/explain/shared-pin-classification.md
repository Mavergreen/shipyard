# shared-pin-classification

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `release-notes:32` (lines 1760–1773): - **The shape, in order:** title; a minted tag's legacy `.md` prose; `### Before you update` when `requires/` or `rebuild` exists (one `- Install <short> <min> or later first.` bullet per requirement, then the `rebuild` line); `### What cha
- `release-notes:33` (lines 1774–1774): - clang: `22.1.1-mavericks.1.md` (own `## ` title)
- `release-notes:34` (lines 1775–1775): - swift-toolchain: `6.3.3-mavericks.1.md` (own `# ` title — one level off, same defect)
- `release-notes:35` (lines 1777–1779): The family's per-repo `release-notes/README.md` files still describe the old convention; each is replaced by one generated line pointing here in the migration of that repo's next release, not by a sweep.
- `release-notes:36` (lines 1780–1796): - **Three generator defects surfaced by this migration's family sweep, fixed before any product push** (`f54a0cd`, `a566a06`, `26d6139`): `ingredient-notes.sh` dispatched per-key vs. opaque-blob rendering by filename extension (`*.sh`), so 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
