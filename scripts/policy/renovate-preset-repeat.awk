# platform: host-agnostic
# spec: tests/policy-renovate-preset-test.sh -- compare typed values at the same direct preset key.
BEGIN {FS="\t"}

function option(kind, path) {
    if (path !~ /^[$]\/./ || kind !~ /^(map|list|scalar)$/) return ""
    path = substr(path, 3)
    sub(/\/.*/, "", path)
    if (path == "$schema" || path == "description" || path == "extends") return ""
    return path
}

function value() {
    return $1 == "scalar" ? $1 SUBSEP $3 SUBSEP $4 : $1
}

FILENAME == ARGV[1] {
    key = option($1, $2)
    if (key != "") {
        if (!expected[key]++) order[++keys] = key
        preset[$2] = value()
    }
    next
}

$1 == "scalar" && $2 ~ /\/ignoreTests$/ && $3 == "boolean" && $4 == "false" {
    legacy_ignore = 1
}

{
    key = option($1, $2)
    if (key in expected) {
        observed[key]++
        if (!($2 in preset) || preset[$2] != value()) changed[key] = 1
    }
}

END {
    if (legacy_ignore) {
        printf "%s", "ignoreTests"
        separator = ", "
    }
    for (i = 1; i <= keys; i++) {
        key = order[i]
        if (!changed[key] && expected[key] == observed[key] && (key != "ignoreTests" || !legacy_ignore)) {
            printf "%s%s", separator, key
            separator = ", "
        }
    }
    if (separator != "") print ""
    exit separator != "" ? 1 : 0
}
