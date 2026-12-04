# platform: host-agnostic
# spec: tests/policy-renovate-preset-test.sh -- match a typed local copy of the preset value rather than text.
BEGIN {FS="\t"}
$1=="scalar" && $2~/\/ignoreTests$/ && $3=="boolean" && $4=="false" {repeated=1}
END {exit repeated?1:0}
