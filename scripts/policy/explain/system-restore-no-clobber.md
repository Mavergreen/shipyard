# system-restore-no-clobber

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/package-system-replace.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `system-replacement-10-9-only:1` (lines 2974–2974): ### System replacement (10.9 only)
- `system-replacement-10-9-only:2` (lines 2976–2980): A product that makes a sensible drop-in for a system tool declares it: `--replaces /usr/bin/ssh=bin/ssh` (openssh is the first). The product's own pkg never touches system files. A separate, payload-free **System Replace** pkg (`package-sys
- `system-replacement-10-9-only:3` (lines 2982–2984): - **10.9 only.** On modern macOS `/usr/bin` is on the sealed system volume, so the helper reads the target volume's version and refuses, saying why. That is the OS forbidding it, not a parity failure. Reconsider when a modern-macOS use appe
- `system-replacement-10-9-only:4` (lines 2985–2986): - **Files and symlinks only**: a real directory on either side — the system path or the tree path — is refused.
- `system-replacement-10-9-only:5` (lines 2987–2990): - **Everything is validated before anything changes** — each entry's shape (the key absolute, the value tree-relative, no `.` or `..`), that the target exists in the tree, and that no path saved once has since changed (that one says to run 
- `system-replacement-10-9-only:6` (lines 2991–2993): - **`system-restore` puts back what was saved**, and never clobbers: a path that is no longer our link is reported and its saved original kept. The saved state is cleared only when everything came back. `check` reports any replacement that 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
