# app-package-grants

State: implemented for source-bound supplied GitHub grant readbacks.

Implementation: `scripts/policy/app-package-grants.sh`. Tier: remote.

Use `--root ROOT --repo Mavergreen/REPO --revision SHA --observations JSON`.
Shipyard derives the required grants from the exact committed workflows. A
`shipyard-app-package-grants/v1` observation binds the repository and
organization IDs, source revision and digest, collection time, and
`execution_authority: none`. Include the Fleet browser package
`package_access` preview for a VM consumer, and `app_metadata` with its
`app_locator` for a Pins Bot consumer. The package reviewer uses the same
typed comparison as settlement. The App reviewer uses the existing
installation metadata contract, including repository selection and
permissions. The aggregate names each outcome and preserves unavailable
readbacks as blocked. A Fleet `configure --json --preview-package-access`
report with evidence kind `package-access-preview/v1` can be supplied directly
for the package decision. An independently declared App grant stays blocked
until its own readback is supplied. An incomplete package preview cannot
establish a role. Actual provider changes use their own authority and
readback. A successful App token job at an earlier revision is separate
evidence from the grant sampled here.

The explicit Fleet configuration audit also binds each App observation to
the source-selected report repository. A missing installation diagnosis
requires a matching organization installation inventory observation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.
The historical setup note below describes the setup script's handoff to a maintainer.

### creating-a-family-repo:6 (3774–3776)

Binding: Finding:  app-package-grants: maintainer manually grants VM images package write for VM users and pins-bot installation for pins workflow where API cannot.

> 4. By hand, since GitHub's API cannot set them, as the script reminds you: Write on the org's
>    `mavericks-vm-images` package for a repo whose workflow runs `Mavergreen/mavericks-vm`, and the
>    `mavergreen-pins-bot` installation for one that runs the pins bot.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
