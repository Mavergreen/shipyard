# platform: host-agnostic
# spec: tests/policy-snapshot-test.sh -- isolated real repositories for policy behavior.
policy_fixture() {
  mkdir -p "$1"
  git -C "$1" init -q
  printf '.superpowers/\n.idea/\nignored-work/\n/VERSION\n' > "$1/.gitignore"
  printf 'ingredients\n' > "$1/INGREDIENTS.md"
  git -C "$1" add .gitignore INGREDIENTS.md
}
