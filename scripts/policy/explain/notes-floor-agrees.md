# notes-floor-agrees

State: implemented through final artifact conformance for an asserted install floor in release notes. The checker measures the owning package archive instead of trusting an appcast setting. When a plain Clang or Go package and its cross companion ship together, the shared notes describe the plain package.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:4 (1605–1612)

Binding: Finding: notes-product-noun/notes-floor-agrees/notes-bounded: bare noun, min-os only relevant 10.9 pkg, --line accepts tag-prefix form; NEW notes-output-root: relative --out resolves from repo root, use absolute/rooted path from elsewhere.

>   `--product` is the BARE product noun; the script composes the family's prose register
>   (`## OpenSSH 9.9p2 for Mavericks (9.9p2-mavericks.6)`, and `## Porthole 20260802.6` for a
>   self-upstream product that is its own upstream). `--min-os` emits the install-floor line — omit it
>   for a product that is not a 10.9 `.pkg`. `--line` scopes the baseline for a repo shipping parallel
>   lines (golang's `1.26`); it is normalized internally, so both `1.26` and `1.26.*` work.
>   The generator `cd`s to the repo root before it runs, so **`--out` resolves against the repo root**,
>   not the caller's cwd — a relative path from a subdirectory (a `build/` step, say) will not land where
>   you typed it; pass an absolute path or one rooted at `$MAVERICKS_ROOT` from anywhere but the root.

### release-notes:11 (1658–1660)

Binding: Finding: notes-floor-agrees: --min-os reflects shipped pkg actual floor verified from artifact, not survey.

> - **`--min-os` must describe what the shipped `.pkg` actually declares, verified against the artifact
>   — not assumed from a survey.** A survey got this wrong twice before each repo's real build was
>   checked. As migrated:

### release-notes:12 (1662–1664)

Binding: Finding: notes-floor-agrees: dated floor table is examples to verify against artifacts, not permanent blanket 10.9.5 assumption.

>   | `--min-os` passed | Repos |
>   |---|---|
>     | `10.9.5` | 1password, signal-desktop, porthole (bare `10.9` until the 2026-09-22 flag day, which found it was drift), openssh, container-tools, clang, golang, macports-legacy-support, ed25519, tailscale, swift, magic-trackpad2, ca-certs, shipyard |

### release-notes:13 (1666–1674)

Binding: Finding: notes-floor-agrees: transitional dual-product release notes describe plain product pkg; each appcast independently enforces own artifact floor, intentional disagreement until merge.

>   **Dual-product repos (clang-22, golang), until each family merges: the notes' floor line describes
>   the plain product's `.pkg` (`clang22`, `go126`), while each appcast enforces its own artifact's real
>   minimum — this split is deliberate, do not "fix" it.** Both repos pass `--min-os 10.9.5` to
>   `release-notes.sh` because that describes the flagship most users install; the second product's own
>   (`clang22-cross`, `go126-cross`) `sign_and_appcast.sh` call separately passes `--min-os 11.0` for
>   its own appcast feed, independent of what the notes say. That product TARGETS 10.9 but RUNS on
>   11.0+ (see Artifact conformance, "structure matters more than it looks") — the notes describe one
>   product, the appcast enforces each product's own truth, and they
>   are allowed to disagree on purpose.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
