# key-bridge

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/sign_and_appcast.sh`. Tier: runtime.

When a workflow deliberately strands installed clients, the shared signing
command requires `--allow-key-change --key-change-reason 'PUBLIC REASON'`.
It records the reason after validating the new signature. A bridged change
still signs the first package with the live client's old key and the next
package with the key read from the bridge package after publication. The
runtime check leaves source-side workflow documentation and the release
credential operator's timing outside its observation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:23 (2277–2281)

Binding: Finding: key-bridge: ship new public key signed with old secret first, switch secret after publish; allow-key-change only deliberate documented decision to strand installed clients.

>   - **Changing a product's key** (e.g. moving to the org-wide key): ship the new `.pub` in a **bridge
>     release signed with the OLD key** — the check passes and says the next release needs the new
>     key — then switch `SPARKLE_PRIVATE_KEY` after it publishes. Swapping key and secret together
>     fails the check, because every installed updater would reject that release. Only a deliberate
>     decision to strand installed clients passes `--allow-key-change`, and the workflow must say why.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
