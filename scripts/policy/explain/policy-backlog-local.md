# policy-backlog-local

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `consolidation-backlog:1` (lines 3867–3867): ## Consolidation backlog
- `consolidation-backlog:2` (lines 3869–3872): The family is mid-consolidation: each item below replaces per-repo machinery with one shared implementation. The detailed spec was a superpowers working file, kept only in the maintainer's untracked checkout, so this list is the durable hal
- `consolidation-backlog:3` (lines 3874–3874): - [x] Shared scripts dir (`$SHIPYARD_SCRIPTS`), shared test runner, conventions gate — done 2026-07-30
- `consolidation-backlog:4` (lines 3875–3875): - [x] Reusable `publish-release.yml` — done 2026-07-30; all seven repos publish through it
- `consolidation-backlog:5` (lines 3876–3876): - [x] Promote `version.sh` / `lib.sh` / `release-notes-file.sh` into shipyard — done 2026-07-30
- `consolidation-backlog:6` (lines 3877–3878): - [x] One publisher — done 2026-07-30 with increment 2. The two version *models* (derive-from-tags vs committed `VERSION`) remain, and are a real design question, not drift
- `consolidation-backlog:7` (lines 3879–3881): - [x] Automerge policy stated in the preset — done 2026-07-30. **Ship-if-green**: patch, minor and major automerge once the build passes; fix forward in a `-mavericks.N+1` release. Exceptions only where a bad bump would build fine and be wr
- `consolidation-backlog:8` (lines 3882–3885): - [x] **Remove `ed25519-sign -s`** (the key as an argv) — done 2026-09-11 (mavericks-ed25519 3efe029), once `sign_and_appcast.sh` passed the key with `-f -` on `main` (7369bd2) and ed25519 20221003-mavericks.4 had shipped `-f`; shipyard v1.
- `consolidation-backlog:9` (lines 3886–3890): - [x] **Every signing product calls `scan-for-key.yml`** — done 2026-09-11: openssh, tailscale, legacysupport, swift-runtime, porthole, golang, container-tools, clang, magic-trackpad2 and shipyard. `require_key_scan.sh` now refuses a signed
- `consolidation-backlog:10` (lines 3891–3892): - [x] One release-notes generator for the family (`release-notes.sh`), one shape, gaps fatal rather than silent — done 2026-09-11
- `consolidation-backlog:11` (lines 3893–3898): - [x] Per-repo migration onto the generator (13 product repos plus shipyard itself, swift-runtime first) — done 2026-09-12. Every `release.yml` in the family now calls `release-notes.sh` directly; `release-notes-file.sh` is legacy, with zer
- `consolidation-backlog:12` (lines 3899–3903): - [x] **The three enforcement layers** — gate (`check-family-conventions.sh` check 14: does a repo's PR actually wire `release-notes.sh`), publisher (`check-release-notes.sh` inside `publish-release.yml`: does the body about to publish have
- `consolidation-backlog:13` (lines 3904–3906): - [x] `previous-release-tag.sh --tag-glob` closed the self-upstream baseline gap — done 2026-09-12. shipyard, porthole and magic-trackpad2 now get a real compare link and `### Build ingredients` section from their own tag shape. See Release
- `consolidation-backlog:14` (lines 3907–3910): - [x] swift-runtime's `build.sh` pin `SWIFT_TAG` no longer reads as falsely *removed* now that it is a derived expression rather than a literal — done 2026-09-12: it reports `still used, now computed rather than pinned (was <old value>)`, a
- `consolidation-backlog:15` (lines 3911–3912): - [x] **Retire the flag-day migration** — done 2026-09-24, ahead of its exit condition: with no users, nothing needed migrating, so the retirement code went from shipyard and every product
- `consolidation-backlog:16` (lines 3913–3917): - [ ] **North star, not yet designed:** should a product repo carry build machinery at all? One declarative config per repo (upstream, verification, binaries, ingredients, updater) that shipyard turns into the build, package, release, and c

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
