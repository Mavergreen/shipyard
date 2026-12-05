# pin-suffix-compared

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-family-conventions.sh`. Tier: checkout.

The offline RE2 adapter at `scripts/policy/renovate-counter.sh ROOT` checks
locally declared regex managers against captured tracked pin files. It verifies
that a numeric versioning group covers the counter's exact bytes. Exit 1
signals a comparison failure. Exit 2 signals unavailable evidence, including a
missing local Go compiler or an unsupported manager configuration.
`check-family-conventions.sh --require-native-renovate-counter` requires the
same result locally. The shared CI workflow enables this mode and supplies
its pinned compiler when tracked source declares an enabled regex manager.
The ordinary local gate retains its legacy comparison when native evidence
is unavailable.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:29 (685–698)

Binding: Finding: EXAMPLE JSON illustrates custom manager and conditional exception, canonical :30–:33 and automerge-exception; sample patch-only automerge is not family default; inspect manager semantics rather than treating unrelated :20 ingredient tracking as duplicate.

> ```json
> "customManagers": [{
>   "customType": "regex",
>   "managerFilePatterns": ["/^UPSTREAM_VERSION$/"],
>   "matchStrings": ["^(?<currentValue>.+?)\\s*$"],
>   "depNameTemplate": "acme/foo",
>   "datasourceTemplate": "github-tags",
>   "extractVersionTemplate": "^v(?<version>.+)$"
> }],
> "packageRules": [
>   {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["patch"], "automerge": true},
>   {"matchDepNames": ["acme/foo"], "matchUpdateTypes": ["minor","major"], "automerge": false}
> ]
> ```

### renovate-automerge:33 (705–711)

Binding: Finding:  pin-suffix-compared: custom versioning must compare -mavericks.N as build component; no silent default suffix coercion.

> - **A pin on a sibling's `-mavericks.N` release needs versioning that compares N:**
>   `"versioningTemplate": "regex:^(?<major>\\d+)\\.(?<minor>\\d+)\\.(?<patch>\\d+)-mavericks\\.(?<build>\\d+)$"`.
>   Renovate's default versioning coerces the suffix away, so `.1` and `.4` compare **equal** and the bot
>   proposes nothing — no PR, no error, and the Dashboard still lists the dep as tracked. swift-runtime's
>   swift-toolchain pin sat at `6.3.3-mavericks.1` through `.2`, `.3` and `.4` this way, *after* its
>   manager was wired. The golang consumers (container-tools, tailscale) do this; `check-family-conventions.sh` fails a manager whose
>   captured pin ends in `-mavericks.N` without it.

### family-conventions-checked-not-just-written-down:18 (3403–3403)

Binding: Finding:  pin-suffix-compared: check13 captures mavericks suffix N in Renovate regex versioning.

> | **13.** A Renovate manager whose captured pin ends in `-mavericks.N` has a `regex:` versioning that captures N | Default versioning coerces `-mavericks.N` away, so every repackage compares equal and the pin never moves — silently, with the dep listed as tracked. swift-runtime missed three swift-toolchain releases this way |

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
