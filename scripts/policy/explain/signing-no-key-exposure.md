# signing-no-key-exposure

State: implemented for the shared signing command. It sends the key through
a pipe to the signer's standard input and clears it from the signer,
downloader and verifier environments. The trace fixture checks stdout,
stderr, the signer arguments and the generated feed for key fragments.

Home: `scripts/sign_and_appcast.sh`. Tier: operation.
Fixture: `tests/sign_and_appcast_key.bats`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### release-workflow:21 (1085–1086)

Binding: Finding:  publish-eligible/signing-no-key-exposure: sign/appcast and publish only when release=yes, fork PR resolves no and cannot access private signing key.

> - Sign/appcast and publish steps gate on `steps.ver.outputs.release == 'yes'`. Fork PRs never touch
>   `SPARKLE_PRIVATE_KEY` (they resolve `release=no`).

### sparkle-updater:3 (2158–2159)

Binding: Finding: updater-independent/signing-no-key-exposure: every product updater must not link product updated, verify loads; EdDSA secret org key signs.

> - Every product ships a Sparkle updater `.app` that **must not link the product it updates** (self-update
>   circularity — assert with `otool -L`). EdDSA-signed; private key is the `SPARKLE_PRIVATE_KEY` secret.

### sparkle-updater:20 (2244–2252)

Binding: Finding: signing-no-key-exposure: feed secret via printenv pipe to signer stdin, never argv/trace/expansion/slice/encoding/file; sh -x fixture checks 16-character fragments.

> - **The signing key never meets a command line or a trace.** A public repo's Actions logs are public,
>   and GitHub masks only the *literal* secret: a trace, a slice or a re-encoding goes out as-is.
>   `sign_and_appcast.sh` feeds the key to `ed25519-sign -f -` with `printenv SPARKLE_PRIVATE_KEY |`, so
>   the shell never expands it — neither `ps` nor `sh -x` can show it — and
>   `tests/sign_and_appcast_key.bats` runs it under `sh -x` and fails on any 16-character piece of the
>   key. In anything of your own: never put `$SPARKLE_PRIVATE_KEY` in a command, not even
>   `[ -n "$SPARKLE_PRIVATE_KEY" ]` (a trace prints it — use `printenv SPARKLE_PRIVATE_KEY | grep -q .`),
>   and never decode, slice, or write it anywhere. Until 2026-09-10 the key was an argv to
>   `ed25519-sign -s`, beside a comment saying it never was.

### consolidation-backlog:8 (3943–3946)

Binding: Finding:  signing-no-key-exposure: completed removal of signer -s secret argv, stdin -f - path; historical release detail is evidence.

> - [x] **Remove `ed25519-sign -s`** (the key as an argv) — done 2026-09-11 (mavericks-ed25519
>       3efe029), once `sign_and_appcast.sh` passed the key with `-f -` on `main` (7369bd2) and
>       ed25519 20221003-mavericks.4 had shipped `-f`; shipyard v1.0.151 signed through that path.
>       The *release* dropping `-s` is the next ed25519 release after 3efe029

Workflow release eligibility also controls when the signing command receives
a key. This operation fixture uses a throwaway key and performs no release.
