# platform: host-agnostic
# spec: tests/required-gate-native-test.sh and tests/policy-trusted-producer-test.sh -- only explicit successful or skipped dependency results satisfy the native gate.
function required_gate_passes(kind,type,value) {return kind=="scalar" && type=="string" && value~/^(success|skipped)$/}
