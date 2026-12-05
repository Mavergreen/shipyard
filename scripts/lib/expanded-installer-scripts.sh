# platform: host-agnostic
# spec: tests/kext-facts-test.sh and tests/policy-pkg-volume-test.sh -- read only regular scripts within the physical expanded Scripts directory.
shipyard_expanded_scripts_directory() (
  directory=$1/Scripts
  [ -d "$directory" ] && [ ! -L "$directory" ] || exit 1
  CDPATH='' cd -P "$directory" && pwd -P
)

shipyard_expanded_script() (
  directory=$1;relative=$2
  case "/$relative/" in *//*|*/./*|*/../*) exit 1;; esac
  path=$directory/$relative
  [ -f "$path" ] && [ ! -L "$path" ] || exit 1
  parent=$(CDPATH='' cd -P "$(dirname "$path")" && pwd -P) || exit 1
  case "$parent/" in "$directory/"*) ;; *) exit 1;; esac
  printf '%s/%s\n' "$parent" "${relative##*/}"
)
