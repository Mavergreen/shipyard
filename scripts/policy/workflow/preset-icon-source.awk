# platform: host-agnostic
# spec: tests/policy-preset-icon-source-test.sh -- pair a supported recurring cadence with an unconditionally reachable shared call.
BEGIN {
  FS = "\t"
  day["sun"] = 0; day["mon"] = 1; day["tue"] = 2; day["wed"] = 3
  day["thu"] = 4; day["fri"] = 5; day["sat"] = 6
}
function number(value, limit, names) {
  value = tolower(value)
  if (names && value in day) return day[value]
  if (value !~ /^[0-9][0-9]?$/ || value + 0 > limit) return -1
  return value + 0
}
function clock_field(expression, limit, names, count, entries, i, step, bounds, parts, first, last) {
  count = split(expression, entries, ",")
  if (!count) return 0
  for (i = 1; i <= count; i++) {
    parts = split(entries[i], step, "/")
    if (parts > 2 || (parts == 2 && (step[2] !~ /^[0-9]+$/ || step[2] + 0 < 1))) return 0
    if (step[1] == "*") continue
    parts = split(step[1], bounds, "-")
    first = number(bounds[1], limit, names)
    last = (parts == 1) ? first : number(bounds[2], limit, names)
    if (parts > 2 || first < 0 || last < first) return 0
  }
  return 1
}
$1 == "scalar" && $2 ~ /^[$]\/on\/schedule\/[0-9]+\/cron$/ && $3 == "string" {
  count = split($4, cron, /[ \t]+/)
  if (count == 5 && cron[3] == "*" && cron[4] == "*" &&
      clock_field(cron[1], 59, 0) && clock_field(cron[2], 23, 0) && clock_field(cron[5], 7, 1)) scheduled = 1
}
$1 == "scalar" && $2 ~ /^[$]\/jobs\/[^\/]+\/uses$/ && $3 == "string" && $4 == shared {
  call = $2; sub(/\/uses$/, "", call); calls[call] = 1
}
$2 ~ /^[$]\/jobs\/[^\/]+\/(if|needs|strategy)$/ {
  if ($2 ~ /\/if$/ && $1 == "scalar" && $3 == "boolean" && $4 == "true") next
  condition = $2; sub(/\/(if|needs|strategy)$/, "", condition); gated[condition] = 1
}
$1 == "scalar" && $2 ~ /^[$]\/jobs\/[^\/]+\/with\/conf$/ && $3 == "string" && $4 == conf {
  input = $2; sub(/\/with\/conf$/, "", input); configs[input] = 1
}
END {
  for (call in calls) if (configs[call] && !gated[call]) found = 1
  exit (scheduled && found) ? 0 : 3
}
