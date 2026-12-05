# platform: host-agnostic
# spec: tests/policy-maintainer-capture-test.sh -- recognize only an installed Shipyard receipt for the root volume and exact released version.
$1=="package-id:" {if(NF!=2 || $2!=identifier || identifiers++)bad=1}
$1=="version:" {if(NF!=2 || $2!=version || versions++)bad=1}
$1=="volume:" {if(NF!=2 || $2!="/" || volumes++)bad=1}
END {exit bad || identifiers!=1 || versions!=1 || volumes!=1}
