# platform: host-agnostic
# spec: tests/check-family-conventions-2-test.sh and tests/release-notes-test.sh -- both paths require one explicit nonblank upstream notes reason.
/^No upstream release notes:[ \t]*[^ \t\r]/ { declarations++ }
END { exit declarations != 1 }
