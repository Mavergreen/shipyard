# platform: host-agnostic
# spec: tests/policy-renovate-preset-test.sh -- recognize direct canonical metadata in the native JSON model.
BEGIN {FS="\t"}
$1=="map" && $2=="$" {root++}
$1=="scalar" && $2=="$/$schema" && $3=="string" &&
    $4=="https://docs.renovatebot.com/renovate-schema.json" {schema++}
$1=="list" && $2=="$/extends" {extends++}
index($2,"$/extends/")==1 {
    if ($1!="scalar" || $3!="string" || $2!~/^[$]\/extends\/[0-9]+$/) bad=1
    if ($1=="scalar" && $3=="string" && $4=="github>Mavergreen/shipyard") preset++
}
END {exit root!=1 || schema!=1 || extends!=1 || !preset || bad}
