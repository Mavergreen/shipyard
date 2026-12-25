#!/bin/sh
# platform: host-agnostic
set -eu
cd "$(dirname "$0")/.."
python3 -m json.tool default.json >/dev/null || { echo "invalid JSON in default.json"; exit 1; }
python3 - default.json <<'PY'
import json, re, sys
c = json.load(open(sys.argv[1]))
cms = c.get("customManagers", [])
assert "mavericks-legacysupport" not in json.dumps(c) and "macports-legacy-support" not in json.dumps(c), "no repo pins macports-legacy-support any more; the preset must not track it"
ip = c.get("ignorePaths", [])
assert "**/testdata/**" in ip, "a test fixture's pins are not the repo's: Renovate must not bump them (fleet's drift fixtures failed a release 2026-12-12)"
for d in ["**/node_modules/**", "**/bower_components/**", "**/test/**", "**/tests/**", "**/__tests__/**", "**/__fixtures__/**"]:
    assert d in ip, "ignorePaths replaces Renovate's default list, so it must keep " + d
assert "(?P<" not in json.dumps(cms), "managers must use Renovate (?<name>...) syntax, not Python (?P<name>...)"

rc = [x for x in cms if x.get("managerFilePatterns") == ["/^components/recaulk/version$/"]]
assert len(rc) == 1, "consumers track components/recaulk/version through this one shared manager (contract), never a repo-local one"
rc = rc[0]
assert rc["matchStrings"] == ["^(?<currentValue>\\S+)\\s*$"], "consumers track components/recaulk/version through this one shared manager (contract), never a repo-local one"
assert rc["depNameTemplate"] == "recaulk" and rc["packageNameTemplate"] == "Mavergreen/recaulk", "consumers track components/recaulk/version through this one shared manager (contract), never a repo-local one"
assert rc["datasourceTemplate"] == "github-releases", "consumers track components/recaulk/version through this one shared manager (contract), never a repo-local one"
assert rc["versioningTemplate"] == "regex:^(?<major>\\d{8})\\.(?<minor>\\d+)$", "consumers track components/recaulk/version through this one shared manager (contract), never a repo-local one"
rv = re.sub(r'\(\?<(?![=!])', '(?P<', rc["versioningTemplate"][len("regex:"):])
assert re.match(rv, "20261005.1"), "the recaulk versioning regex must match 20261005.1"
assert not re.match(rv, "1.5.2-mavericks.6"), "the recaulk versioning regex must not match 1.5.2-mavericks.6"
aq = [x for x in cms if x.get("managerFilePatterns") == ["/^components/aquawebkit/version$/"]]
assert len(aq) == 1, "consumers track components/aquawebkit/version through this one shared manager (contract), never a repo-local one"
aq = aq[0]
assert aq["packageNameTemplate"] == "Wowfunhappy/WebKit" and aq["datasourceTemplate"] == "github-releases", "Aqua WebKit is released on GitHub as Wowfunhappy/WebKit"
assert aq["versioningTemplate"] == "loose", "Aqua WebKit tags have up to six numeric parts (9625.2.8.11.9.3); Renovate's regex versioning names five, so it calls that tag invalid and offers nothing"
def aqua_value(text):
    found = [m.group("currentValue") for ms in aq["matchStrings"] for m in re.finditer(re.sub(r'\(\?<(?![=!])', '(?P<', ms), text)]
    return found
sha = "SHA256=" + "b" * 64 + "\n"
for text in ["VERSION=9625.2.8.11.9.3\n" + sha, sha + "VERSION=9625.2.8.11.9.3\n", "# why\nVERSION=9625.2.8.11.9.3\n"]:
    assert aqua_value(text) == ["9625.2.8.11.9.3"], "the aquawebkit manager must read VERSION= on any line, and only it: " + repr(text)
assert aqua_value("OLD_VERSION=1.2\n") == [], "the aquawebkit manager must not read a key that only ends in VERSION"
import fnmatch
gr = [x for x in c.get("packageRules", []) if x.get("groupName") == "Mavergreen ingredients"]
assert len(gr) == 1, "one packageRule must group every Mavergreen update under groupName 'Mavergreen ingredients'"
gr = gr[0]
assert gr["matchPackageNames"] == ["Mavergreen/**", "!Mavergreen/shipyard", "!Mavergreen/mavericks-vm"], "the group rule must match Mavergreen/** minus the shipyard and mavericks-vm workflow actions"
def glob_match(pattern, name):
    return re.match("^" + re.escape(pattern).replace(r"\*\*", ".*").replace(r"\*", "[^/]*") + "$", name) is not None
def grouped(name):
    pats = gr["matchPackageNames"]
    if any(glob_match(p[1:], name) for p in pats if p.startswith("!")):
        return False
    return any(glob_match(p, name) for p in pats if not p.startswith("!"))
assert gr.get("separateMajorMinor") is False, "the group rule must set separateMajorMinor false: every date-versioned bump is a major, and Renovate would split those out of the one grouped PR"
assert grouped("Mavergreen/recaulk"), "the group rule must match Mavergreen/recaulk"
assert grouped("Mavergreen/clang-22"), "the group rule must match Mavergreen/clang-22"
assert not grouped("madler/zlib"), "the group rule must not match madler/zlib"
assert not grouped("Mavergreen/shipyard"), "the shipyard workflow action must not be grouped with ingredients"
assert not grouped("Mavergreen/mavericks-vm"), "the mavericks-vm workflow action must not be grouped with ingredients"
assert "holds the whole" in " ".join(c["description"]), "the exception guidance must say an automerge:false exception holds the whole group"
assert c.get("vulnerabilityAlerts", {}).get("labels") == ["security"], "security updates must carry the security label so they can skip the queue"
gm = [x for x in c.get("packageRules", []) if x.get("matchManagers") == ["gomod"]]
assert len(gm) == 1 and gm[0].get("postUpdateOptions") == ["gomodTidy"], "gomod updates must run go mod tidy: a release build that tidies go.sum itself leaves the tree dirty and fails assert-tree-clean"
print("renovate-preset OK")
PY
