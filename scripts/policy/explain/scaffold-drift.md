# scaffold-drift

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `canonical-templates-copy-these-not-the-others:1` (lines 61–61): ## Canonical templates (copy these, not the others)
- `canonical-templates-copy-these-not-the-others:2` (lines 63–63): The family has an older/simpler variant and a current/mature variant. **Start from the mature one.**
- `canonical-templates-copy-these-not-the-others:3` (lines 65–65): | Copy from | For | Notes |
- `canonical-templates-copy-these-not-the-others:4` (lines 66–66): |---|---|---|
- `canonical-templates-copy-these-not-the-others:5` (lines 67–67): | **mavericks-golang** | the whole modern shape: `UPSTREAM_VERSION` + `build/version.sh`, green-gated `release.yml`, `.github/renovate.json` | most complete reference |
- `canonical-templates-copy-these-not-the-others:6` (lines 68–68): | macho-tools, container-tools | the **deliberate-publish** release model (see below) | when you don't auto-cut on main |
- `new-project-checklist:1` (lines 3750–3750): ## New-project checklist
- `new-project-checklist:2` (lines 3752–3755): 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **A
- `new-project-checklist:3` (lines 3756–3759): 2. `comment-reasons` (one recognised tag per line: `platform`, `spec`), from the first commit — see "Comments cite a reason", above. A new project has no comment debt to sweep, so it does not start by writing file headers explaining what th
- `new-project-checklist:4` (lines 3760–3762): 3. `INGREDIENTS.md` `## Versioning` declaring the product's scheme (check 40; see "Versioning"); `UPSTREAM_VERSION` (bare); `/VERSION` in `.gitignore`, and `.superpowers/` and `.idea/` there too (check 27; see "Where superpowers working fil
- `new-project-checklist:5` (lines 3763–3765): 4. `build/lib.sh` (`upstream_version()`), `build/version.sh` — copy from golang; call `$SHIPYARD_SCRIPTS/release-notes.sh` directly from `release.yml` (see Release notes, above) — do not copy `build/release-notes-file.sh`, which is legacy w
- `new-project-checklist:6` (lines 3766–3770): 5. `release.yml`: pick a release model; three triggers; a `ver` step that takes the version from `release-version.sh` with the non-main guard; a `version-check` job on `ubuntu-latest`, in the `needs:` of every macOS job and the publish job 
- `new-project-checklist:7` (lines 3771–3776): 6. `build/upstream-release-notes-url.sh` (a port: where upstream's notes for a version live — see Release notes); no `release-notes/README.md`, since each release adds its own `release-notes/<TAG>/`, whose notes are `release-notes/<TAG>/cha
- `new-project-checklist:8` (lines 3777–3777): 7. Choose the upstream-verification method; note it if it deviates from a sibling.
- `new-project-checklist:9` (lines 3778–3788): 8. If the repo bakes in build ingredients (anything it's built WITH, not the upstream it ports): make each pin a **file**, give each a Renovate customManager, add the `repackage-on-ingredient-bump` caller, and record the lot in `INGREDIENTS
- `new-project-checklist:10` (lines 3789–3792): 9. Call `check-family-conventions.sh` in CI, and run the suite with `run-repo-tests.sh`. The gate fails on: no `concurrency:`; test files nothing runs; no `INGREDIENTS.md`; a Renovate key the preset already sets; a release that publishes no
- `new-project-checklist:11` (lines 3793–3794): 10. Check in `.claude/settings.json` pointing at the `mavergreen` marketplace (hosted in `mavericks-shipyard`) so contributors' agents load these conventions — do NOT copy the SKILL.md:
- `new-project-checklist:12` (lines 3795–3798): ```json {"extraKnownMarketplaces": {"mavergreen": {"source": {"source": "github", "repo": "Mavergreen/shipyard"}}}, "enabledPlugins": {"mavergreen@mavergreen": true}} ```
- `new-project-checklist:13` (lines 3799–3802): **That file alone loads nothing.** It registers the marketplace and enables the plugin, but since Claude Code 2.1.195 a project setting does not *install* a plugin from an external source — so a fresh clone, a new repo and a new contributor
- `new-project-checklist:14` (lines 3803–3805): ```sh claude plugin install mavergreen@mavergreen --scope user ```
- `new-project-checklist:15` (lines 3806–3812): and turns on auto-update for the marketplace (`/plugin` → Marketplaces → mavergreen → Enable auto-update; it is off by default for third-party marketplaces). Do NOT install at project scope: it covers only that one path, it pins whatever ve
- `new-project-checklist:16` (lines 3813–3814): 11. Copy `$SHIPYARD_SCRIPTS/templates/msc.sh` to `build/msc.sh` and commit it — the gate checks it **verbatim**, so never edit your copy; fix the template in shipyard instead.
- `new-project-checklist:17` (lines 3815–3816): 12. Use `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack` everywhere — workflows and `build/*.sh`. No plain `cmake`, and nothing that reads `~/.cmake/packages`; both are gate failures.
- `new-project-checklist:18` (lines 3818–3823): **When a human has to act, in general.** A marketplace's catalog refreshes only three ways: the background auto-update task (shortly after session start), an explicit `claude plugin marketplace update <name>` / `/plugin`, or installing `plu
- `new-project-checklist:19` (lines 3824–3824): - a contributor is new to the marketplace (install once, enable auto-update once);
- `new-project-checklist:20` (lines 3825–3825): - the plugin declares a `version` (nothing ships until it is bumped — hence ours has none);
- `new-project-checklist:21` (lines 3826–3827): - a change is needed in the CURRENT session (refresh, then `/reload-plugins` or restart; `-p` sessions can reload only on 2.1.260+);
- `new-project-checklist:22` (lines 3828–3830): - refresh is suppressed — `DISABLE_AUTOUPDATER`, `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, a seeded plugin dir, managed settings blocking the marketplace, or being offline. Docs: code.claude.com/docs/en/discover-plugins, /plugins-referenc
- `new-project-checklist:23` (lines 3831–3852): 13. Declare release state (see "A release is a declared state, not an event" above): add a `## Declared state` section to `INGREDIENTS.md` (`- upstream: UPSTREAM_VERSION`, or the version file the product commits if it is its own source); ca
- `new-project-checklist:24` (lines 3853–3857): 14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's `scripts/product-names` first; stage everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from `stage_product.sh
- `new-project-checklist:25` (lines 3858–3860): 15. Configure through the shipyard presets or `-DCMAKE_TOOLCHAIN_FILE=<shipyard>/MavericksToolchain.cmake`, never an SDK by hand; a build that calls the compiler itself passes `-isysroot "$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh" --arch <arch>)
- `new-project-checklist:26` (lines 3861–3865): 16. **Before the first push, rewrite the local history into clean, sequential commits** — each one a step a reader can follow in order, each building and passing, with the working-it-out (fixups, reverts, review rounds) folded in. Show the 

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
