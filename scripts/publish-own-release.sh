#!/bin/sh
# platform: host-agnostic -- run in CI by publish-release.yml; needs python3, gh (GH_TOKEN) and curl
#   usage: publish-own-release.sh REPO TAG TARGET_SHA NOTES_FILE RUN_ID [FILE...]
#          Publishes TAG on REPO at TARGET_SHA, through a release only this run made, and touches no other.
#          It refuses a published release of TAG (another run won), and a draft of TAG another run made or
#          nobody marked: it names that draft and leaves it alone. A draft this run made in an earlier
#          attempt (a re-run after a partial upload) it deletes first. It then creates a draft whose body is
#          NOTES_FILE plus the line "<!-- Mavergreen-Publish-Run: RUN_ID -->", streams each FILE to that
#          release id with curl -T, checks each asset's name, size and sha256 digest against the file, and
#          checks them again from a fresh read before publishing it (draft=false, which mints the tag).
#          After publishing it fails red unless the release is published at TARGET_SHA, the tag's commit is
#          TARGET_SHA, and it is the only published release carrying TAG. No FILE is a release of the notes
#          alone (publish-release.yml's assets: none), which must then carry no asset. Anything that fails before the
#          publish deletes this run's draft, by id. Exit 0 published; 1 refused or failed; 2 on a usage error.
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "A run publishes only its own release"
#       -- QUEUE 387: action-gh-release found another run's release by tag and re-uploaded over it (longboat
#       20261202.13, 2026-12-10: tagged at a108e7c7, its assets fb6c1cc6's build, both runs green).
# spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "UNVERIFIED: GitHub refuses (422)" -- not yet
#       measured; the post-check fails red if GitHub publishes a second release on the tag or moves it instead.
set -eu
usage() { echo "usage: publish-own-release.sh REPO TAG TARGET_SHA NOTES_FILE RUN_ID [FILE...]" >&2; exit 2; }
[ "$#" -ge 5 ] || usage
case "$3" in *[!0123456789abcdef]*|"") usage ;; esac
[ "${#3}" -eq 40 ] || { echo "publish-own-release: TARGET_SHA must be a full commit SHA, got '$3'" >&2; exit 2; }
[ -r "$4" ] || { echo "publish-own-release: cannot read the notes $4" >&2; exit 2; }
[ -n "${GH_TOKEN:-}" ] || { echo "publish-own-release: GH_TOKEN is unset" >&2; exit 2; }
exec python3 -I - "$@" <<'PY'
import hashlib, json, os, subprocess, sys, tempfile, time, urllib.parse
repo, tag, target, notes, run = sys.argv[1:6]
files = sys.argv[6:]
MARK = "<!-- Mavergreen-Publish-Run: %s -->" % run
work = tempfile.mkdtemp(prefix="publish-own.")
# platform: GitHub's reads can lag its writes (a just-published release listed as a draft, a digest not yet
#           filled in), so a read that decides the outcome is retried before it fails
TRIES = int(os.environ.get("PUBLISH_OWN_TRIES", "5")); PAUSE = float(os.environ.get("PUBLISH_OWN_PAUSE", "6"))

class Fail(Exception): pass
class AlreadyMine(Exception): pass  # this run's own release is already published: only the post-check is left
class Changed(Exception): pass      # this run's draft changed under it: never retried

def say(m): print("publish-own-release: " + m, flush=True)
def err(m): print("::error::" + m, flush=True)

def gh(method, path, body=None):
    cmd = ["gh", "api"]
    if method != "GET": cmd += ["--method", method]
    cmd.append(path)
    if body is not None:
        f = os.path.join(work, "body.json"); json.dump(body, open(f, "w")); cmd += ["--input", f]
    if method == "GET" and "releases?" in path: cmd.append("--paginate")
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode != 0:
        raise Fail("gh api %s %s failed: %s" % (method, path, (p.stderr or p.stdout).strip()))
    return p.stdout

def one(method, path, body=None):
    out = gh(method, path, body)
    return json.loads(out) if out.strip() else None

def releases():
    text, dec, i, out = gh("GET", "repos/%s/releases?per_page=100" % repo), json.JSONDecoder(), 0, []
    while True:
        while i < len(text) and text[i].isspace(): i += 1
        if i >= len(text): return out
        page, i = dec.raw_decode(text, i); out += page

def marker(r):  # the LAST marker line: this script appends its own after the notes, which may quote an old one
    found = None
    for line in (r.get("body") or "").splitlines():
        if line.startswith("<!-- Mavergreen-Publish-Run: ") and line.endswith(" -->"):
            found = line[len("<!-- Mavergreen-Publish-Run: "):-len(" -->")]
    return found

def local(f):
    h = hashlib.sha256()
    with open(f, "rb") as fh:
        for b in iter(lambda: fh.read(1 << 20), b""): h.update(b)
    return os.path.basename(f), os.path.getsize(f), "sha256:" + h.hexdigest()

def settled(read, when):  # read() returns (ok, value, why); retried while GitHub's reads catch up
    why = ""
    for i in range(TRIES):
        try:
            ok, v, why = read()
            if ok: return v
        except Fail as e:
            why = str(e)
        if i + 1 < TRIES: time.sleep(PAUSE)
    raise Fail("%s, after %d reads: %s" % (when, TRIES, why))

def check_assets(assets, want, when):
    got = {a.get("name"): a for a in assets}
    if sorted(got) != sorted(n for n, _, _ in want):
        raise Fail("%s: the draft's assets are %s, not %s" % (when, sorted(got), sorted(n for n, _, _ in want)))
    for n, size, dig in want:
        a = got[n]
        if a.get("size") != size: raise Fail("%s: %s is %s bytes on GitHub, %d here" % (when, n, a.get("size"), size))
        if a.get("digest") != dig: raise Fail("%s: %s's digest on GitHub is %s, here %s" % (when, n, a.get("digest"), dig))

# 1. Claim: nothing of TAG may exist but this run's own drafts.
mine = []; rid = None
try:
    for r in releases():
        if r.get("tag_name") != tag: continue
        if not r.get("draft") and marker(r) == run:
            rid = r["id"]; say("release %s of %s is this run's own and already published (an earlier attempt); checking it" % (rid, tag))
            continue
        if not r.get("draft"):
            err("%s is already published (release %s): another run published it first, so this run refuses to touch it" % (tag, r.get("id")))
            sys.exit(1)
        m = marker(r)
        if m != run:
            err("a draft of %s (release %s) was made by %s, so this run leaves it alone and refuses to publish beside it. "
                "If no run is publishing %s, delete that draft from the releases page and re-run"
                % (tag, r.get("id"), "run " + m if m else "no marked run", tag))
            sys.exit(1)
        mine.append(r["id"])
    for i in ([] if rid is not None else mine):
        gh("DELETE", "repos/%s/releases/%s" % (repo, i)); say("deleted this run's own draft %s from an earlier attempt" % i)
except Fail as e:
    err(str(e)); sys.exit(1)

# 2. A draft of this run's own, its assets streamed to its id and verified.
want = [local(f) for f in files]
body = open(notes).read().rstrip("\n") + "\n\n" + MARK + "\n"
auth = os.path.join(work, "curl.cfg")  # the token in a 0600 file, not in curl's argv where ps shows it
fd = os.open(auth, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
os.write(fd, ('header = "Authorization: Bearer %s"\n' % os.environ["GH_TOKEN"]).encode()); os.close(fd)
try:
    if rid is not None: raise AlreadyMine()
    rel = one("POST", "repos/%s/releases" % repo,
              {"tag_name": tag, "target_commitish": target, "name": tag, "body": body, "draft": True})
    rid = rel["id"]; say("made draft %s of %s" % (rid, tag))
    base = rel["upload_url"].split("{")[0]
    for f, (n, size, dig) in zip(files, want):
        out = os.path.join(work, "asset.json")
        # platform: -T streams the file (--data-binary @file reads it all into memory first, and toolchain pkgs
        #           run to gigabytes); curl sets Content-Length from the file, given here explicitly as well.
        p = subprocess.run(["curl", "-sS", "-X", "POST", "-K", auth,
                            "-H", "Accept: application/vnd.github+json",
                            "-H", "Content-Type: application/octet-stream",
                            "-H", "Content-Length: %d" % size,
                            "-T", f, "-o", out, "-w", "%{http_code}",
                            base + "?name=" + urllib.parse.quote(n)], capture_output=True, text=True)
        if p.returncode != 0 or p.stdout.strip() != "201":
            raise Fail("uploading %s failed (curl exit %d, HTTP %s): %s %s" % (n, p.returncode, p.stdout.strip(),
                       p.stderr.strip(), open(out).read()[:300] if os.path.exists(out) else ""))
        a = json.load(open(out))
        # spec: claude-plugins/mavergreen/skills/mavergreen-conventions/SKILL.md "UNVERIFIED: GitHub refuses (422)" --
        #       whether an upload's answer carries its digest at once is unmeasured, so a missing one waits for the re-read
        check_assets([a if a.get("digest") else dict(a, digest=dig)], [(n, size, dig)], "after uploading %s" % n)
        say("uploaded %s (%d bytes, %s)" % (n, size, a.get("digest") or "digest pending"))
    def draft_ready():
        f = one("GET", "repos/%s/releases/%s" % (repo, rid))
        if not f.get("draft") or marker(f) != run or f.get("tag_name") != tag:
            raise Changed("draft %s changed under this run before publishing: %s" % (rid, {k: f.get(k) for k in ("draft", "tag_name")}))
        if any(not a.get("digest") for a in f.get("assets") or []):
            return False, f, "an asset has no digest yet"
        return True, f, ""
    try:
        fresh = settled(draft_ready, "reading draft %s's digests" % rid)
    except Changed as e:
        raise Fail(str(e))
    check_assets(fresh.get("assets") or [], want, "before publishing")
    try:
        one("PATCH", "repos/%s/releases/%s" % (repo, rid), {"draft": False})
    except Fail as e:
        now = one("GET", "repos/%s/releases/%s" % (repo, rid))
        if now and now.get("draft") is False:
            say("the publish answered an error, but release %s is published; checking it: %s" % (rid, e))
        else:
            raise
except AlreadyMine:
    pass
except Fail as e:
    err(str(e))
    if rid is not None:
        try:
            now = one("GET", "repos/%s/releases/%s" % (repo, rid))
            if now and now.get("draft"):
                gh("DELETE", "repos/%s/releases/%s" % (repo, rid)); say("deleted this run's draft %s; nothing was published" % rid)
            elif now:
                err("release %s is PUBLISHED although this run failed; check it by hand" % rid)
        except Fail as e2:
            err("could not clean up draft %s: %s" % (rid, e2))
    sys.exit(1)

# 3. Post-check: published, at this run's commit, and the tag's only published release.
def post():
    r = one("GET", "repos/%s/releases/%s" % (repo, rid))
    obj = one("GET", "repos/%s/git/ref/tags/%s" % (repo, tag))["object"]
    while obj.get("type") == "tag":
        obj = one("GET", "repos/%s/git/tags/%s" % (repo, obj["sha"]))["object"]
    pubs = [x["id"] for x in releases() if x.get("tag_name") == tag and not x.get("draft")]
    bad = []
    if r.get("draft") is not False: bad.append("release %s is still a draft" % rid)
    if r.get("target_commitish") != target: bad.append("release %s targets %s, not this run's %s" % (rid, r.get("target_commitish"), target))
    if obj.get("sha") != target: bad.append("tag %s is at %s, not this run's %s" % (tag, obj.get("sha"), target))
    if pubs != [rid]: bad.append("%d published releases carry %s (%s), not this run's %s alone" % (len(pubs), tag, pubs, rid))
    try:
        check_assets(r.get("assets") or [], want, "published")
    except Fail as e:
        bad.append(str(e))
    return not bad, None, "; ".join(bad)
try:
    settled(post, "checking published release %s" % rid)
except Fail as e:
    err("%s is published (release %s) but wrong or unreadable: %s. Fix it by hand; a version is never relabeled (QUEUE 387)" % (tag, rid, e))
    sys.exit(1)
say("published %s (release %s) at %s, %d asset(s) verified" % (tag, rid, target, len(want)))
PY
