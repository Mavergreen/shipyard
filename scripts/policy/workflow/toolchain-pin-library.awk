# platform: host-agnostic
# spec: tests/policy-toolchain-pins-test.sh -- a native and cross variant consume the same tracked release pin.
function pin_product_path(product) {
 if(product~/^clang22(-cross)?$/)return "components/clang22/version"
 if(product~/^rust(-cross)?$/)return "components/rust/version"
 if(product=="recaulk")return "components/recaulk/version"
 if(product~/^go[0-9]+(-cross)?$/)return "components/golang/version"
 return ""
}
