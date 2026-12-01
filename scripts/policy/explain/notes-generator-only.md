# notes-generator-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `release-notes:1` (lines 1580–1580): ## Release notes
- `release-notes:2` (lines 1582–1585): - **One generator, called directly: `$SHIPYARD_SCRIPTS/release-notes.sh`.** This is now the family shape, not one option among several — every product repo and shipyard itself call it straight from `release.yml`. It writes the ONE file that
- `release-notes:3` (lines 1586–1589): ```sh sh "$SHIPYARD_SCRIPTS/release-notes.sh" --tag "$TAG" --version "$FULL" \ --product OpenSSH --min-os 10.9.5 --out dist/RELEASE_NOTES.md ```
- `release-notes:4` (lines 1590–1597): `--product` is the BARE product noun; the script composes the family's prose register (`## OpenSSH 9.9p2 for Mavericks (9.9p2-mavericks.6)`, and `## Porthole 20260802.6` for a self-upstream product that is its own upstream). `--min-os` emit
- `release-notes:5` (lines 1598–1604): - **`release-notes-file.sh` is now legacy — no product repo calls it.** It was kept as a thin back-compat wrapper (positional `<TAG> <FULL_VERSION> [PRODUCT_NAME]`, `MAVERICKS_NOTES_LINE` forwarded to `--line`) specifically so the repos sti
- `release-notes:6` (lines 1605–1607): - **macho-tools is deliberately out of scope for this migration.** It has no release infrastructure at all (no `release.yml`, no `.pkg`, no updater) to point at the generator; its own plan needs correcting before any release-notes work appl
- `release-notes:7` (lines 1608–1610): - **The per-repo `--product` noun is a DECISION, not a derivation.** The generator can't infer register or brand from a bare upstream name, so each repo's choice is recorded here — read it before re-litigating "Linux 1Password" or "Containe
- `release-notes:8` (lines 1612–1626): | Repo | `--product` | Why, where not obvious | |---|---|---| | openssh | `OpenSSH` | | | 1password | `Linux 1Password` | Porthole preset — the Linux-ness IS the product | | signal-desktop | `Linux Signal Desktop` | same shape as 1password 
- `release-notes:9` (lines 1628–1628): (shipyard itself, a caller but not a "product", passes `Shipyard`.)
- `release-notes:10` (lines 1629–1642): - **`--line` takes the prefix the TAGS carry, not the repo's own product id or any other per-repo identifier.** golang's product id is `126` (tree `/usr/local/mavergreen/go126`), but its release tags are `1.26.7-mavericks.N`, so `--line` mu
- `release-notes:11` (lines 1643–1645): - **`--min-os` must describe what the shipped `.pkg` actually declares, verified against the artifact — not assumed from a survey.** A survey got this wrong twice before each repo's real build was checked. As migrated:
- `release-notes:12` (lines 1647–1649): | `--min-os` passed | Repos | |---|---| | `10.9.5` | 1password, signal-desktop, porthole (bare `10.9` until the 2026-09-22 flag day, which found it was drift), openssh, container-tools, clang, golang, macports-legacy-support, ed25519, tails
- `release-notes:13` (lines 1651–1659): **Dual-product repos (clang-22, golang), until each family merges: the notes' floor line describes the plain product's `.pkg` (`clang22`, `go126`), while each appcast enforces its own artifact's real minimum — this split is deliberate, do n
- `release-notes:14` (lines 1660–1668): - **Every footer line gets a blank line BEFORE it, never after the line it follows.** `gen_appcast.sh`'s `md_to_html` joins consecutive non-blank lines into one `<p>` — correct Markdown — so a compare link written directly under the floor l
- `family-conventions-checked-not-just-written-down:11` (lines 3364–3364): | **5. (weak form)** some workflow mentions `publish-release.yml`, `--notes-file`, `body_path` or `--generate-notes`, on a non-comment line | Only asks whether *some* notes reached the release — an empty body ships unnoticed, as tailscale's
- `family-conventions-checked-not-just-written-down:19` (lines 3372–3372): | **14.** Some workflow calls `release-notes.sh` (not just names it) to build the body, on a non-comment line; the body is never hand-written into `RELEASE_NOTES.md`; no workflow passes `--generate-notes` | This is the check that replaced f

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
