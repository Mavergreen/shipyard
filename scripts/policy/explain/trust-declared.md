# trust-declared

State: implemented for registered product checkouts. Tier: checkout.

Every product makes a trust decision or makes none, and its
`INGREDIENTS.md` says which in exactly one line outside the conformance
deviations:

- `- trust: keychain-union: <tracked test>`: default trust is the union of
  the keychain's trusted anchors and every bundle file, with ca-certs'
  contract path first; a keychain Deny vetoes a chain wherever the
  certificate came from; `SSL_CERT_FILE`/`SSL_CERT_DIR` shape only the file
  half; off macOS the keychain half is inert. The named test exercises it.
- `- trust: none: <reason>`: the product makes no TLS or certificate
  decisions.
- `- trust: deviates: <tracked gap>`: the product does not yet follow the
  union, and the reference names where the fix is tracked.

The checker fails when the line is absent, repeated, empty, names another
model, or names a keychain-union test that is not a tracked file. Reviewers
judge whether the attestation is true; the payload heuristic and the
behavioural harness in the 10.9 guest are separate, later contracts.

Implementation: `scripts/policy/rules/trust-declared.sh`.
