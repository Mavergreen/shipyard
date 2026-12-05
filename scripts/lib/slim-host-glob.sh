# platform: host-agnostic
# spec: tests/render-manifest-test.sh -- a declared host glob names a relative file path without recursive components.
slim_host_ok() {
  case "$1" in
    ''|/*|*/|*//*|*'**'*|*'
'*) return 1 ;;
  esac
  case "/$1/" in *"/./"*|*"/../"*) return 1 ;; esac
  case "$1" in *[!*?/]*) return 0 ;; esac
  return 1
}
