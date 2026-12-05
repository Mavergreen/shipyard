# repository-subject-topics

State: implemented for observed repository topics. The shared policy counts topics beyond the family and kind, emits an advisory when none are present, and preserves valid counts within the GitHub limit. The maintainer supplies and reviews the meaning of subjects.

Contract: Choose descriptive upstream/language/domain subjects rather than a line short name. Two to six is advisory. Preserve published helper semantics: zero subjects passes with warning; other valid counts pass within total20. Semantic selection remains recorded operator judgment, not inferred from topic spelling.

Intended home: `scripts/repo-topics.sh`.

## Source context

These are source contexts for this named contract. Composite units also map to
other contracts; their other clauses are outside this contract. The source ledger
records those bindings. Implementation state above remains authoritative.

### repository-topics:5 (3796–3798)

Binding: Expected2–6 descriptive subjects is advisory; no-subject passes with warning. Adjudication from published repo-topics.sh: one or >6 valid subjects also pass within total20; do not invent stricter failure or certify semantic meaning from syntax.

> - **Expected, two to six subject topics** saying what the software is: the upstream's name, its
>   language, its domain (`openssh` `ssh` `sftp`; `ripgrep` `grep` `rust`). Not a product short name
>   (`go126`). A repo with none passes with a warning.

Run `shipyard-check --list` for migration state. A source binding is not executable proof.
