# branch-before-ci-only

State: planned migration; this entry does not claim portable enforcement.

Existing or intended home: `scripts/lifecycle-preflight.sh`. Tier: decision.

Source obligations (frozen skill at 49620af0):

- `pushing-is-a-request-for-ci-feedback-not-a-save-button:1` (lines 971–971): ## Pushing is a request for CI feedback, not a save button
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:2` (lines 973–975): Since no branch push supersedes another (see `concurrency` below), **every push you make builds to completion** across a family of macOS runners — and in the eight auto-cut repos a push to `main` may also cut and publish a release. Pushing 
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:3` (lines 977–978): - **Push when you want the answer**, not every time you have a commit. A series of commits is one push. Local commits cost nothing; a push costs runner minutes and everyone's feedback latency.
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:4` (lines 979–981): - **Look at what is already running first.** `gh run list --branch main --limit 5` (add `-R Mavergreen/<repo>` from elsewhere). Queuing another build behind three in-flight ones delays the answer you actually came for.
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:5` (lines 982–983): - **Before pushing to `main` in an auto-cut repo, know whether this push releases.** If `UPSTREAM_VERSION` has no release yet, it does.
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:6` (lines 984–987): - **Push straight to `main` by default.** A PR needs a specific reason (CI's verdict before a change can publish in an auto-cut repo, or a change someone else should see first); state it and ask the maintainer before opening one. Otherwise 
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:7` (lines 988–988): - **Propose a branch when only GitHub CI can prove the change.** Examples:
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:8` (lines 989–989): - a `release.yml` or other workflow change;
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:9` (lines 990–990): - a new job;
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:10` (lines 991–991): - a job for the other kind of host (macOS-only work from a Linux box, or the reverse);
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:11` (lines 992–992): - anything whose first real run is a release.
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:12` (lines 994–1001): Say so ("only CI can prove this; I propose branch `<name>`") and push there once the maintainer agrees. `main` stays green while CI finds what local runs can't. Once the branch is green, rebase it onto `main` and fast-forward; never a merge
- `pushing-is-a-request-for-ci-feedback-not-a-save-button:13` (lines 1002–1003): - This is also why an empty "probe" commit is a real cost. Use one when you genuinely need to see CI behave; delete the branch after.

Run `shipyard-check --list` for implementation state. Structural accounting does not prove semantic completeness; complex passages must be split/reviewed before adopting their runner.
