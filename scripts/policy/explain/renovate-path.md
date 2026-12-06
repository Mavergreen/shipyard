# renovate-path

State: implemented in the shared checkout rule and legacy check 26. The duplicated path rule and repair instruction have been retired from the skill.

Runner: `scripts/policy/rules/renovate.sh`. Tier: checkout.

The same eight alternative tracked filenames as legacy check 26 fail even beside `.github/renovate.json`. Untracked scratch is not a shipped subject. Existing shared deviation declarations retain their matcher semantics and produce an actual `exempt-with-record` reason for each matching path. Every tracked config is inspected independently. Missing configs are not applicable to this location rule; presence, scaffolding, JSON schema and the shared preset retain separate obligations. Changed or unbound declarations block inspection; a canonical symlink is not regular source. Exported tracked provenance uses the same path set.

If ordinary CMake configure creates the missing canonical file,
an existing alternate configuration can still take precedence.
Renovate uses the first matching location in its search order.
[Renovate configuration locations](https://docs.renovatebot.com/configuration-options/#locations-for-configuration-filenames)

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:2 (577–579)

Binding: Finding:  renovate-path and renovate-shared-preset: config at .github/renovate.json, schema/extends plus own upstream manager/rules; shared preset sets recommended and automerge.

> A consumer's Renovate config is **`.github/renovate.json`**: `{"$schema", "extends":
> ["github>Mavergreen/shipyard"]}` plus your upstream manager and rules. The shared preset provides
> `config:recommended` + `automerge: true`.

### renovate-automerge:3 (581–582)

Binding: Finding:  renovate-path: one allowed config location, alternatives prohibited, scoped path deviations elsewhere apply.

> **That path, and no other.** Renovate itself accepts a config at the repo root, in `.github/`,
> `.gitlab/` or as `.renovaterc*`, but the family uses exactly one:

### renovate-automerge:4 (583–587)

Binding: Finding:  scaffold-drift/renovate-path: configure scaffolds missing shared config unless opt-out, explaining duplicate/dead configs and dirty tree; preserve opt-out.

> - `MavericksShipyardConfig.cmake` scaffolds `.github/renovate.json` on every configure when it is
>   absent (opt out with `-DMAVERICKS_NO_RENOVATE_SCAFFOLD=ON`). So a repo that keeps its config
>   anywhere else, and configures through shipyard's CMake package, gets a second, preset-only config
>   written beside it by its first build. That dirties the tree `assert-tree-clean.sh` checks, and
>   Renovate reads only the first config it finds, so one of the two is silently dead.

### renovate-automerge:5 (588–591)

Binding: Finding:  renovate-path: tracked config elsewhere fails even alongside canonical file; checks 4/4b/13 see only canonical location.

> - `check-family-conventions.sh` reads only `.github/renovate.json`. Checks 4, 4b and 13 never see
>   a config kept at the root, so such a repo is exempt from them without anyone deciding it should
>   be. The gate now enforces the location (check 26): a tracked Renovate config at any other
>   path, with or without `.github/renovate.json` beside it, fails.

### renovate-automerge:6 (593–594)

Binding: Finding:  renovate-path: git mv misplaced config, do not copy and leave duplicate.

> When you find a root `renovate.json`, move it (`git mv renovate.json .github/renovate.json`); do not
> copy it.

### family-conventions-checked-not-just-written-down:33 (3418–3418)

Binding: Finding:  renovate-path: check26 only .github/renovate.json tracked, scoped path exception and git mv remedy.

> | **26.** No tracked Renovate config other than `.github/renovate.json` (`renovate.json`, `renovate.json5`, `.renovaterc`, `.renovaterc.json`, `.renovaterc.json5`, `.github/renovate.json5`, `.gitlab/renovate.json`, `.gitlab/renovate.json5`), alone **or** beside it; a path is excused by `- renovate-path:<path>: <reason>` | Checks 4, 4b and 13 read only `.github/renovate.json`, and shipyard's configure step scaffolds it when absent, so a config kept elsewhere exempts its repo from them without anyone deciding it should, and beside the scaffold is dead config (Renovate takes one by precedence). Fix: `git mv <path> .github/renovate.json` |

### new-project-checklist:2 (3813–3816)

Binding: Finding:  renovate-path/renovate-shared-preset/pr-build-required/automerge-enabled/branch-checks-real: canonical config extends preset and upstream manager, PR check or true if no build; prompt automerge needs both repo setting and real required check. Preserve later policy exception to narrow patch/minor rules.

> 1. `.github/renovate.json` (that path; see "Renovate & automerge"): extend shipyard; add the upstream `customManager` + patch/minor rules; ensure a
>    PR check exists (or set `ignoreTests: true` if no build). For *prompt* automerge, enable **Allow
>    auto-merge** AND add **branch protection requiring the build check** — both are needed, and
>    `setup-family-repo.sh settle` writes both (see "Creating a family repo").

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
