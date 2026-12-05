# platform: host-agnostic
# spec: tests/policy-drydock-direct-core-test.sh -- exact branch targets must occur in the named linked function bodies.
BEGIN {
  expected["_main" SUBSEP "_me_run"]=1
  expected["_me_run" SUBSEP "_me_statements"]=1
  expected["_me_statements" SUBSEP "_me_apply"]=1
  expected["_me_apply" SUBSEP "_mr_apply_image"]=1
  split("_main _me_run _me_statements _me_apply", functions, " ")
  for (i in functions) function_body[functions[i]]=1
  if (arch!="x86_64" && arch!="arm64") bad=1
}
/^[[:xdigit:]]+ <[_A-Za-z0-9.$]+>:[[:space:]]*$/ {
  current=substr($2,2,length($2)-3)
  if (current in function_body) bodies[current]++
  next
}
$1~/^[[:xdigit:]]+:$/ && $3~/^<[_A-Za-z0-9.$]+>$/ {
  if (arch=="x86_64" && $2!="callq" && $2!="call") next
  if (arch=="arm64" && $2!="bl") next
  target=substr($3,2,length($3)-2)
  key=current SUBSEP target
  if (key in expected) edges[key]++
}
END {
  for (f in function_body) if (bodies[f]!=1) bad=1
  for (edge in expected) if (!edges[edge]) bad=1
  exit bad
}
