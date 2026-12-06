# registry-no-new-cross

State: implemented in the Shipyard checkout tier.

`shipyard-check` finds the Shipyard registry owner in the source inventory and
reads both tracked declarations from a frozen checkout. It starts at
`1f102bde3b05be8bdac71853776788b67f596337`, the commit that adopted the retiring
list, and checks first-parent changes to both registry files. Every revision
must list the same cross products in both files. Each retained registry row
must come from the preceding revision, so a later commit cannot restore a
retired product or assign its old name to a different product. Shallow history
is sufficient if it reaches the adoption commit. Missing history or
unreadable declarations block the check.

The standalone `product-name.sh check` also validates the current registry.
The tracked `scripts/retiring-cross-names` lists the still-registered cross
names. Their full product rows live in `scripts/product-names`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-toolchain-one-product-default-target-10-9-x86-64:7 (329–330)

Binding: Finding:  registry-no-new-cross: registered retired cross-name pairs maintained in scripts/retiring-cross-names, reference not blanket ban on existing pairs.

> - **The pairs still registered** are listed in `scripts/retiring-cross-names` (see "Short names: the
>   registry").

### short-names-the-registry:2 (2882–2910)

Binding: Finding:  registry-unique/registry-name-safe/registry-line-identity/registry-no-new-cross/ca-trust-contract: exactly one short/id/repo row, safe nonreserved names and IDs, reserved base, exception list of retiring cross pairs only shrinks, lookups reject bad names, line id pattern, new registry release before packaging; CA path fixed/root-owned and keychain denial veto honored by consumers. Split distinct checks.

> **Every product has a short name, registered once, family-wide, in shipyard's
> `scripts/product-names`** — one line, `<short name> <pkg identifier> <repo>`. It names the product's
> directory and is what people type (`mavergreen select go go126`), and the registry is the only place
> uniqueness can be checked: `product-name.sh check` refuses a duplicate name, a duplicate identifier,
> a name outside `[a-z0-9-]` (it becomes a path in a preinstall's `rm -rf`), a name the layout reserves
> (`var`, `bin`, `sbin`, `share`, `mavergreen`, `system-replace`, `base`), an identifier outside
> `dev.mavergreen.*`, and `dev.mavergreen.base`, which is the helper's component. The helper refuses the
> reserved names too, so a hand-made manifest cannot reach them. Many short names may
> share a repo (`clang-22` ships `clang22` and `libcxx22`). `check` also refuses a name ending `-cross`
> ("a product is never named *-cross; one toolchain targets every arch"), except one listed in
> `scripts/retiring-cross-names`, the registered pairs awaiting their family's merge. That list only
> shrinks: a family's merge removes its line there and in `scripts/product-names` together, and it is
> empty when zig merges. `check` also refuses a row without a
> repo, and, in a line repo (`<product>-<digits>`), an identifier other than
> `dev.mavergreen.<product>.<short name>`. Every lookup — `identifier`, `repo`, `updater-bundle-id`,
> `agent-label`, `updater-app`, `feed`, and `shorts <repo>` — refuses a reserved or malformed name even
> where a hand-edited registry lists it. **A registered tree path can be a contract.** `ca-certs` is
> registered ahead of its repo, and its tree path
> `/usr/local/mavergreen/ca-certs/etc/openssl/certs/ca-certificates.crt` is a contract, which nothing
> in code enforces: ca-certs installs its bundle exactly there, root-owned, and leaves out any root the
> running Mac's admin trust settings deny for TLS. golang-127's keychain-union patch (`0008`) already
> lists that file among the roots it trusts; golang-126's patch lists only its own bundle and the system
> paths, not this one. That's a union with the keychain, in which a
> keychain deny vetoes a root found anywhere, not a search order. The family's rule for trust on a Mac
> is that every consumer reaches the keychain's verdict: a consumer that can read the keychain takes
> its verdict, and the bundle serves those that can't.
> **Adding a product means adding its line there and pushing shipyard**:
> `render-manifest.sh` reads the registry beside it and refuses an unregistered name, so the product
> cannot package until it builds with a shipyard release that carries its line. Anything packaged separately is a product of its own (`libcxx22`).

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
