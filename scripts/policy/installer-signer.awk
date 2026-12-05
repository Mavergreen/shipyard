# platform: host-agnostic
# spec: tests/policy-installer-signer-test.sh -- verify exactly the trusted leaf, never a report substring.
function trim(value) {sub(/^[[:space:]]+/,"",value);sub(/[[:space:]]+$/,"",value);return value}
{
 line=trim($0)
 if(line~/^Status: /) {
  status=tolower(substr(line,9));statuses++
 }
 if(line=="Certificate Chain:") {chain=1;chains++;next}
 if(chain && line~/^1[.] /) {leaf=trim(substr(line,4));leaves++}
}
END {
 if(statuses!=1)exit 2
 if(status!~/^signed by (a certificate trusted by (mac os x|macos)|a developer certificate issued by apple for distribution)( and notarized)?[.]?$/)exit 1
 if(chains!=1 || leaves!=1)exit 2
 if(leaf!=ENVIRON["SHIPYARD_EXPECTED_INSTALLER_SIGNER"])exit 1
}
