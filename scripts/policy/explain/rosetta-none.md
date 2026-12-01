# rosetta-none

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lib/host-arch.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `rosetta-none-ci-included-x86-64-runs-on-10-9:1` (lines 2446–2446): ## Rosetta: none, CI included; x86_64 runs on 10.9
- `rosetta-none-ci-included-x86-64-runs-on-10-9:2` (lines 2448–2454): **The family is getting rid of Rosetta before Apple does.** macOS 28 removes it. The maintainer's rule: **no new use of Rosetta, in a build or in a test, on a developer's Mac or on a CI runner.** x86_64 code runs in exactly two places: nati
- `rosetta-none-ci-included-x86-64-runs-on-10-9:3` (lines 2456–2459): **A test of the shipped x86_64 product belongs in the acceptance job.** Whatever a test asserts by executing the product (it starts, its defaults, what its own tools read), assert it in the guest, against the INSTALLED product, in the scrip
- `rosetta-none-ci-included-x86-64-runs-on-10-9:4` (lines 2461–2466): **A test decides "cannot execute x86_64 here" from the host's CPU, never by trying.** GitHub's arm64 macOS runners have Rosetta installed, so a probe that runs the binary and SKIPs on "Bad CPU type" silently runs it translated there. Ask th
- `rosetta-none-ci-included-x86-64-runs-on-10-9:5` (lines 2468–2475): **A build step that runs translated** (an x86_64 code generator, a host tool, a stage-0) has an arm64-native alternative that produces the same output; find it. A Rosetta dependency need not spell `arch -x86_64` anywhere: an Apple Silicon b
- `rosetta-none-ci-included-x86-64-runs-on-10-9:6` (lines 2477–2483): **Existing uses are debt, declared until they are gone.** A repo that still runs something translated declares it in `INGREDIENTS.md` under `## Conformance deviations` as `- rosetta:<scope>: <what runs translated>; exit: <where it moves>`, 
- `rosetta-none-ci-included-x86-64-runs-on-10-9:7` (lines 2485–2487): **Inventory:** list every declaration family-wide with `grep -h '^- rosetta:' */INGREDIENTS.md` across the family's checkouts, or read check 25's output. When the inventory is empty, make any Rosetta use a hard failure, not just an undeclar
- `rosetta-none-ci-included-x86-64-runs-on-10-9:8` (lines 2489–2489): **Parity:** the native 10.9 leg never uses Rosetta, because it already targets and runs x86_64.
- `family-conventions-checked-not-just-written-down:32` (lines 3385–3385): | **25.** A tracked `*.sh`, `*.yml`, `*.yaml`, `*.cmake`, `CMakeLists.txt` or `*.bats` file, `tests/` included, whose content — outside a whole comment line or a trailing ` #…` remark — contains `arch -x86_64`, `arch -arch x86_64`, `/usr/bi

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
