# automerge-exception

State: implemented for the objective checkout evidence. An automerge
package rule needs a valid matcher shape and a nonblank description. Review the
description for why a successful build can still be wrong. The checkout gate
can verify a test-status bypass only where there is no tracked workflow. It
blocks when there are workflows and cannot establish a build-free repository.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### renovate-automerge:10 (606–607)

Binding: Finding:  automerge-exception: ignoreTests true only when no build exists to gate; explicit override.

> - A repo with **no build to gate** must set `ignoreTests: true` locally (opt back into blind automerge)
>   — this is the one legitimate use; shipyard itself does it.

### renovate-automerge:26 (673–675)

Binding: Finding:  automerge-exception: restrict only build-green-but-wrong cases; description explains why, every automerge rule requires description.

> **Restrict automerge only where a bad bump would BUILD FINE AND BE WRONG** — the case a green build
> cannot catch — and say so in the rule's `description`. `check-family-conventions.sh` fails an
> automerge rule with no description: unexplained, an exception is indistinguishable from drift.

### renovate-automerge:27 (677–681)

Binding: Finding:  automerge-exception: swift LLVM branch example qualifies; golang allowedVersions cap is separate line policy, no unnecessary automerge exception.

> The live example: swift-toolchain gates minor/major Swift bumps because `LLVM_BRANCH` is
> `swift/release/<minor>` and must follow, which no regex can infer; left alone it builds the new Swift
> against the old LLVM build support and succeeds. By contrast golang needs no exception — the Renovate
> cap on `go-126` (`allowedVersions: "<1.27"`) already stops it, so a Go minor that needs a new line
> never reaches this repo's automerge at all; it becomes a new repo (`golang-127`) instead.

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

### family-conventions-checked-not-just-written-down:20 (3405–3405)

Binding: Finding:  automerge-exception: check4b every automerge package rule description explains build-green-but-wrong exception.

> | **4b.** A `packageRules` entry touching `automerge` carries a `description` saying why | The family default is ship-if-green. An exception is legitimate only where a bad bump would BUILD FINE AND BE WRONG (swift-toolchain: a minor Swift bump needs `LLVM_BRANCH` to follow, which no regex can infer). Unexplained, an exception is indistinguishable from drift |

### consolidation-backlog:7 (3940–3942)

Binding: Finding:  automerge-policy/automerge-exception: completed preset ship-if-green all severities, only build-green-but-wrong reasoned exception.

> - [x] Automerge policy stated in the preset — done 2026-07-30. **Ship-if-green**: patch, minor and
>       major automerge once the build passes; fix forward in a `-mavericks.N+1` release. Exceptions
>       only where a bad bump would build fine and be wrong, and the gate demands the reason

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
