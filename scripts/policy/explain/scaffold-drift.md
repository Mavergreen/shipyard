# scaffold-drift

State is implemented for checkouts with a tracked `.shipyard-scaffold.tsv`.

The checkout rule compares the owned files against the shared scaffold generator
using the snapshot's bytes and modes. Owned files cover the manifest, ignore
and comment defaults, Renovate settings and shared build discovery and release
planner callers. Products own their README, ingredients, version inputs and
build recipe. A checkout without a scaffold manifest is not applicable. An
invalid, untracked or unavailable manifest blocks the check.

The rule reads candidate files without executing them. The installed
CMake package has a separate configure-time scaffold. In a Git
checkout it creates a missing `.github/renovate.json` with the shared
preset. An existing file is preserved. Set
`-DMAVERICKS_NO_RENOVATE_SCAFFOLD=ON` to suppress creation.
The installed configure fixture also verifies that a directory
without Git metadata receives no file.

An alternate config remains in place when configure creates the
canonical file. The tree-clean assertion reports that extra write.
The checkout rule for misplaced Renovate configuration is
`shipyard-check --explain renovate-path`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### canonical-templates-copy-these-not-the-others:2 (63–63)

Binding: Start with the current mature template rather than older variants.

> The family has an older/simpler variant and a current/mature variant. **Start from the mature one.**

### canonical-templates-copy-these-not-the-others:5 (67–67)

Binding: Use mavericks-golang as reference for the current upstream/version/workflow/Renovate shape.

> | **mavericks-golang** | the whole modern shape: `UPSTREAM_VERSION` + `build/version.sh`, green-gated `release.yml`, `.github/renovate.json` | most complete reference |

### canonical-templates-copy-these-not-the-others:6 (68–68)

Binding: Use the deliberate-publish examples when main does not auto-cut releases.

> | macho-tools, container-tools | the **deliberate-publish** release model (see below) | when you don't auto-cut on main |

### renovate-automerge:4 (583–587)

Binding: Finding:  scaffold-drift/renovate-path: configure scaffolds missing shared config unless opt-out, explaining duplicate/dead configs and dirty tree; preserve opt-out.

> - `MavericksShipyardConfig.cmake` scaffolds `.github/renovate.json` on every configure when it is
>   absent (opt out with `-DMAVERICKS_NO_RENOVATE_SCAFFOLD=ON`). So a repo that keeps its config
>   anywhere else, and configures through shipyard's CMake package, gets a second, preset-only config
>   written beside it by its first build. That dirties the tree `assert-tree-clean.sh` checks, and
>   Renovate reads only the first config it finds, so one of the two is silently dead.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
