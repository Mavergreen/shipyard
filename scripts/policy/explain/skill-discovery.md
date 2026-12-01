# skill-discovery

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `preamble:1` (lines 1–4): --- name: mavergreen-conventions description: Use when creating or modifying a Mavergreen project — its release workflow, Renovate/automerge config, versioning, shipyard usage, or Sparkle updater — when deciding whether a deviation from the
- `mavergreen-project-conventions:1` (lines 6–6): # Mavergreen project conventions
- `mavergreen-project-conventions:2` (lines 8–12): Mavergreen repos (`github.com/Mavergreen/*`, checked out as `mavergreen-*`) each build one upstream thing into a **Mac OS X 10.9 (Mavericks)**-compatible `.pkg` with a **Sparkle** auto-updater, on a Linux or modern-Mac runner, with **no 10.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
