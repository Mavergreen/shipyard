# notes-patch-inventory

State: implemented in the shared release notes operation.

The registered renderer uses the shared patch inventory over the exact baseline comparison. It reports changed patch files and overlays while ignoring release notes and ingredient pins.

Existing or intended home: `scripts/release-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:32 (1775–1788)

Binding: Finding: notes-order/notes-patch-inventory/notes-no-duplicate-title: exact title, legacy prose, before-update requires then rebuild, changed bullets/upstream, patches, ingredients, notice/floor/compare; patch inventory includes .patch/.diff and patches/overlays anywhere excluding notes/pins; minted legacy prose must not include title.

> - **The shape, in order:** title; a minted tag's legacy `.md` prose; `### Before you update` when `requires/` or `rebuild` exists (one
>   `- Install <short> <min> or later first.` bullet per requirement, then the `rebuild` line); `### What
>   changed` (the `changes/` bullets first, then the generated upstream line, which with `changes/`
>   present never says "packaging changes only": a port's repackage that moved no pin and no patch
>   says `- Built on upstream <P> <UP> (no upstream change).`); `### Our patches` when one of our modifications
>   changed; `### Build ingredients` when a pin moved; then a footer (`notice` first, then the floor
>   line and a compare link). A release with no `release-notes/<TAG>/` still says what changed.
>   `patch-notes.sh` finds "our patches" as any `*.patch`/`*.diff`, or anything under a `patches/` or
>   `overlays/` directory, at any depth (never `release-notes/`, and never a pin `ingredient-notes.sh`
>   already reports), changed since the previous tag — so a repackage that adds one (tailscale's
>   `darwin-exit-nodes.patch`) no longer claims "packaging changes only". **A minted legacy `.md` must
>   NOT carry its own title**: the generator emits the title itself and slots the prose verbatim after
>   it, so a note beginning with a heading produces two. **Two files still do** (historical, so a
>   regeneration of one of these exact tags would be a surprise without this list):

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
