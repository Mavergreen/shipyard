# spec: tests/policy-transition-exit-test.sh -- load exact source-bound decisions and their typed exit operations.
#       The plan names a task, reviewed source, trigger and exit operation.
function result(status, subject, observation, repair) {
    print "result\t" id "\t" status "\t" subject "\t" observation "\t" repair
    count++
}
function digest(value) {
    return length(value) == 64 && value !~ /[^a-f0-9]/
}
function source_path(value) {
    return value != "" && !index(value, "\\") && value !~ /(^\/|\/$|\/\/|(^|\/)\.\.?(\/|$)|[\001-\037\177%])/
}
function record_task(task, subject, hash, location) {
    if (task !~ /^[a-z][a-z0-9-]*$/ || !digest(hash) || task in needed) {
        result("fail", location, "invalid or repeated temporary decision task", "assign one stable task to each reviewed decision")
        return 0
    }
    needed[task] = subject
    reviewed[task] = hash
    return 1
}
function valid_trigger(kind, value) {
    if (kind == "published-release")
        return value ~ /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+@v[0-9][A-Za-z0-9_.-]*$/
    if (kind == "upstream-commit")
        return length(value) == 40 && value !~ /[^a-f0-9]/
    return 0
}
function valid_plan(task, kind, value, action) {
    if (task in generic)
        return kind == "tracked-path" && source_path(value) && action == "adopt-shared-implementation"
    return valid_trigger(kind, value) && action ~ /^(remove-local-patch|restore-shared-pin)$/
}
FILENAME == ARGV[1] {
    if ($1 == "subject" && $3 == "file" && $7 == "tracked") current[$2] = $5
    next
}
FILENAME == ARGV[2] {
    if ($3 == "temporary-local") {
        if (NF != 8)
            result("fail", "compatibility-decisions.tsv", "invalid or repeated temporary decision task", "assign one stable task to each reviewed decision")
        else
            record_task($8, $1, $2, "compatibility-decisions.tsv")
    }
    next
}
FILENAME == ARGV[3] {
    if ($0 ~ /^[[:space:]]*#/ || NF == 0) next
    if (NF != 3 || !source_path($2))
        result("fail", "transition-decisions.tsv", "invalid reviewed transition decision", "record task ID, tracked source path and reviewed digest")
    else if (record_task($1, $2, $3, "transition-decisions.tsv")) generic[$1] = 1
    next
}
/^[[:space:]]*#/ || NF == 0 { next }
{
    task = $1
    if (NF != 6 || task !~ /^[a-z][a-z0-9-]*$/ || !digest($3) || !valid_plan(task, $4, $5, $6)) {
        result("fail", "transition-exits.tsv", "invalid transition trigger or action", "record the supported trigger and exact exit operation for the decision")
    } else if (++seen[task] != 1) {
        result("fail", "transition-exits.tsv", "duplicate transition task", "keep one plan row per task")
    } else if (!(task in needed) || needed[task] != $2) {
        result("fail", "transition-exits.tsv", "plan task has no matching temporary decision", "remove the orphaned task or restore its exact decision scope")
    } else {
        bound[task] = 1
        planned[task] = $3
        if (task in generic) due_path[task] = $5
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
            else if ((task in due_path) && (due_path[task] in current))
                result("fail", "transition-exits.tsv", "transition trigger is present in tracked source for " task, "review the shared implementation and finish the recorded exit operation")
            else
                result("pass", subject, "the plan matches the current tracked source", "-")
        } else {
            result("pass", "transition-exits.tsv", "temporary decision " task " has a named trigger and exit operation", "-")
        }
    }
    if (!count) result("not-applicable", ".", "no temporary source decision requires an exit plan", "-")
}
