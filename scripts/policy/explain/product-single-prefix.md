# product-single-prefix

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/mavergreen.sh`. Tier: runtime.

Source obligations (frozen skill at 49620af0):

- `install-layout-and-identity:1` (lines 2804–2804): ## Install layout and identity
- `install-layout-and-identity:2` (lines 2806–2809): **Every product owns exactly one directory, `/usr/local/mavergreen/<product>/`.** What installed a file is readable from its path; an upgrade replaces the directory wholesale, so a file the newer payload stopped carrying is gone rather than
- `install-layout-and-identity:3` (lines 2811–2826): ``` /usr/local/bin/mavergreen the helper; the only family file in /usr/local/bin /etc/paths.d/mavergreen /usr/local/mavergreen/bin and /usr/local/mavergreen/sbin /etc/manpaths.d/mavergreen /usr/local/mavergreen/share/man /usr/local/mavergre
- `install-layout-and-identity:4` (lines 2828–2834): **Discovery is one family link farm on the path, never links in `/usr/local/bin`.** `path_helper` reads `paths.d` for every login shell, identically on 10.9 and modern macOS, and a farm of our own can never collide with Tigerbrew, MacPorts-
- `install-layout-and-identity:5` (lines 2836–2838): Everything in a product's `bin/`, `sbin/` and `share/man/man*/` is exported by default; `--exclude <path in the tree>` keeps one out (shipyard excludes `bin/cmake`, `bin/ctest` and `bin/cpack`, so only its `shipyard-*` launchers reach the f
- `install-layout-and-identity:6` (lines 2840–2853): **A product's pre-uninstall hook** is a fixed path in its tree, `<product>/libexec/mavergreen/pre-uninstall` — no manifest key, and never a symlink (the helper refuses one outright, unread: the payload is ours, so a hook is never legitimate

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
