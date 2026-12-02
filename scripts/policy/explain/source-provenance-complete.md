# Complete derived provenance

Contract: The explicit source-operation tier independently compares the current complete source snapshot, every named prepared tree, and the versioned manifest from the shared preparation operation. Missing or unsupported evidence blocks verification; changed bytes, extra inputs, or incomplete derived provenance fail. Checkout checks do not claim this later-tier proof.

Run `shipyard-check --root PRODUCT --sources PREPARED` after `prepare-product-sources.sh`. The provenance rule also compares `.shipyard-provenance.txt` with output derived from the complete manifest; hand-written input summaries cannot replace it.

Implementation: `scripts/policy/rules/sources.sh`. Regression suite: `tests/policy-prepared-sources-test.sh`.

This supplemental operation contract does not retire broader source-verification, signing, release-notes, or product-behavior obligations in the reviewed inventory.
