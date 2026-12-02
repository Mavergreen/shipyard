name: repackage-on-ingredient-bump

on:
  push:
    branches: [main]
    paths:
      - components/clang22/version
      - components/sdl3/version

permissions: {}

jobs:
  repackage:
    permissions:
      actions: write
    uses: Mavergreen/shipyard/.github/workflows/repackage-on-ingredient-bump.yml@v1
    with:
      own-upstream-paths: UPSTREAM_VERSION

