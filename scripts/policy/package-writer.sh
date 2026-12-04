# platform: host-agnostic
# spec: tests/set-install-floor-base-test.sh -- a package and every nested writer use one resolved epoch and the pinned packager.
resolve_package_writer() {
  EPOCH="$(sh "$1/source-date-epoch.sh")" || return $?
  STEVEDORE="$(sh "$1/fetch_stevedore.sh")" || return $?
  SOURCE_DATE_EPOCH="$EPOCH"
  export SOURCE_DATE_EPOCH STEVEDORE
}
