# spec: tests/policy-registry-test.sh -- every nonblank source span is accounted once.
function flush() { if (start) { print section ":" ++counts[section] "\t" start "\t" last; start=0 } }
BEGIN { section="preamble" }
{
  if (fence) {
    last=NR
    if ($0 ~ /^[[:space:]]*```/) { fence=0; flush() }
    next
  }
  if ($0 ~ /^[[:space:]]*```/) { flush(); start=last=NR; fence=1; next }
  if ($0 ~ /^<!-- shipyard-policy retired [a-z0-9-]+:[0-9]+ -->$/) {
    flush(); start=last=NR; flush(); next
  }
  if ($0 ~ /^#+ /) {
    flush(); heading=$0; sub(/^#+ +/, "", heading); heading=tolower(heading)
    gsub(/[^a-z0-9]+/, "-", heading); sub(/^-/, "", heading); sub(/-$/, "", heading)
    section=heading; start=last=NR; flush(); next
  }
  if ($0 ~ /^[[:space:]]*$/) { flush(); next }
  if ($0 ~ /^\|/ || $0 ~ /^[[:space:]]*([-*] |[0-9]+\. )/) flush()
  if (!start) start=NR
  last=NR
  if ($0 ~ /^\|/) flush()
}
END { flush() }
