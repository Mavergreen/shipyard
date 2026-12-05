# key-scan-before-publish

State: implemented. The scan workflow records a completed scan of the
finished logs and release files for one GitHub run attempt. The publisher
requires the record for a signed release and checks the release inventory's
relative paths and content digests against it. An unreadable distribution
blocks signature inspection. A failed scan creates no record.

Home: `scripts/require_key_scan.sh` and `scripts/policy/key-scan-record.sh`.
Fixtures: `tests/require_key_scan.bats` and `tests/scan_for_key.bats`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### sparkle-updater:21 (2253–2267)

Binding: Finding: key-scan-before-publish: scan finished logs and release files every 12-byte secret-half window raw/hex/base64 variants; always() plus publish condition even failed-after-signing, hit blocks, record required by publisher, PR gate verifies wiring; report location not secret.

> - **Every signing run proves its logs don't carry the key — before publishing.** A signing product's
>   `release.yml` calls `scan-for-key.yml` between the job that signs and `publish-release.yml` (the
>   snippet is at the top of that workflow): it fetches this run's finished job logs and scans them,
>   plus the files about to be released, for every 12-byte window of the key's secret half as raw
>   bytes, hex, and standard/url-safe base64 at each byte alignment (`scan_for_key.py`, which reports
>   where, never what). A hit stops the release; the key must then be treated as public. The job runs
>   under `always()` (plus the publish condition): a run that fails *after* signing left public logs
>   written while the key was in use, and they are scanned too — swift-runtime's first org-key bridge
>   stopped on a missing notes file right after signing, and without `always()` nothing would have
>   scanned it. It is a
>   separate workflow because reading logs needs `actions: read` and a called workflow can't ask for
>   more than its caller grants — adding it to `publish-release.yml` would break every product's
>   publish. `publish-release.yml` instead looks for the scan's record on any signed release
>   (`require_key_scan.sh`) and **refuses to publish** without it; `check-family-conventions.sh` fails a
>   repo whose workflows sign without calling `scan-for-key.yml`, so the gap shows on a PR first.

### family-conventions-checked-not-just-written-down:16 (3401–3401)

Binding: Finding:  key-scan-before-publish: check12 signing workflow needs scan call, signer calls require product/feed-dir and no stdout redirect except stderr, continuation-aware.

> | **12.** A workflow that runs `sign_and_appcast.sh` has some workflow calling `scan-for-key.yml`, on a non-comment line; and every call to `sign_and_appcast.sh` passes `--product` and `--feed-dir` and redirects nothing (`>`, other than `2>`), read as one command across lines that end in `\` | A signing run's logs are public and GitHub masks only the literal secret; `publish-release.yml` refuses a signed release with no scan record, and this catches the missing job on a PR instead — a commented-out mention no longer vouches for the job existing. `sign_and_appcast.sh` writes `<feed-dir>/<product>.xml` itself, so the retired `--pkg … > dist/appcast.xml` call fails here on a PR rather than at signing time |

### consolidation-backlog:9 (3947–3951)

Binding: Finding:  key-scan-before-publish: completed scan adoption, publisher scan record and check12 enforcement, non-GitHub compat outside scope.

> - [x] **Every signing product calls `scan-for-key.yml`** — done 2026-09-11: openssh, tailscale,
>       legacysupport, swift-runtime, porthole, golang, container-tools, clang, magic-trackpad2 and
>       shipyard. `require_key_scan.sh` now refuses a signed release with no scan record, and
>       `check-family-conventions.sh` (check 12) fails a repo that signs without the job. compat is
>       exempt by omission: it is not on GitHub

The workflow graph separately checks that the scan waits for the signing
attempt and that publishing waits for the scan.
