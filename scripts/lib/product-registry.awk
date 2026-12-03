# platform: host-agnostic
# spec: tests/product-names-test.sh and tests/policy-registry-observation-test.sh -- one native row validator preserves legacy errors and emits complete typed measurements.
function problem(rule,message) {print message > "/dev/stderr";bad=1;failed[rule]=1}
      NF != 3 { problem("registry-name-safe", "product-names: not <name> <identifier> <repo>: " $0); malformed=1; next }
      $1 !~ /^[a-z0-9][a-z0-9-]*$/ { problem("registry-name-safe", "product-names: bad short name: " $1) }
      $2 !~ /^dev\.mavergreen\./ { problem("registry-name-safe", "product-names: identifier outside dev.mavergreen.*: " $2) }
      $3 !~ /^[a-z0-9][a-z0-9-]*$/ { problem("registry-name-safe", "product-names: bad repo name: " $3) }
      $1 ~ /^(var|bin|sbin|share|mavergreen|system-replace|base)$/ { problem("registry-name-safe", "product-names: short name reserved by the install layout: " $1) }
      $1 ~ /-cross$/ && index(ret, " " $1 " ") == 0 { problem("registry-cross-rows", "product-names: " $1 ": a product is never named *-cross; one toolchain targets every arch (see the conventions skill, \"The toolchain\")") }
      $2 == "dev.mavergreen.base" { problem("registry-name-safe", "product-names: dev.mavergreen.base is the helper component, not a product: " $1) }
      $3 ~ /-[0-9]+$/ {
        p = $3; sub(/-[0-9]+$/, "", p)
        if ($2 != "dev.mavergreen." p "." $1) { problem("registry-line-identity", "product-names: " $1 " is in the line repo " $3 ", so its identifier is dev.mavergreen." p "." $1 ", not " $2) }
      }
      ($1 in n) { problem("registry-unique", "product-names: duplicate short name: " $1) }
      ($2 in i) { problem("registry-unique", "product-names: duplicate identifier: " $2) }
      { n[$1] = 1; i[$2] = 1 }
      END {
        if(!observe)exit bad
        blocked=(malformed || NR==0)
        print "schema\tshipyard-registry-observations/v1"
        print "identity\texecution-authority\tnone"
        print "identity\trow-count\t" NR+0
        keys[1]="registry-unique";keys[2]="registry-name-safe";keys[3]="registry-line-identity";keys[4]="registry-cross-rows"
        for(k=1;k<=4;k++) {
          verdict=(blocked ? "blocked" : (failed[keys[k]] ? "fail" : "pass"))
          print "result\t" keys[k] "\t" verdict
        }
        print "summary\t" (blocked ? "blocked" : (bad ? "fail" : "pass"))
        print "end\t7"
        exit (blocked ? 2 : (bad ? 1 : 0))
      }
