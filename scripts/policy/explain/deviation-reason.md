# deviation-reason

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/policy/decisions.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `mavergreen-project-conventions:3` (lines 14–16): **Core rule: match the family unless the upstream or product genuinely differs — and when you deviate, say so in a comment or PR describing why.** A silent deviation reads as a mistake; a documented one reads as a decision.
- `mavergreen-project-conventions:4` (lines 18–24): **Each product leaves Mavericks easier to target than it found it.** Mavergreen is not only making things for Mavericks; it is making it systematically, incrementally and persistently easier to make things for Mavericks. A fix a product nee

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
