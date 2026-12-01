# registry-member

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### shipyard-consume-its-facilities-never-hand-roll-them:39 (239–239)

Binding: Fetch pinned release package verified against its release SHA256SUMS, select registry-derived component identifier and extract freshly through portable pkg_read on 10.9/Linux.

> | `fetch_product_pkg.sh` | one component of a pinned Mavergreen release's `.pkg` (`librecaulk.a` out of Recaulk's, say), verified against that release's `SHA256SUMS`, picked by the identifier the registry gives its short name, extracted afresh through `pkg_read.sh`; runs on 10.9 and Linux | `pkgutil --expand-full` (absent on 10.9), or a per-repo copy of this fetch |

### multiple-upstream-lines:10 (956–958)

Binding: Finding:  registry-member: register new short names and repo in shipyard product-names and push shipyard first.

> 2. Register its short names in shipyard's `scripts/product-names` with the new repo
>    (`go127 dev.mavergreen.golang.go127 golang-127`), and push shipyard first:
>    nothing packages, and no updater builds, for an unregistered name.

### family-conventions-checked-not-just-written-down:31 (3384–3384)

Binding: Finding:  registry-member: check24 pkg builder GITHUB_REPOSITORY matches registered repo name, owner ignored; product-layout exception.

> | **24.** A repo that builds a `.pkg` (the same test as 21), where `$GITHUB_REPOSITORY` is set, is the repo of at least one short name in shipyard's `scripts/product-names` (by name, not owner); a `product-layout` deviation exempts it | Every feed URL and updater identity is derived from the registry's repo, so a repo the registry does not name publishes feeds no installed updater polls. The short names themselves are known only at package time, where conformance's `repository` check holds each to its registered repo; this finds an unregistered or renamed repo on the PR |

### new-project-checklist:24 (3853–3857)

Binding: Finding:  registry-member/product-single-prefix/stage-product-only/base-first: register product first, stage own tree and hooks via shared helper, product archive includes base via set_install_floor.

> 14. If it ships a `.pkg`: register its short name, pkg identifier and repo in shipyard's
>     `scripts/product-names` first; stage
>     everything under `usr/local/mavergreen/<short name>/`; get the install scripts and manifest from
>     `stage_product.sh` (product-specific steps as hooks); wrap with `set_install_floor.sh`, which
>     adds `dev.mavergreen.base`. See "Install layout and identity".

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
