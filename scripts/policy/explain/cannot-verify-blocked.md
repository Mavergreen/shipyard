# cannot-verify-blocked

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/evaluate.sh`. Tier: checkout.

Source obligations (frozen skill at 49620af0):

- `family-conventions-checked-not-just-written-down:61` (lines 3493–3501): **Cannot-verify is a FAILURE, never a pass.** Where a check needs something the environment may not have — a git checkout to ask what is tracked, `python3`, PyYAML — it fails and names what to install, rather than skipping. A gate that pass
- `family-conventions-checked-not-just-written-down:62` (lines 3503–3506): **shipyard must satisfy every convention it exports.** It could not before it had a `release.yml` of its own — the gate exits early in a repo with none — which is how a defect in check 7d stayed invisible in the one repo whose files contain

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
