# platform: host-agnostic
# spec: tests/check-family-conventions-2-test.sh -- only a direct generator in a workflow shell step establishes its output.
BEGIN { FS = "\t" }
function decode(text) {
    gsub(/%09/, "\t", text); gsub(/%0A/, "\n", text); gsub(/%0D/, "\r", text); gsub(/%25/, "%", text)
    return text
}
function disabled(condition) {
    return condition ~ /^[ \t]*(false|[$][{][{][ \t]*false[ \t]*[}][}])[ \t]*$/
}
function generator(command) {
    return command == "$SHIPYARD_SCRIPTS/release-notes.sh" ||
        command == "${SHIPYARD_SCRIPTS}/release-notes.sh" ||
        command == ".shipyard/scripts/release-notes.sh" ||
        command == "./.shipyard/scripts/release-notes.sh" ||
        command == "scripts/release-notes.sh" || command == "./scripts/release-notes.sh"
}
function inspect_line(line,    words, literal_dollar, word, n, i, c, quote, has_word, head, out, output_count, after_operator, started_quoted, escaped_variable, out_literal_dollar) {
    quote = line_quote
    started_quoted = quote != ""
    for (i = 1; i <= length(line); i++) {
        c = substr(line, i, 1)
        if (c == "\\" && quote != "'") {
            c = substr(line, ++i, 1)
            if (c == "$") escaped_variable = 1
            word = word c; has_word = 1
        } else if (quote != "") {
            if (c == quote) quote = ""
            else {
                if (quote == "'" && c == "$") escaped_variable = 1
                word = word c
            }
        } else if (c == "\"" || c == "'") {
            quote = c; has_word = 1
        } else if (c == "#" && !has_word) {
            break
        } else if (c ~ /[ \t;|&<>]/) {
            if (has_word && !after_operator) {
                words[++n] = word
                literal_dollar[n] = escaped_variable
            }
            word = ""; has_word = 0; escaped_variable = 0
            if (c !~ /[ \t]/) after_operator = 1
        } else {
            word = word c; has_word = 1
        }
    }
    if (has_word && !after_operator) {
        words[++n] = word
        literal_dollar[n] = escaped_variable
    }
    line_quote = quote
    if (started_quoted || quote != "") { if (transfer_mode) transfer_unknown = 1; return }
    head = (words[1] == "sh" || words[1] == "bash" || words[1] == "/bin/sh" || words[1] == "/bin/bash") ? 2 : 1
    if (literal_dollar[head] || !generator(words[head])) {
        if (transfer_mode && n) {
            sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line)
            if (line ~ /^set[ \t]+-e(u)?$/) transfer_errexit = 1
            else if (line !~ /^[A-Za-z_][A-Za-z_0-9]*='[$][{][{][ \t]*steps\.[A-Za-z0-9_-]+\.outputs\.[A-Za-z0-9_-]+[ \t]*[}][}]'$/ &&
                     !(transfer_errexit && transfer_count && words[3] == transfer_out &&
                       line ~ /^\[[ \t]+-s[ \t]+[A-Za-z0-9_.\/-]+[ \t]+\][ \t]+\|\|[ \t]+\{[ \t]+echo[ \t]+"[^"`$]*";[ \t]+exit[ \t]+1;[ \t]+\}$/))
                transfer_unknown = 1
        }
        return
    }
    for (i = head + 1; i <= n; i++) {
        if (words[i] == "--out") {
            out = words[++i]
            out_literal_dollar = literal_dollar[i]
            output_count++
        } else if (index(words[i], "--out=") == 1) {
            out = substr(words[i], 7)
            out_literal_dollar = literal_dollar[i]
            output_count++
        }
    }
    if (output_count != 1 || out == "" || out ~ /^--/)
        return
    print "call\t" step
    if (out ~ /^[A-Za-z0-9_.\/-]+[.]md$/)
        print "out\t" out
    if (transfer_mode) {
        transfer_count++
        if (!out_literal_dollar && out ~ /^[$]\{RUNNER_TEMP\}\/[A-Za-z0-9_.\/-]+[.]md$/)
            sub(/^[$]\{RUNNER_TEMP\}/, "$RUNNER_TEMP", out)
        transfer_out = out
        if (after_operator || out_literal_dollar ||
            out !~ /^([$]RUNNER_TEMP\/)?[A-Za-z0-9_.\/-]+[.]md$/)
            transfer_unknown = 1
    }
}
selected_shell_sites && FILENAME == ARGV[1] { shell_sites[$0] = 1; next }
$1 == "scalar" && $3 == "string" {
    if ($2 ~ /^[$]\/jobs\/[^\/]+\/steps\/[0-9]+\/run$/) {
        step = $2; sub(/\/run$/, "", step)
        if (selected_shell_sites && !(step in shell_sites)) next
        run_order[++count] = step
        commands[step] = decode($4)
    } else if ($2 ~ /^[$]\/jobs\/[^\/]+\/(steps\/[0-9]+\/)?if$/)
        conditions[$2] = decode($4)
}
$1 == "scalar" && $3 == "boolean" && $2 ~ /\/if$/ { conditions[$2] = $4 }
END {
    for (n = 1; n <= count; n++) {
        step = run_order[n]; job = step; sub(/\/steps\/[0-9]+$/, "", job)
        if (disabled(conditions[step "/if"]) || disabled(conditions[job "/if"]))
            continue
        # spec: tests/check-family-conventions-2-test.sh -- text inside a here-document is not a shell command witness.
        if (commands[step] ~ /<</)
            continue
        lines = split(commands[step], shell_lines, "\n")
        pending = ""; line_quote = ""
        transfer_count = transfer_unknown = transfer_errexit = 0
        transfer_out = ""
        for (i = 1; i <= lines; i++) {
            line = shell_lines[i]
            if (pending != "") sub(/^[ \t]+/, "", line)
            if (line ~ /\\$/) {
                sub(/\\$/, "", line)
                pending = pending line " "
            } else {
                inspect_line(pending line)
                pending = ""
            }
        }
        if (transfer_count && (transfer_unknown || pending != "" || transfer_count != 1))
            print "unbound-generator\t" step
        else if (transfer_count)
            print "generator\t" step "\t" transfer_out
    }
}
