# no-cmake-user-registry

State: implemented in the native checkout tier.

Runner: `scripts/policy/rules/authored-source.sh`. Tier: checkout.

Check for the retired registry path on active lines of tracked shipping shell,
CMake and workflow sources. Whole-comment lines and test sources are excluded.
For shipping shell files, ordinary and strict checks also recognize adjacent
quoted segments in a `cat` operand or standard-input redirect when the path
uses a direct HOME expansion and contains the literal registry suffix. Separate
operands and paths assembled from unknown values remain outside this proof.
A `registry-read` declaration applies through the shared scoped deviation
matcher. Resolve current installations through the shared launcher or the
exported `SHIPYARD_SCRIPTS` path.

Evidence: `tests/policy-cmake-user-registry-test.sh` exercises public rejection,
accepted comments, test files and the boundary of a scoped exception.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### version-scaffolding-shared-wrapped:2 (1490–1493)

Binding: Finding: version-wrapper/msc-template: shared implementations, thin repo wrappers and product noun only local; RULING current byte-identical msc template and launcher discovery supersede stale CMake user registry discovery; current direct generator replaces old notes wrapper for new workflow callers only, wrapper retained for compatibility/tests. Adjudication: Use the current byte-identical msc launcher discovery, not the retired CMake user registry. Keep version wrappers; new workflow notes callers invoke the generator directly, retaining the old notes wrapper for compatibility only.

> - **`version.sh`, `lib.sh`, and `release-notes-file.sh` live in shipyard.** A repo carries only
>   thin wrappers: `build/msc.sh` locates the installed scripts (`$SHIPYARD_SCRIPTS` → CMake user package
>   registry → sibling checkout), and `build/version.sh` / `build/release-notes-file.sh` exec the shared
>   implementation. Only the product name passed to the notes builder is genuinely per-repo.

### family-conventions-checked-not-just-written-down:26 (3411–3411)

Binding: Finding:  no-cmake-user-registry: check16 forbids tracked reads ~/.cmake/packages; current launcher discovery supersedes old wrapper prose.

> | **16.** Nothing tracked reads the CMake **user package registry** (`~/.cmake/packages`) | the `shipyard-cmake` launcher supplies shipyard's prefix and nothing writes that registry any more, so a script reading it reads a file that is no longer there — and reads it *silently*, resolving to an empty path rather than failing |

The final numbered wording states the measured rule for the ordinary gate.

> | **16.** Recognized CMake **user package registry** paths (`~/.cmake/packages`) in tracked shipping shell files, workflows or CMake sources require a matching `registry-read` deviation. The check skips whole-comment lines and `tests/` and can miss paths assembled from unknown values | The `shipyard-cmake` launcher supplies Shipyard’s prefix. Resolve it through the launcher or use `SHIPYARD_SCRIPTS` in CI |

### new-project-checklist:17 (3876–3877)

Binding: Finding:  launcher-only/no-cmake-user-registry: use shipyard cmake/ctest/cpack in workflows/build scripts and never read ~/.cmake/packages.

> 12. Use `shipyard-cmake` / `shipyard-ctest` / `shipyard-cpack` everywhere — workflows and `build/*.sh`.
>    No plain `cmake`, and nothing that reads `~/.cmake/packages`; both are gate failures.

Run `shipyard-check --root ROOT` for checkout results.
