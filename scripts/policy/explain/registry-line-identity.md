# registry-line-identity

State: implemented checkout contract; adoption and prose retirement remain separate.

Enforcement home: `scripts/policy/rules/product-registry.sh`. Tier: checkout.
Native row authority: `scripts/product-name.sh` and `scripts/lib/product-registry.awk`.

The source collection is `scripts/product-names`. No collection is not applicable;
a present collection must be unchanged regular tracked source, or the check blocks.
A verified export works without Git. Candidate, linked, stale or incomplete inputs
cannot pass. The runner uses `product-name.sh observe` and its shared row validator,
then validates the completed frame and actual process status before selecting this
property. Unrelated registry findings do not stand in for this property's verdict.

A row naming a `<product>-<digits>` line repository must use the native
`dev.mavergreen.<product>.<short>` identifier. This does not certify that the
repository or its release exists.

Retirement-list history, provisioner configuration, CA trust and publication are
separate contracts. A passing row observation does not enforce those obligations.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### multiple-upstream-lines:4 (921–933)

Binding: Finding:  line-repo/registry-line-identity: lined repo named product-line, root version and patches; derive line from UPSTREAM_VERSION and cap Renovate at next line; distinct short-name-derived identifier/updater/feed per line, latest release on line repo; ask before flag-day rename.

> **The shape.** A product whose line carries a version part is **lined**, and each line is a repo
> named `<product>-<line version>`: `Mavergreen/golang-126`, `Mavergreen/clang-22`,
> `Mavergreen/nodejs-24`. A product with no line version (`rust`) is not lined, so
> it stays in its own repo (`Mavergreen/rust`). Several products may share a line's repo
> (`clang-22` ships `clang22` and `libcxx22`). The line repo serves its line from the root:
> `UPSTREAM_VERSION` and `patches/` live there, the line is *derived* from `UPSTREAM_VERSION`, never a
> separate input, and Renovate caps the repo at the next line (`matchDepNames: ["go-126"]`,
> `allowedVersions: "<1.27"`). A lined product's pkg identifier is `dev.mavergreen.<product>.<short
> name>` (`product-name.sh check` enforces it), and its updater's bundle id, app, label and feed follow
> from its registry line, so two lines never share one. Every feed is
> `/releases/latest/download/<short name>.xml` on the line's own repo, whose newest release is always
> that line's, so no line needs a fixed per-line feed release. Renaming a line repo is a flag-day step
> and is asked for, never done in passing.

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

### the-manifest-product-mavergreen-plist:5 (2920–2920)

Binding: Finding:  manifest-generated/registry-line-identity: identifier comes from registry and receipt, not user flag.

> | `identifier` | the registry | the pkg receipt; not a flag, so it cannot disagree with the registry |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
