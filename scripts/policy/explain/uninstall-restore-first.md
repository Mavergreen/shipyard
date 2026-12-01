# uninstall-restore-first

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `the-helper-mavergreen:1` (lines 2937–2937): ### The helper: `mavergreen`
- `the-helper-mavergreen:2` (lines 2939–2941): POSIX `sh`, 10.9-safe. Every command takes `--root <volume>` (default `/`), and the install scripts pass Installer's target volume rather than assuming `/`; with any other root it never runs `launchctl`, and it forgets receipts on that volu
- `the-helper-mavergreen:3` (lines 2943–2943): | Command | Does |
- `the-helper-mavergreen:4` (lines 2944–2944): |---|---|
- `the-helper-mavergreen:5` (lines 2945–2945): | `link <product>` | creates its `<cmd>-<line>` links, and the bare names if it is (or becomes) selected; idempotent |
- `the-helper-mavergreen:6` (lines 2946–2946): | `unlink <product>` | removes every farm link into it; never changes a selection |
- `the-helper-mavergreen:7` (lines 2947–2947): | `select <group> [<product>]` | prints the selection, or moves it: the group's bare links swap to that member |
- `the-helper-mavergreen:8` (lines 2948–2948): | `list` | one line per installed product: short name, group, line (`-` for none), version, `selected` |
- `the-helper-mavergreen:9` (lines 2949–2949): | `check` | dangling farm links, links into a directory with no manifest, a manifest whose `product` is not its directory, missing links, system-replace drift — each on stderr, non-zero on any. scripts/assert-installed-shipyard.sh runs it |
- `the-helper-mavergreen:10` (lines 2950–2950): | `uninstall <product>` | below |
- `the-helper-mavergreen:11` (lines 2951–2951): | `system-replace <product>` / `system-restore <product>` | below |
- `the-helper-mavergreen:12` (lines 2952–2952): | `slim status\|on\|off` | shows or sets whether installed products are thinned to this Mac's arch (default on for an x86_64 Mac, off on Apple Silicon); `on` slims every installed product now; `off` restores nothing and names the products t
- `the-helper-mavergreen:13` (lines 2953–2953): | `slim apply <product>` | thins that product's `slim-host` files now (see "The toolchain: one product, default target 10.9 x86_64"); every postinstall calls it |
- `the-helper-mavergreen:14` (lines 2954–2954): | `version` | the helper's version |
- `the-helper-mavergreen:15` (lines 2956–2972): **`uninstall`** first refuses, exit 1 and nothing removed, while another installed product's tree (a directory under the prefix holding a `mavergreen.plist`) holds a symlink that resolves into this product's tree, relative or absolute and e

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
