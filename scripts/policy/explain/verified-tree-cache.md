# verified-tree-cache

State: implemented at the product archive cache boundary.

The cache records the release archive digest and observed tree identity after
verification. An unchanged tree takes the cached path. A changed tree goes
through archive verification and an inventory comparison before it can get a
new stamp. Unexpected paths and trees that change during verification fail.
Clang may add its SDKs directory and links named by the central SDK pins. The
cache identity records that explicit scope and still measures the generated links.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### arm64-is-built-on-linux:5 (1288–1295)

Binding: Finding: NEW verified-tree-cache: fetch scripts stamp pin SHA256 plus tree identity after verification before trusting cache; arm64-linux revisit runner costs, 10.9 AArch64 backend or Linux-only smoke failure; no claim Linux/Mac builds byte-identical.

> **Why:** the family's own toolchain targets arm64 from Linux, so the macOS runner bought only the
> launch, and that is the smoke's job. A scarce runner is spent once per release instead of once per
> build. **What it costs:** a Linux build is not proven to match a Mac build bit for bit; the smoke is the
> backstop. Fetch scripts also stamp a verified unpacked pin (`.mavergreen-tree-verified`, keyed on the pin
> sha256 plus the tree's identity) and trust it afterwards, which took a Linux three-language configure
> from 57-74 s to 3-4 s. **Revisit when** GitHub changes macOS arm64 runner availability or pricing;
> clang22 gains a 10.9-hosted AArch64 backend (the universal toolchain has shipped); or a Linux-built
> arm64 binary fails `modern-smoke` in a way a Mac build would not have.
