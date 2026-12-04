# ingredient-link-owner

State: implemented in the native ingredient renderer. Per-key origin and Renovate manager ownership decide links. Repository owners must have the exact GitHub path shape and ref data is encoded as one URL segment.

Existing or intended home: `scripts/ingredient-notes.sh`. Tier: operation.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-notes:38 (1815–1818)

Binding: Finding: ingredient-link-owner: REF/TAG/VERSION in pin with GitHub REPO links compare old/new, only that key, not unrelated BASE.

>   1. a `REF`, `TAG` or `VERSION` key in a `KEY=VALUE` pin that also carries
>      `REPO=https://github.com/<owner>/<repo>[.git]` links `<repo>/compare/<old>...<new>`. Only that key:
>      `BASE=` beside it in container-tools' `components/boot2docker/version` is a Debian image, and a
>      boot2docker compare would be a confidently wrong link for it;

### release-notes:39 (1819–1831)

Binding: Finding: ingredient-link-owner: owner manager matched file pattern and currentValue/currentDigest on same key line, local before preset; releases/attachments link tag, tags compare, invert only literal extractVersion around one group; ambiguous template/other datasource is owned but unlinked, never guess.

>   2. the Renovate `customManager` that owns the pin — the repo's `.github/renovate.json` first, then
>      the shipyard preset it extends — where "owns" means its `managerFilePatterns` match the path and
>      its `matchStrings` put `currentValue` (or, with none, `currentDigest`) on that KEY's own line
>      (any line, for a whole-file pin). `github-releases` and `github-release-attachments` link
>      `https://github.com/<owner>/<repo>/releases/tag/<tag>`, `github-tags` links
>      `compare/<old tag>...<new tag>`; the tag is the version with `extractVersionTemplate`'s literal
>      text around `(?<version>…)` put back (`^v(?<version>.+)$` → `v<version>`,
>      `^swift-(?<version>.+)-RELEASE$` → `swift-<version>-RELEASE`), and `<owner>/<repo>` is
>      `packageNameTemplate`, else `depNameTemplate` when it has that shape. A template that is anything
>      but literal text around that one group — an optional `^v?`, alternation, a class — cannot say
>      which tag exists, so the manager owns the pin with no link rather than guess; so does a manager on
>      any other datasource (docker, git-refs). A manager whose upstream always tags with a `v` says
>      `^v`, not `^v?`;

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
