# platform: host-agnostic
# spec: tests/policy-artifact-preset-source-test.sh -- read one literal preset declaration without evaluating the preset.
shipyard_preset_declaration() {
  LC_ALL=C awk -v key="$1" '
    index($0,key "=")==1 {
      n++;v=substr($0,length(key)+2);sub(/\r$/,"",v);sub(/^[ \t]+/,"",v)
      quote=substr(v,1,1)
      if(quote=="\047" || quote=="\"") {
        v=substr(v,2);end=index(v,quote)
        if(!end || substr(v,end+1)!~/^[ \t]*(#.*)?$/)bad=1
        v=substr(v,1,end-1)
      } else {sub(/[ \t]+#.*/,"",v);sub(/[ \t]+$/,"",v);if(v~/[ \t]/)bad=1}
    }
    END{if(bad || n>1)exit 2;print v}
  ' "$2"
}
