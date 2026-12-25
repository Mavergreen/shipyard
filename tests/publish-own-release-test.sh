#!/bin/sh
# platform: host-agnostic
# spec: scripts/publish-own-release.sh "QUEUE 387" -- a run publishes only the draft it made, verified, and fails
#       red on any release or tag that is not its own; longboat 20261202.13 is the overwrite this prevents
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
S="$here/../scripts/publish-own-release.sh"
w="$(mktemp -d "${TMPDIR:-/tmp}/publish-own.XXXXXX")"; trap 'rm -rf "$w"' EXIT  # template: 10.9 BSD mktemp requires one
bad=0
fail() { echo "FAIL: $*"; bad=1; }

# spec: scripts/publish-own-release.sh "gh api" -- a fake GitHub: releases, tags and assets kept in $FAKE,
#       answering only the calls the script makes; FAKE_PUBLISH says what a publish on a taken tag does
mkdir -p "$w/bin"
cat > "$w/bin/gh" <<'SH'
#!/bin/sh
exec python3 -I "$FAKE_PY" gh "$@"
SH
cat > "$w/bin/curl" <<'SH'
#!/bin/sh
exec python3 -I "$FAKE_PY" curl "$@"
SH
chmod +x "$w/bin/gh" "$w/bin/curl"
cat > "$w/fake.py" <<'PY'
import hashlib, json, os, re, sys
D = os.environ["FAKE"]
def load(n, d):
    p = os.path.join(D, n)
    return json.load(open(p)) if os.path.exists(p) else d
def save(n, v): json.dump(v, open(os.path.join(D, n), "w"))
def log(s): open(os.path.join(D, "log"), "a").write(s + "\n")
rels, tags = load("releases.json", []), load("tags.json", {})
def find(i): return next((r for r in rels if r["id"] == i), None)
def die(code, msg): sys.stderr.write("gh: %s (HTTP %d)\n" % (msg, code)); sys.exit(1)
tool, args = sys.argv[1], sys.argv[2:]
if tool == "curl":
    f = args[args.index("-T") + 1]; out = args[args.index("-o") + 1]
    url = [a for a in args if a.startswith("https://")][0]
    n = load("uploads", 0) + 1; save("uploads", n)
    log("curl " + url)
    if os.environ.get("FAKE_UPLOAD_FAIL_AT") == str(n):
        open(out, "w").write('{"message":"Server Error"}'); print("500", end=""); sys.exit(0)
    m = re.match(r"https://uploads\.example/repos/[^/]+/[^/]+/releases/(\d+)/assets\?name=(.+)$", url)
    r = find(int(m.group(1))); name = m.group(2)
    if r is None: open(out, "w").write('{"message":"Not Found"}'); print("404", end=""); sys.exit(0)
    data = open(f, "rb").read()
    dig = "sha256:" + hashlib.sha256(data).hexdigest()
    if os.environ.get("FAKE_DIGEST_LATE"): dig = None  # GitHub fills it in later (FAKE_DIGEST_LATE reads later)
    if os.environ.get("FAKE_CORRUPT") == name: dig = "sha256:" + "0" * 64
    a = {"id": 1000 + n, "name": name, "size": len(data), "digest": dig, "state": "uploaded"}
    if os.environ.get("FAKE_DIGEST_LATE"): a["late"] = "sha256:" + hashlib.sha256(data).hexdigest()
    r["assets"].append(a); save("releases.json", rels)
    a = {k: v for k, v in a.items() if k != "late"}
    open(out, "w").write(json.dumps(a)); print("201", end=""); sys.exit(0)
assert args[0] == "api", args
args = args[1:]
method = "GET"
if args and args[0] == "--method": method = args[1]; args = args[2:]
path = args[0]; rest = args[1:]
body = json.load(open(rest[rest.index("--input") + 1])) if "--input" in rest else None
log("%s %s %s" % (method, path, json.dumps(body, sort_keys=True) if body else ""))
if os.environ.get("FAKE_GH_FAIL") == method + " " + path.split("?")[0]: die(502, "Bad Gateway")
m = re.match(r"repos/[^/]+/[^/]+/(.*)$", path); p = m.group(1)
def lag(rs):  # FAKE_LAG=N: the next N reads still show a published release as a draft, and late digests unset
    n = load("lag", int(os.environ.get("FAKE_LAG", "0")))
    late = load("late", int(os.environ.get("FAKE_DIGEST_LATE", "0") or 0))
    out = json.loads(json.dumps(rs))
    if late > 0:
        save("late", late - 1)
    else:
        for r in rels:
            for x in r["assets"]:
                if x.get("late"): x["digest"] = x.pop("late")
        save("releases.json", rels); out = json.loads(json.dumps(rs))
    if n > 0:
        masked = 0
        for r in (out if isinstance(out, list) else [out]):
            if not r.get("draft") and r.get("body", "").endswith("-->\n"): r["draft"] = True; masked = 1
        if masked: save("lag", n - 1)  # a read counts only once there is a publish to lag behind
    return out
if method == "GET" and p.startswith("releases?"):
    v = lag(rels); sys.stdout.write(json.dumps(v[:2]) + json.dumps(v[2:])); sys.exit(0)  # two pages back to back, as --paginate may print them
if method == "POST" and p == "releases":
    i = max([r["id"] for r in rels] + [100]) + 1
    r = {"id": i, "tag_name": body["tag_name"], "target_commitish": body["target_commitish"], "name": body.get("name"),
         "body": body["body"], "draft": body["draft"], "assets": [],
         "upload_url": "https://uploads.example/repos/o/r/releases/%d/assets{?name,label}" % i}
    rels.append(r); save("releases.json", rels); print(json.dumps(r)); sys.exit(0)
m = re.match(r"releases/(\d+)$", p)
if m:
    r = find(int(m.group(1)))
    if r is None: die(404, "Not Found")
    if method == "GET": print(json.dumps(lag(r))); sys.exit(0)
    if method == "DELETE": rels.remove(r); save("releases.json", rels); sys.exit(0)
    if method == "PATCH" and body == {"draft": False}:
        race = os.environ.get("FAKE_RACE")
        if race:  # another run publishes this tag between this run's checks and its publish
            rels.append({"id": 9000, "tag_name": r["tag_name"], "target_commitish": race, "body": "winner", "draft": False,
                         "assets": [{"id": 9001, "name": "w.pkg", "size": 1, "digest": "sha256:" + "1" * 64}]})
            tags[r["tag_name"]] = race
        taken = r["tag_name"] in tags
        mode = os.environ.get("FAKE_PUBLISH", "422")
        if taken and mode == "422": save("releases.json", rels); save("tags.json", tags); die(422, "Validation Failed: tag_name already_exists")
        if taken and mode == "move": tags[r["tag_name"]] = r["target_commitish"]
        if not taken: tags[r["tag_name"]] = os.environ.get("FAKE_TAG_AT") or r["target_commitish"]
        r["draft"] = False
        save("releases.json", rels); save("tags.json", tags); print(json.dumps(r)); sys.exit(0)
m = re.match(r"git/ref/tags/(.+)$", p)
if m and method == "GET":
    t = m.group(1)
    if t not in tags: die(404, "Not Found")
    print(json.dumps({"ref": "refs/tags/" + t, "object": {"type": "commit", "sha": tags[t]}})); sys.exit(0)
die(400, "fake gh: unexpected call %s %s" % (method, path))
PY
export FAKE_PY="$w/fake.py" GH_TOKEN=t
export PUBLISH_OWN_TRIES=3 PUBLISH_OWN_PAUSE=0   # GitHub's read lag is retried; no sleeping in a test
PATH="$w/bin:$PATH"; export PATH

A=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; B=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
mkdir -p "$w/dist"; printf 'pkg bytes\n' > "$w/dist/p.pkg"; printf 'sums\n' > "$w/dist/SHA256SUMS"; printf 'Notes.\n' > "$w/notes.md"
fresh() { rm -rf "$w/state"; mkdir -p "$w/state"; export FAKE="$w/state"; printf '%s' "${1:-[]}" > "$w/state/releases.json"; if [ $# -ge 2 ]; then printf '%s' "$2"; else echo '{}'; fi > "$w/state/tags.json"; unset FAKE_RACE FAKE_PUBLISH FAKE_CORRUPT FAKE_UPLOAD_FAIL_AT FAKE_TAG_AT FAKE_GH_FAIL FAKE_DIGEST_LATE FAKE_LAG || :; }
run() { _rc=0; sh "$S" o/r 1.0 "$A" "$w/notes.md" 555 "$w/dist/p.pkg" "$w/dist/SHA256SUMS" > "$w/out" 2>&1 || _rc=$?; }
q() { python3 -I -c "import json,sys; r=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))" "$w/state/releases.json" "$1"; }

fresh; run
[ "$_rc" = 0 ] || fail "a clean publish exited $_rc: $(cat "$w/out")"
[ "$(q 'len(r)')" = 1 ] || fail "a clean publish leaves one release, got $(q 'len(r)')"
[ "$(q 'r[0]["draft"]')" = False ] || fail "the release must be published"
[ "$(q 'sorted(a["name"] for a in r[0]["assets"])')" = "['SHA256SUMS', 'p.pkg']" ] || fail "both assets attached: $(q 'r[0]["assets"]')"
q 'r[0]["body"]' | grep -qx '<!-- Mavergreen-Publish-Run: 555 -->' || fail "the body must carry the run marker on its own line: $(q 'r[0]["body"]')"
q 'r[0]["body"]' | grep -qx 'Notes.' || fail "the body must carry the notes"
[ "$(q 'r[0]["target_commitish"]')" = "$A" ] || fail "the release targets this run's commit"
grep -q '"draft": true' "$w/state/log" || fail "the release must be made as a draft first"
grep -q "Content-Type: application/octet-stream" "$w/state/log" 2>/dev/null || :

# spec: .github/workflows/publish-release.yml "assets" -- assets: none publishes the notes alone, so no FILE at all
fresh; _rc=0; sh "$S" o/r 1.0 "$A" "$w/notes.md" 555 > "$w/out" 2>&1 || _rc=$?
[ "$_rc" = 0 ] || fail "a notes-only release (no FILE) must publish, exited $_rc: $(cat "$w/out")"
[ "$(q '[(x["draft"], len(x["assets"])) for x in r]')" = "[(False, 0)]" ] || fail "a notes-only release is published with no asset: $(q 'r')"
grep -q '^curl' "$w/state/log" && fail "a notes-only release uploads nothing"

fresh; export FAKE_DIGEST_LATE=2; run
[ "$_rc" = 0 ] || fail "a digest that arrives on a later read must still publish, exited $_rc: $(cat "$w/out")"
[ "$(q 'all(a["digest"].startswith("sha256:") for a in r[0]["assets"])')" = True ] || fail "the digests are checked once they arrive"
fresh; export FAKE_DIGEST_LATE=9; run
[ "$_rc" = 1 ] || fail "a digest that never arrives must fail, exited $_rc"
[ "$(q 'len(r)')" = 0 ] || fail "a digest that never arrives leaves no draft: $(q 'r')"
fresh; export FAKE_LAG=2; run
[ "$_rc" = 0 ] || fail "a published release read back as a draft for a moment must still pass, exited $_rc: $(cat "$w/out")"

# spec: scripts/publish-own-release.sh "AlreadyMine" -- an attempt that finds this run's own release published
#       (an earlier attempt's publish answered an error but applied) checks it and passes, never "another run"
fresh '[{"id":11,"tag_name":"1.0","target_commitish":"'"$A"'","body":"Notes.\n\n<!-- Mavergreen-Publish-Run: 555 -->\n","draft":false,"assets":[]}]' '{"1.0":"'"$A"'"}'
_rc=0; sh "$S" o/r 1.0 "$A" "$w/notes.md" 555 > "$w/out" 2>&1 || _rc=$?
[ "$_rc" = 0 ] || fail "this run's own published release must pass its post-check, exited $_rc: $(cat "$w/out")"
grep -q "another run" "$w/out" && fail "this run's own release must never be called another run's: $(cat "$w/out")"
grep -q '^POST\|^DELETE\|^PATCH' "$w/state/log" && fail "checking its own published release writes nothing: $(cat "$w/state/log")"
fresh '[{"id":12,"tag_name":"1.0","target_commitish":"'"$A"'","body":"<!-- Mavergreen-Publish-Run: 999 -->\n\n<!-- Mavergreen-Publish-Run: 555 -->\n","draft":true,"assets":[]}]'
run
[ "$_rc" = 0 ] || fail "the last marker names the draft's run, exited $_rc: $(cat "$w/out")"

fresh '[{"id":7,"tag_name":"1.0","target_commitish":"'"$B"'","body":"w","draft":false,"assets":[{"id":70,"name":"p.pkg","size":3,"digest":"sha256:x"}]}]' '{"1.0":"'"$B"'"}'
run
[ "$_rc" = 1 ] || fail "a loser must fail red, exited $_rc"
grep -q "already published" "$w/out" || fail "the loser must say the tag is already published: $(cat "$w/out")"
[ "$(q 'len(r)')" = 1 ] && [ "$(q 'r[0]["assets"][0]["digest"]')" = "sha256:x" ] || fail "the loser must touch nothing of the winner's: $(q 'r')"
grep -q '^POST\|^PATCH\|^curl' "$w/state/log" && fail "the loser must not create, patch or upload anything: $(cat "$w/state/log")"

for b in '"notes\n\n<!-- Mavergreen-Publish-Run: 999 -->\n"' '"notes, no marker"'; do
  fresh '[{"id":8,"tag_name":"1.0","target_commitish":"'"$B"'","body":'"$b"',"draft":true,"assets":[]}]'
  run
  [ "$_rc" = 1 ] || fail "another run's draft must be refused, exited $_rc"
  grep -q "draft of 1.0" "$w/out" || fail "the refusal names the draft: $(cat "$w/out")"
  [ "$(q 'len(r)')" = 1 ] && [ "$(q 'r[0]["id"]')" = 8 ] || fail "another run's draft must be left alone: $(q 'r')"
done

fresh '[{"id":9,"tag_name":"1.0","target_commitish":"'"$A"'","body":"Notes.\n\n<!-- Mavergreen-Publish-Run: 555 -->\n","draft":true,"assets":[{"id":90,"name":"p.pkg","size":2,"digest":"sha256:half"}]},{"id":10,"tag_name":"0.9","draft":true,"body":"<!-- Mavergreen-Publish-Run: 555 -->","assets":[]}]'
run
[ "$_rc" = 0 ] || fail "a re-run after a partial upload must publish, exited $_rc: $(cat "$w/out")"
[ "$(q '[x["id"] for x in r if x["tag_name"]=="1.0"]')" != "[9]" ] && [ "$(q 'len([x for x in r if x["tag_name"]=="1.0"])')" = 1 ] || fail "the run's own earlier draft must be replaced: $(q 'r')"
[ "$(q '[x["draft"] for x in r if x["tag_name"]=="1.0"]')" = "[False]" ] || fail "the re-run must publish"
[ "$(q '[a["size"] for x in r if x["tag_name"]=="1.0" for a in x["assets"] if a["name"]=="p.pkg"]')" = "[10]" ] || fail "the published pkg is the whole file, not the partial one"
[ "$(q 'len([x for x in r if x["tag_name"]=="0.9"])')" = 1 ] || fail "another tag's draft is never touched"

fresh; export FAKE_CORRUPT=p.pkg; run
[ "$_rc" = 1 ] || fail "a digest mismatch must fail, exited $_rc"
grep -q "digest" "$w/out" || fail "a digest mismatch says so: $(cat "$w/out")"
[ "$(q 'len(r)')" = 0 ] || fail "a failed upload leaves no draft: $(q 'r')"
fresh; export FAKE_UPLOAD_FAIL_AT=2; run
[ "$_rc" = 1 ] || fail "an upload failure must fail, exited $_rc"
[ "$(q 'len(r)')" = 0 ] || fail "a failed upload leaves no draft: $(q 'r')"

fresh; export FAKE_RACE="$B"; run
[ "$_rc" = 1 ] || fail "losing the publish must fail red, exited $_rc"
[ "$(q '[x["id"] for x in r]')" = "[9000]" ] || fail "the loser deletes its own draft and only it: $(q 'r')"
[ "$(q 'r[0]["assets"][0]["digest"]')" = "sha256:$(printf '1%.0s' $(seq 64))" ] || fail "the winner's assets are untouched"
# spec: scripts/publish-own-release.sh "UNVERIFIED" -- were GitHub to publish a second release on the tag, or move
#       the tag, the post-check is what fails red
for mode in second move; do
  fresh; export FAKE_RACE="$B" FAKE_PUBLISH="$mode"; run
  [ "$_rc" = 1 ] || fail "a second published release on the tag ($mode) must fail red, exited $_rc"
  grep -q "published releases carry 1.0" "$w/out" || fail "($mode) say two releases carry the tag: $(cat "$w/out")"
done
fresh; export FAKE_TAG_AT="$B"; run
[ "$_rc" = 1 ] || fail "a tag minted at another commit must fail red, exited $_rc"
grep -q "not this run's $A" "$w/out" || fail "name the tag's commit and this run's: $(cat "$w/out")"

fresh; export FAKE_GH_FAIL="GET repos/o/r/releases"; run
[ "$_rc" = 1 ] || fail "an unreadable release list must fail, exited $_rc"
[ "$(q 'len(r)')" = 0 ] || fail "nothing is made when the list cannot be read"

fresh
for a in "" "o/r" "o/r 1.0 $A $w/notes.md"; do  # five arguments are the least: no FILE is a notes-only release
  # shellcheck disable=SC2086
  if sh "$S" $a >/dev/null 2>&1; then fail "usage: '$a' must be refused"; fi
done
if sh "$S" o/r 1.0 short "$w/notes.md" 555 "$w/dist/p.pkg" >/dev/null 2>&1; then fail "a target that is not a full SHA must be refused"; fi

[ "$bad" = 0 ] || exit 1
echo "PASS: publish-own-release"
