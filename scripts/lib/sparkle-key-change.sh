# platform: host-agnostic
# spec: tests/assert_update_trusted.bats and tests/sign_and_appcast_trust.bats -- a deliberate hard switch needs a public reason.
shipyard_key_change_reason_valid() {
  case "$1:$2" in
    no:) return 0;;
    yes:*) ;;
    *) return 1;;
  esac
  printf '%s\n' "$2" | LC_ALL=C awk '
    NR == 1 && /[^[:space:]]/ && $0 !~ /[\001-\037\177]/ { valid = 1 }
    END { exit !(NR == 1 && valid) }
  '
}
