# scaffold-drift

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/shipyard-scaffold.sh`. Tier: checkout.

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

### renovate-automerge:4 (577–581)

Binding: Finding:  scaffold-drift/renovate-path: configure scaffolds missing shared config unless opt-out, explaining duplicate/dead configs and dirty tree; preserve opt-out.

> - `MavericksShipyardConfig.cmake` scaffolds `.github/renovate.json` on every configure when it is
>   absent (opt out with `-DMAVERICKS_NO_RENOVATE_SCAFFOLD=ON`). So a repo that keeps its config
>   anywhere else, and configures through shipyard's CMake package, gets a second, preset-only config
>   written beside it by its first build. That dirties the tree `assert-tree-clean.sh` checks, and
>   Renovate reads only the first config it finds, so one of the two is silently dead.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
