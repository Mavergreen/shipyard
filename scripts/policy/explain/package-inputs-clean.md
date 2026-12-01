# package-inputs-clean

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/stage-package-inputs.sh`. Tier: operation.

Source obligations (frozen skill at 49620af0):

- `standalone-archive:11` (lines 2746–2748): - **AppleDouble files are refused, never stripped.** `stage_standalone.sh` fails on a `._*` file in the tree or a staged app, `check-standalone-archive.sh` on a `._*` entry, and `fetch_product_pkg.sh` on a pkg whose Payload holds one, each 
- `standalone-archive:12` (lines 2749–2752): - **Nothing in a payload is group- or world-writable.** `build_component_pkg.sh` clears group and world write on every entry but a symlink, keeping setuid and setgid (macfuse ships setuid helpers), and makes the payload root 0755, so a umas

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
