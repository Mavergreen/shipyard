# stage-product-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/stage_product.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `stage-product-sh-the-one-way-to-get-install-scripts:1` (lines 3014–3014): ### `stage_product.sh`: the one way to get install scripts
- `stage-product-sh-the-one-way-to-get-install-scripts:2` (lines 3016–3020): Stage the product's files under `<stage>/usr/local/mavergreen/<product>/` (and anything the OS dictates elsewhere), then call `sh "$SHIPYARD_SCRIPTS/stage_product.sh"`. It refuses a stage with nothing in it; a product whose every file lives
- `stage-product-sh-the-one-way-to-get-install-scripts:3` (lines 3022–3038): - **preinstall**: first, for every `--requires <short>` (repeatable), refuses to proceed — before `mavergreen unlink`, before anything else — if `usr/local/mavergreen/<short>/mavergreen.plist` is missing on the target volume, naming this pr
- `stage-product-sh-the-one-way-to-get-install-scripts:4` (lines 3039–3042): - **postinstall**: `mavergreen link <product>`, failing the install if it fails; then, on the boot volume only, `mavergreen slim apply <product>`, whose failure prints `<product>: could not slim; the universal tree stays` and never fails th
- `stage-product-sh-the-one-way-to-get-install-scripts:5` (lines 3044–3054): `--requires` replaces a hand-written "is product X installed?" or "is it new enough?" check in a preinstall hook: 1password once checked for Porthole and Container Tools, signal-desktop only for Porthole, and Porthole for nothing, and the t
- `stage-product-sh-the-one-way-to-get-install-scripts:6` (lines 3056–3067): Require what you use, at the version that has it. The 10.9 SDK is installed once, by `sudo longboat sdk install 10.9`, as the product `sdk10-9`, and each toolchain's `SDKs` links to `../sdk10-9/SDKs` instead of shipping a copy. So clang-22'
- `stage-product-sh-the-one-way-to-get-install-scripts:7` (lines 3069–3086): Both anchor on Installer's target volume and never on `/`: with none, the preinstall removes nothing and the postinstall fails. **A product's own steps go in the hooks**, appended to the generated scripts, never in a hand-written script: th
- `family-conventions-checked-not-just-written-down:30` (lines 3383–3383): | **23.** A repo that builds a `.pkg` (the same test as 21) calls `stage_product.sh`, on a non-comment line of a tracked, non-test `*.sh`, `*.yml`, `*.yaml`, `*.cmake` or `CMakeLists.txt`, at command position — line start, after `;` `&` `\|

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
