# platform: host-agnostic
# spec: tests/artifact-conformance-identity-test.sh -- staging and installed-volume verification collapse paths to the same enclosing bundle.
{
  path=$0
  sub(/^[.]\//,"",path)
  if(index(path,product_prefix)==1 ||
     (exclude_base && index(path,"usr/local/mavergreen/.base/")==1))next
  n=split(path,parts,"/")
  outside=path
  for(i=1;i<=n;i++) {
    if(parts[i]!~/\.(app|kext|prefPane|plugin|bundle|framework|jdk)$/)continue
    outside=parts[1]
    for(j=2;j<=i;j++)outside=outside "/" parts[j]
    break
  }
  print outside
}
