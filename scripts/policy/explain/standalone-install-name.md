# standalone-install-name

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/check-standalone-archive.sh`. Tier: artifact.

Source obligations (frozen skill at 49620af0):

- `standalone-archive:13` (lines 2753–2759): - **Judged by `check-standalone-archive.sh`**: the one top directory; no manifest, updater, launchd job, pkg scripts or AppleDouble entry; no symlink, `#!` script or text file naming `/usr/local/mavergreen`; every Mach-O's loads, rpaths and
- `standalone-archive:14` (lines 2760–2767): - **Standalone means no install of the product itself; its requires stay dependencies.** Given the pkg's `mavergreen.plist` (`--plist`, which `artifact-facts.sh` passes, and `stage_pkg_from_archive.sh` writes from its `--requires`), scripts
- `standalone-archive:15` (lines 2768–2777): - **Text that names a prefix on purpose is declared, path by path.** `- standalone-text:<archive-path glob>: <reason>` under `## Conformance deviations` turns a script's or text file's findings (a self-reference, an undeclared dependency, a
- `standalone-archive:16` (lines 2778–2785): - **A dylib whose absolute install name is load-bearing is declared, path by path.** `- standalone-install-name:<glob>: <reason>` lets a matching dylib keep an install name outside the system and `@` prefixes only when that name is the file
- `standalone-archive:17` (lines 2786–2787): - **A single static binary where the product allows it**, which a user can drop into `/usr/local/bin` or anywhere; otherwise the directory is the unit.
- `standalone-archive:18` (lines 2788–2792): - **The release notes describe the archive, from the archive.** `release-notes.sh --standalone dist/<archive>` writes a `### Standalone archive` section: the file name, that it unpacks anywhere with no installer and no root, its `bin/` comm
- `standalone-archive:19` (lines 2793–2797): - **Adoption is grandfathered.** A `standalone <repo> <short>` line in `scripts/conventions-grandfathered` turns the missing archive into a `::warning::`. Seeded 2026-11-22 with every registered product but Drydock's; `MAX_STANDALONE` in `t
- `standalone-archive:20` (lines 2798–2800): - **Where a standalone form is meaningless** (a kext, a system extension, a launchd daemon, SDK or data products, presets), declare `- no-standalone[:<short glob>]: <reason>` under `## Conformance deviations`. Declaring it while also publis
- `standalone-archive:21` (lines 2801–2802): - **Revisit** when a product cannot be relocated without patching upstream, or when the Mavergreen CLI's design reaches how it fetches products.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
