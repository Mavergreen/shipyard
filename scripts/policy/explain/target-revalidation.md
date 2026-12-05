# target-revalidation

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/assert_binary_compatible.sh`. Tier: artifact.

On a MacPro6,1 running 10.9.5, the released Clang `22.1.8-mavericks.37` native
package compiled and ran C and C++ programs with the default configuration,
with the default configuration disabled, and with an explicit x86_64 target.
The published Recaulk `20261201.1` static archive and system wrapper passed
the tagged `strtonum`, `aligned_alloc`, `preadv` and `pwritev` behavior probes
on the same host. These checks cover the named versions and paths. A portable
gate covering every release's hardware revalidation remains open.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### build-equivalence-a-10-9-build-a-build-elsewhere-core-invariant:8 (532–532)

Binding: Finding:  target-revalidation: out-of-band real 10.9 hardware revalidation before trusting release.

> - Back it with **out-of-band re-validation on real 10.9 hardware** before trusting a release.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
