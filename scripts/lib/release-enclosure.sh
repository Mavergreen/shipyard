# platform: host-agnostic
# spec: tests/policy-artifact-appcast-xml-test.sh -- an enclosure belongs to the repository release and has one asset name.
shipyard_release_enclosure_url() {
  LC_ALL=C awk -F / -v repo="$1" -v version="$2" -v tag="${3:-}" '
    NF==9 && tolower($1)=="https:" && $2=="" && tolower($3)=="github.com" &&
      tolower($4 "/" $5)==tolower(repo) && $6=="releases" && $7=="download" &&
      (tag!="" ? ("x" $8)==("x" tag) : (("x" $8)==("x" version) || $8=="v" version)) && $9!~/[?#\\]/ && $9!="" &&
      tolower($9)!~/%(2f|5c)/ && tolower($9)!~/^(\.|%2e)(\.|%2e)?$/ {matches++}
    END {exit !(NR==1 && matches==1)}
  '
}
