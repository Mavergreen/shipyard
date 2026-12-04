# helper-version-output

State: implemented by the installed `mavergreen version` command. The base
component stamps the package version into the helper before its postinstall
places it in the selected target volume. The fixture builds that component and
runs its packaged postinstall and version command against a temporary volume.

Contract: The helper version command prints the installed helper version.

Implementation: `scripts/mavergreen.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### the-helper-mavergreen:14 (2979–2979)

Binding: Finding: NEW helper-version-output: version command prints helper version.

> | `version` | the helper's version |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
