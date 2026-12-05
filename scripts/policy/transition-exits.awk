# spec: tests/policy-transition-exit-test.sh -- load exact source-bound decisions and their typed exit operations.
#       Records carry a task ID, scope, accepted SHA-256, trigger, operand, and action.
function result(status, subject, observation, repair) {
    print "result\t" id "\t" status "\t" subject "\t" observation "\t" repair
    count++
}
function digest(value) {
    return length(value) == 64 && value !~ /[^a-f0-9]/
}
function valid_trigger(kind, value) {
    if (kind == "published-release")
        return value ~ /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+@v[0-9][A-Za-z0-9_.-]*$/
    if (kind == "upstream-commit")
        return length(value) == 40 && value !~ /[^a-f0-9]/
    return 0
}
FILENAME == ARGV[1] {
    if ($1 == "subject" && $3 == "file" && $7 == "tracked") current[$2] = $5
    next
}
FILENAME == ARGV[2] {
    if ($3 == "temporary-local") {
        if (NF != 8 || $8 !~ /^[a-z][a-z0-9-]*$/ || !digest($2) || ++use[$8] != 1) {
            result("fail", "compatibility-decisions.tsv", "invalid or repeated temporary decision task", "assign one stable task to each reviewed decision")
        } else {
            needed[$8] = $1
            reviewed[$8] = $2
        }
    }
    next
}
/^[[:space:]]*#/ || NF == 0 { next }
{
    task = $1
    if (NF != 6 || task !~ /^[a-z][a-z0-9-]*$/ || !digest($3) ||
        !valid_trigger($4, $5) || $6 !~ /^(remove-local-patch|restore-shared-pin)$/) {
        result("fail", "transition-exits.tsv", "invalid transition trigger or action", "record a published release or upstream commit and the exact exit operation")
    } else if (++seen[task] != 1) {
        result("fail", "transition-exits.tsv", "duplicate transition task", "keep one plan row per task")
    } else if (!(task in needed) || needed[task] != $2) {
        result("fail", "transition-exits.tsv", "plan task has no matching temporary decision", "remove the orphaned task or restore its exact decision scope")
    } else {
        bound[task] = 1
        planned[task] = $3
    }
}
END {
    for (task in needed) {
        subject = needed[task]
        if (!(task in bound)) {
            result("fail", "transition-exits.tsv", "temporary decision " task " has no exit task", "add its unique source-bound trigger and exit action")
        } else if (id == "transition-plan-current") {
            if (!(subject in current) || planned[task] != current[subject] || planned[task] != reviewed[task])
                result("fail", "transition-exits.tsv", "plan " task " no longer matches the accepted source bytes", "review the changed decision and update its recorded digest")
            else
                result("pass", subject, "the plan matches the current tracked source", "-")
        } else {
            result("pass", "transition-exits.tsv", "temporary decision " task " has a named trigger and exit operation", "-")
        }
    }
    if (!count) result("not-applicable", ".", "no temporary source decision requires an exit plan", "-")
}
