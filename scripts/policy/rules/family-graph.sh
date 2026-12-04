#!/bin/sh
# platform: host-agnostic
#   usage: family-graph.sh [--from-dir DIR]
#          Prints the family's ingredient graph: "<consumer> -> <ingredient>" for each repo that declares a
#          registered product of another repo in its "## Declared state", then "DIAMOND <consumer>: <X> via
#          <Y>" where the consumer declares both X and Y and Y reaches X, then "CYCLE a -> b -> ... -> a",
#          each cycle once, starting at its smallest name. Each group is sorted. Nodes are registry repos.
#          Default: reads every registry repo's INGREDIENTS.md at its default branch with read-only
#          `gh api` (needs gh and python3). --from-dir DIR reads DIR/<repo>/INGREDIENTS.md instead.
#          stderr names what could not be read: "SKIP <repo>: <reason>" for a repo with no clone or no
#          INGREDIENTS.md, "UNMAPPED <repo>: <name>" for a declared name the registry does not know.
#          Exit 0 when everything was read; 3 when anything was skipped or unmapped (the graph still
#          prints); 1 when a Declared state is malformed; 2 on a usage error or when gh fails.
# spec: scripts/declared-state.sh; scripts/product-names
set -eu
SELF="$(CDPATH='' cd "$(dirname "$0")/../.." && pwd -P)"
dir=""
case "$#:${1:-}" in
  0:) ;;
  2:--from-dir) dir="$2"; [ -d "$dir" ] || { echo "family-graph: $dir is not a directory" >&2; exit 2; } ;;
  *) echo "usage: family-graph.sh [--from-dir DIR]" >&2; exit 2 ;;
esac
[ -z "$dir" ] || dir="$(cd "$dir" && pwd)"
exec python3 - "$SELF" "$dir" <<'PY'
import os, subprocess, sys, tempfile

self_dir, src = sys.argv[1], sys.argv[2]
registry = subprocess.run(["sh", os.path.join(self_dir, "product-name.sh"), "graph-products"],
                          stdin=subprocess.DEVNULL, capture_output=True, text=True)
if registry.returncode != 0:
    sys.stderr.write(registry.stderr)
    sys.exit(1 if registry.returncode == 1 else 2)
repo_of = dict(line.split("\t") for line in registry.stdout.splitlines())
repos = sorted(set(repo_of.values()))

def fetch(repo, into):
    r = subprocess.run(["gh", "api", "-H", "Accept: application/vnd.github.raw",
                        "repos/Mavergreen/%s/contents/INGREDIENTS.md" % repo],
                       stdin=subprocess.DEVNULL, capture_output=True, text=True)
    if r.returncode == 0:
        with open(os.path.join(into, "INGREDIENTS.md"), "w") as f:
            f.write(r.stdout)
        return True
    if "HTTP 404" in r.stderr:
        return False
    print("family-graph: gh api for %s: %s" % (repo, r.stderr.strip().replace("\n", " ")), file=sys.stderr)
    sys.exit(2)

edges = {}
bad = False
partial = False

def skip(repo, why):
    global partial
    partial = True
    print("SKIP %s: %s" % (repo, why), file=sys.stderr)

with tempfile.TemporaryDirectory() as tmp:
    for repo in repos:
        d = os.path.join(src, repo) if src else os.path.join(tmp, repo)
        if not src:
            os.mkdir(d)
            if not fetch(repo, d):
                skip(repo, "no INGREDIENTS.md (HTTP 404)")
                continue
        elif not os.path.isdir(d):
            skip(repo, "no clone in %s" % src)
            continue
        elif not os.path.isfile(os.path.join(d, "INGREDIENTS.md")):
            skip(repo, "no INGREDIENTS.md")
            continue
        r = subprocess.run(["sh", os.path.join(self_dir, "declared-state.sh"), d],
                           stdin=subprocess.DEVNULL, capture_output=True, text=True)
        if r.returncode != 0:
            print("family-graph: %s: %s" % (repo, r.stderr.strip().replace("\n", " ")), file=sys.stderr)
            bad = True
            continue
        for line in r.stdout.splitlines():
            name = line.split("\t")[0]
            if name == "upstream":
                continue
            if name in repo_of:
                edges.setdefault(repo, set()).add(repo_of[name])
            else:
                partial = True
                print("UNMAPPED %s: %s" % (repo, name), file=sys.stderr)
if bad:
    sys.exit(1)

def reach(a, b):
    seen, todo = set(), [a]
    while todo:
        n = todo.pop()
        for m in edges.get(n, ()):
            if m == b:
                return True
            if m not in seen:
                seen.add(m)
                todo.append(m)
    return False

for c in sorted(edges):
    for x in sorted(edges[c]):
        print("%s -> %s" % (c, x))
diamonds = set()
for c, deps in edges.items():
    for x in deps:
        for y in deps:
            if y != x and y != c and x != c and reach(y, x):
                diamonds.add("DIAMOND %s: %s via %s" % (c, x, y))
for d in sorted(diamonds):
    print(d)

cycles = set()
for start in sorted(set(edges) | {m for v in edges.values() for m in v}):
    stack = [(start, [start])]
    while stack:
        n, path = stack.pop()
        for m in edges.get(n, ()):
            if m == start:
                cycles.add(" -> ".join(path + [start]))
            elif m > start and m not in path:
                stack.append((m, path + [m]))
for c in sorted(cycles):
    print("CYCLE " + c)
sys.exit(3 if partial else 0)
PY
