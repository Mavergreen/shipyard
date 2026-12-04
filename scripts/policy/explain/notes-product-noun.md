# notes-product-noun

State: implemented in the native release notes renderer. It accepts the caller’s explicit product name on one line and adds the port title suffix itself. The per-repository brand choice remains explicit in each caller.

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

### release-notes:7 (1623–1625)

Binding: Finding: notes-product-noun: repo-specific product noun is explicit decision, not derived mechanically from upstream name.

> - **The per-repo `--product` noun is a DECISION, not a derivation.** The generator can't infer
>   register or brand from a bare upstream name, so each repo's choice is recorded here — read it before
>   re-litigating "Linux 1Password" or "Container Tools":

### release-notes:8 (1627–1641)

Binding: Finding: notes-product-noun: preserve listed per-repo selected nouns, including Linux descriptors, bare Container Tools, ed25519 lowercase and CA Certificates. Table is source of decisions, not structural filler.

>   | Repo | `--product` | Why, where not obvious |
>   |---|---|---|
>   | openssh | `OpenSSH` | |
>   | 1password | `Linux 1Password` | Porthole preset — the Linux-ness IS the product |
>   | signal-desktop | `Linux Signal Desktop` | same shape as 1password |
>   | porthole | `Porthole` | self-upstream |
>   | container-tools | `Container Tools` (bare — no "for Mavericks") | its version is `<date>-mavericks.N`, which the generator's title logic reads as the PORT shape (it has a `-mavericks.` axis), and that template already appends " for Mavericks" itself — passing the longer descriptor would double it |
>   | clang | `Clang` | |
>   | golang | `Go` | |
>   | recaulk | `Recaulk` | self-upstream |
>   | ed25519 | `ed25519` (lowercase) | upstream's own spelling |
>   | tailscale | `Tailscale` | |
>   | swift | `Swift` | |
>   | magic-trackpad2 | `Mavericks Trackpad 2` | genuinely self-upstream (`vX.Y.Z`, no `-mavericks.N`) |
>   | ca-certs | `CA Certificates` | the version is NSS's (`3.130.0`); the roots are Mozilla's data, not a product of ours |

### release-notes:9 (1643–1643)

Binding: Finding: notes-product-noun: shipyard passes Shipyard even though it is caller not product.

>   (shipyard itself, a caller but not a "product", passes `Shipyard`.)

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
