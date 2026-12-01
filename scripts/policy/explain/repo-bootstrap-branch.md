# repo-bootstrap-branch

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `fleet:configure`. Tier: remote.

Source obligations (frozen skill at 49620af0):

- `creating-a-family-repo:1` (lines 3717–3717): ## Creating a family repo
- `creating-a-family-repo:2` (lines 3719–3720): An agent may create the GitHub repo, with the maintainer's permission for that repo, and only through `scripts/setup-family-repo.sh`, so every repo starts with the same settings:
- `creating-a-family-repo:3` (lines 3722–3727): 1. `sh scripts/setup-family-repo.sh create NAME "DESCRIPTION"` makes `Mavergreen/NAME`, empty and **public**, and writes the family's settings: issues and projects on, wiki off, every merge method and auto-merge allowed, and Actions' token 
- `creating-a-family-repo:4` (lines 3728–3732): 2. Push the history to a branch first and let CI go green there (see "Propose a branch when only CI can prove it"), then push `main`. A workflow whose triggers all name `main` runs on no other branch, and GitHub lists no workflow until one 
- `creating-a-family-repo:5` (lines 3733–3740): 3. `sh scripts/setup-family-repo.sh settle NAME` again: with `main` there, it moves the open PRs based on the first-push branch to `main`, makes `main` the default branch and protects it, requiring what `scripts/required-checks.sh` prints f
- `creating-a-family-repo:6` (lines 3741–3743): 4. By hand, since GitHub's API cannot set them, as the script reminds you: Write on the org's `mavericks-vm-images` package for a repo whose workflow runs `Mavergreen/mavericks-vm`, and the `mavergreen-pins-bot` installation for one that ru
- `creating-a-family-repo:7` (lines 3744–3745): 5. No secrets: the repo already sees the org's `SPARKLE_PRIVATE_KEY`, `MAVERICKS_VM_KEY` and `PINS_BOT_PRIVATE_KEY`, because it is public. Do not tell the maintainer to set any.
- `creating-a-family-repo:8` (lines 3747–3748): `settle` is idempotent, so it also brings an existing repo back in line; `sh scripts/audit-repo-settings.sh` lists every repo that has drifted.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
