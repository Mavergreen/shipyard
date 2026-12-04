# platform: host-agnostic
# spec: tests/self-upstream-version-test.sh, tests/check-release-version-test.sh -- code and metadata changes in a shared pin file remain own code.
function assignment(line, value, quote) {
    sub(/\r$/, "", line)
    if (line !~ /^[ \t]*(export[ \t]+)?[A-Z][A-Z0-9_]*=/)
        return 0
    value = line
    sub(/^[^=]*=/, "", value)
    sub(/[ \t]+$/, "", value)
    if (value ~ /^[A-Za-z0-9_.:\/@%+,=-]+$/)
        return 1
    quote = substr(value, 1, 1)
    if ((quote != "'" && quote != "\"") || substr(value, length(value), 1) != quote)
        return 0
    value = substr(value, 2, length(value) - 2)
    if (value !~ /[^ \t]/ || index(value, quote) != 0)
        return 0
    return quote == "'" || value !~ /[$`\\]/
}
/^diff --git / { hunk = 0; if (++files > 1) invalid = 1; next }
/^@@ / { hunk = 1; next }
!hunk && /^(old mode |new mode )/ { invalid = 1 }
!hunk && /^(new|deleted) file mode / && $NF != "100644" { invalid = 1 }
hunk && /^[-+]/ {
    changed = 1
    if (!assignment(substr($0, 2)))
        invalid = 1
}
END { exit (files != 1 || !changed || invalid) }
