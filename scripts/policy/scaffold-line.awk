# platform: host-agnostic
# spec: tests/shipyard-scaffold-test.sh -- one upstream pin supplies the line id and its next Renovate bound.
function increment_decimal(digits,   i,digit) {
    for (i = length(digits); i > 0; i--) {
        digit = substr(digits, i, 1) + 0
        if (digit < 9)
            return substr(digits, 1, i - 1) (digit + 1) substr(digits, i + 1)
        digits = substr(digits, 1, i - 1) "0" substr(digits, i + 1)
    }
    return "1" digits
}
function derive_line(version, basis, result,   number,parts,major,minor) {
    if (basis != "major" && basis != "minor")
        return 0
    if (version !~ /^(0|[1-9][0-9]*)[.](0|[1-9][0-9]*)([.](0|[1-9][0-9]*))?([-+][A-Za-z0-9.+-]+)?$/)
        return 0
    number = version
    sub(/[-+].*$/, "", number)
    split(number, parts, ".")
    major = parts[1]; minor = parts[2]
    result["line"] = (basis == "minor" ? major minor : major)
    result["cap"] = (basis == "minor" ? "<" major "." increment_decimal(minor) : "<" increment_decimal(major))
    return 1
}
check_basis != "" { current_version = $0 }
END {
    if (check_basis != "") {
        if (NR != 1 || !derive_line(current_version, check_basis, current_line))
            exit 2
        print current_line["line"] "\t" current_line["cap"]
    }
}
