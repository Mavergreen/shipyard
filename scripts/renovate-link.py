#!/usr/bin/env python3
# platform: host-agnostic
"""Print where one moved pin's change is described, as "<label><TAB><url>", if a Renovate manager says.

    renovate-link.py <shipyard-root> <pin-path> <KEY or ""> <old or ""> <new>

Run from the repo root. Reads the repo's .github/renovate.json, then each shipyard preset it extends
(github>Mavergreen/shipyard[:name] is <shipyard-root>/<name or default>.json). The first regex
customManager whose managerFilePatterns match the pin path, and whose matchStrings put currentValue
(or, with none, currentDigest) on the KEY's own assignment line (any line for a whole-file pin), owns the pin. It links only for
github-releases or github-release-attachments (the new release) and github-tags (a compare of the
two tags). The tag is the version with extractVersionTemplate's literal text around (?<version>...)
put back (^swift-(?<version>.+)-RELEASE$ tags swift-6.4.1-RELEASE). A template that is anything else
(an optional ^v?, a class, alternation) cannot say which tag exists, so, like a manager on any other
datasource, it owns the pin with no link and prints "owned". Prints nothing when no manager owns it.

CI-only (release notes are generated in CI), hence python3: Renovate's config is JSON holding
JavaScript regexes.
"""
import fnmatch
import json
import os
import re
import sys
from urllib.parse import quote

OWNER_REPO = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+")


def load(path):
    with open(path) as f:
        return json.load(f)


def configs(shipyard, cfg, seen):
    yield cfg
    for ext in cfg.get("extends", []):
        m = re.match(r"^(?:github|local)>Mavergreen/shipyard(?::([A-Za-z0-9_.-]+))?(?:#.*)?$", ext)
        if not m:
            continue
        path = os.path.join(shipyard, (m.group(1) or "default") + ".json")
        if path in seen:
            continue
        if not os.path.isfile(path):
            sys.exit("renovate-link.py: %s extends %s, but %s does not exist" % (".github/renovate.json", ext, path))
        seen.add(path)
        yield from configs(shipyard, load(path), seen)


def js_regex(src, flags=0):
    return re.compile(re.sub(r"\(\?<([A-Za-z_][A-Za-z0-9_]*)>", r"(?P<\1>", src), flags)


def file_matches(patterns, path):
    for p in patterns:
        if len(p) > 1 and p.startswith("/") and p.rfind("/") > 0:
            body = p[1:p.rfind("/")]
            if js_regex(body).search(path):
                return True
        elif fnmatch.fnmatchcase(path, p.replace("**", "*")):
            return True
    return False


def owns(mgr, content, key):
    for src in mgr.get("matchStrings", []):
        for m in js_regex(src).finditer(content):
            group = "currentValue" if m.groupdict().get("currentValue") is not None else "currentDigest"
            if m.groupdict().get(group) is None:
                continue
            if not key:
                return m
            start = content.rfind("\n", 0, m.start(group)) + 1
            end = content.find("\n", start)
            line = content[start:] if end < 0 else content[start:end]
            if re.match(r"^\s*(export\s+)?" + re.escape(key) + "=", line):
                return m
    return None


def render(template, groups):
    return re.sub(r"\{\{\{?\s*([A-Za-z_]+)\s*\}?\}\}", lambda t: groups.get(t.group(1)) or "", template)


def repo_of(mgr, groups):
    for name in ("packageName", "depName"):
        tmpl = mgr.get(name + "Template")
        value = render(tmpl, groups) if tmpl else groups.get(name)
        if not value:
            continue
        value = re.sub(r"^https://github\.com/", "", value)
        value = re.sub(r"\.git$", "", value)
        if OWNER_REPO.fullmatch(value) and value.rsplit("/", 1)[-1] not in (".", ".."):
            return value
    return None


LITERAL = r"((?:[A-Za-z0-9_-]|\\[.\-_/])*)"


def tag_template(mgr):
    """(prefix, suffix) around the version, or None when the template is not plain literal text."""
    tmpl = mgr.get("extractVersionTemplate")
    if tmpl is None:
        return ("", "")
    start = tmpl.find("(?<version>")
    if start < 0 or tmpl.count("(?<version>") != 1:
        return None
    depth, end = 0, None
    for i in range(start, len(tmpl)):
        if tmpl[i] == "\\":
            continue
        if tmpl[i] == "(" and (i == 0 or tmpl[i - 1] != "\\"):
            depth += 1
        elif tmpl[i] == ")" and tmpl[i - 1] != "\\":
            depth -= 1
            if depth == 0:
                end = i
                break
    if end is None:
        return None
    pre = re.fullmatch(r"\^" + LITERAL, tmpl[:start])
    post = re.fullmatch(LITERAL + r"\$", tmpl[end + 1:])
    if not pre or not post:
        return None
    unescape = lambda t: re.sub(r"\\(.)", r"\1", t)
    return (unescape(pre.group(1)), unescape(post.group(1)))


# spec: tests/check-ingredient-pins-test.sh -- captures must select the actual literal assignment values.
PIN_LINE = re.compile(
    r"^[ \t]*(?:export[ \t]+)?(?P<key>REPO|REF|DIGEST)="
    r"(?P<quote>[\"']?)(?P<value>[A-Za-z0-9._:/@%+=-]+)(?P=quote)"
    r"(?:[ \t]+#[^\n]*)?[ \t]*$", re.MULTILINE | re.ASCII
)
PIN_DECLARATION = re.compile(r"^[ \t]*(?:export[ \t]+)?(?:REPO|REF|DIGEST)=", re.MULTILINE)
UNSUPPORTED_RE2 = re.compile(r"\(\?(?:[=!]|<[=!]|P[=<]|\()|\\[1-9]")


def clone_source(url):
    return url[:-4] if url.endswith(".git") else url


def git_ref_regex(src, flags=0):
    if UNSUPPORTED_RE2.search(src):
        raise ValueError("git-refs requires a compatible RE2 expression")
    return js_regex(src, re.ASCII | flags)


def git_ref_path_matches(patterns, path):
    if patterns == ["*"]:
        return True
    positives, negatives = [], []
    for entry in patterns:
        negative = entry.startswith("!")
        pattern = entry[1:] if negative else entry
        if pattern.startswith("/") and (pattern.endswith("/") or pattern.endswith("/i")):
            end = pattern.rfind("/")
            flags = re.IGNORECASE if pattern.endswith("/i") else 0
            matched = bool(git_ref_regex(pattern[1:end], flags).search(path))
        else:
            if not re.fullmatch(r"[A-Za-z0-9_./*?-]+", pattern) or "**" in pattern:
                raise ValueError("git-refs managerFilePatterns require a supported path pattern")
            parts, pieces = pattern.lower().split("/"), path.lower().split("/")
            matched = len(parts) == len(pieces) and all(
                fnmatch.fnmatchcase(piece, part) for piece, part in zip(pieces, parts)
            )
        (negatives if negative else positives).append(matched)
    return bool(patterns) and not any(negatives) and (not positives or any(positives))


def git_ref_matches(mgr, path, text, addresses, upstream):
    if (mgr.get("customType") != "regex" or mgr.get("datasourceTemplate") != "git-refs"
            or not git_ref_path_matches(mgr.get("managerFilePatterns", []), path)):
        return []
    if (mgr.get("enabled") is False or mgr.get("matchStringsStrategy", "any") != "any"
            or any(name in mgr for name in ("autoReplaceStringTemplate", "currentValueTemplate", "currentDigestTemplate"))):
        return [False]
    matches = []
    for src in mgr.get("matchStrings", []):
        for match in git_ref_regex(src).finditer(text):
            groups = match.groupdict()
            if not groups.get("currentValue") and not groups.get("currentDigest"):
                continue
            source = render(mgr["packageNameTemplate"], groups) if mgr.get("packageNameTemplate") else groups.get("packageName")
            if not source:
                source = render(mgr["depNameTemplate"], groups) if mgr.get("depNameTemplate") else groups.get("depName")
            matches.append(
                bool(groups.get("currentValue") and groups.get("currentDigest") and source)
                and clone_source(source) == upstream
                and match.span("currentValue") == addresses["REF"]
                and match.span("currentDigest") == addresses["DIGEST"]
            )
    return matches


def verify_git_ref(shipyard, path):
    def reject(reason):
        print(f"check-ingredient-pins: {path}: {reason}", file=sys.stderr)
        return 1

    with open(path, encoding="utf-8") as pin_file:
        text = pin_file.read()
    pairs = list(PIN_LINE.finditer(text))
    if (len(pairs) != 3 or len(PIN_DECLARATION.findall(text)) != 3
            or {m["key"] for m in pairs} != {"REPO", "REF", "DIGEST"}):
        return reject("expected one literal REPO, REF and DIGEST assignment")
    fields = {m["key"]: m["value"] for m in pairs}
    addresses = {m["key"]: m.span("value") for m in pairs}
    if not re.fullmatch(r"[0-9a-f]{40}", fields["DIGEST"]):
        return reject("expected a full lowercase SHA-1 commit digest")
    upstream = clone_source(fields["REPO"])
    if not re.fullmatch(r"https?://[A-Za-z0-9.-]+(?::[0-9]+)?/[A-Za-z0-9._/+-]+", upstream):
        return reject("expected a literal Git repository URL")
    matches = []
    for cfg in configs(shipyard, load(".github/renovate.json"), set()):
        for mgr in cfg.get("customManagers", []):
            matches.extend(git_ref_matches(mgr, path, text, addresses, upstream))
    if matches != [True]:
        return reject("expected one git-refs manager to capture this path's exact source REF and DIGEST together")
    return 0


def main(argv):
    if len(argv) == 4 and argv[1] == "--verify-git-ref":
        try:
            return verify_git_ref(argv[2], argv[3])
        except (OSError, KeyError, ValueError, TypeError, AttributeError, re.error) as error:
            print(f"check-ingredient-pins: cannot read Git pin manager declarations: {error}", file=sys.stderr)
            return 2
    if len(argv) != 6:
        sys.stderr.write("usage: renovate-link.py <shipyard-root> <pin-path> <KEY or \"\"> <old or \"\"> <new>\n")
        return 2
    shipyard, path, key, old, new = argv[1:]
    repo_cfg = ".github/renovate.json"
    if not os.path.isfile(repo_cfg) or not os.path.isfile(path):
        return 0
    with open(path) as f:
        content = f.read()
    for cfg in configs(shipyard, load(repo_cfg), set()):
        for mgr in cfg.get("customManagers", []):
            if mgr.get("customType") != "regex":
                continue
            if not file_matches(mgr.get("managerFilePatterns", mgr.get("fileMatch", [])), path):
                continue
            m = owns(mgr, content, key)
            if not m:
                continue
            groups = {k: v for k, v in m.groupdict().items() if v}
            datasource = mgr.get("datasourceTemplate") or groups.get("datasource")
            repo = repo_of(mgr, groups)
            if datasource not in ("github-releases", "github-release-attachments", "github-tags") or not repo:
                print("owned")
                return 0
            tt = tag_template(mgr)
            if tt is None:
                print("owned")
                return 0
            pre, post = tt
            base = "https://github.com/" + repo
            if datasource == "github-tags" and old:
                print("changes\t%s/compare/%s...%s" % (base, quote(pre + old + post, safe=""), quote(pre + new + post, safe="")))
            else:
                print("release notes\t%s/releases/tag/%s" % (base, quote(pre + new + post, safe="")))
            return 0
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
