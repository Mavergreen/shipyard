# platform: host-agnostic
# spec: tests/release-inventory-test.sh -- a real source-bound port release plan and complete artifact declarations.
# Caller sources policy_fixture.sh first.
release_fixture() {
release_fixture_root=$1
policy_fixture "$release_fixture_root/product"
r=$release_fixture_root/product
printf '# Ingredients\n\n## Versioning\n\n- port\n\n## Declared state\n\n- upstream: UPSTREAM_VERSION\n' > "$r/INGREDIENTS.md"
printf '1.2\n' > "$r/UPSTREAM_VERSION"
printf 'package\tpackage\twidget-{version}.pkg\tx86_64\nprogram\tprogram\twidget-{version}\tx86_64\n' > "$r/release-artifacts.tsv"
git -C "$r" add .
git -C "$r" -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false commit -qm fixture
cat > "$release_fixture_root/context" <<'CONTEXT'
schema	shipyard-release-context/v1
identity	product	widget
identity	repository	Mavergreen/widget
identity	model	deliberate
identity	event	pull_request
identity	ref	refs/pull/1/merge
identity	local-release	false
identity	reconcile	false
identity	package	true
identity	modern-smoke	false
identity	releases-complete	false
end	10
CONTEXT
}
