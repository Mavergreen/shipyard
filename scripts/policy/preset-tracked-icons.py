#!/usr/bin/env python3
# platform: host-agnostic
# spec: tests/check-preset-icons-test.sh -- compare fetched and accepted vendor PNG bytes to immutable tracked blobs.
import hashlib
import os
from pathlib import Path
import re
import subprocess
import sys


PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
GIT_READER = Path(__file__).resolve().with_name("git-read.sh")


def git_command(root, *args):
    return ["sh", str(GIT_READER), root, *args]


def read_git(root, *args):
    return subprocess.run(git_command(root, *args), stdout=subprocess.PIPE, check=True).stdout


def png_digest(root, oid):
    with subprocess.Popen(git_command(root, "show", oid), stdout=subprocess.PIPE) as process:
        signature = process.stdout.read(len(PNG_SIGNATURE))
        digest = hashlib.sha256(signature) if signature == PNG_SIGNATURE else None
        for chunk in iter(lambda: process.stdout.read(131072), b""):
            if digest:
                digest.update(chunk)
        if process.wait():
            raise ValueError(f"cannot read tracked blob {oid}")
    return digest.hexdigest() if digest else None


def check(root, fingerprints):
    os.environ["GIT_NO_REPLACE_OBJECTS"] = "1"
    head = read_git(root, "rev-parse", "--verify", "HEAD^{commit}").strip()
    tree = read_git(root, "ls-tree", "-r", "-z", "--full-tree", head.decode("ascii"))
    scanned = set()
    for entry in tree.split(b"\0")[:-1]:
        header, path = entry.split(b"\t", 1)
        mode, kind, oid = header.split()
        if kind != b"blob" or mode not in (b"100644", b"100755") or oid in scanned:
            continue
        scanned.add(oid)
        if png_digest(root, oid.decode("ascii")) in fingerprints:
            print(f"check-preset-icons: tracked file {os.fsdecode(path)!r} contains vendor PNG bytes", file=sys.stderr)
            return 1
    if read_git(root, "rev-parse", "--verify", "HEAD^{commit}").strip() != head:
        raise ValueError("the selected commit changed during tracked artwork inspection")
    return 0


def main():
    if len(sys.argv) < 3:
        return 2
    root = sys.argv[1]
    fingerprints = set(filter(None, sys.argv[2:]))
    if not fingerprints:
        return 0
    if any(not re.fullmatch(r"sha256:[0-9a-f]{64}", value) for value in fingerprints):
        print("check-preset-icons: a measured vendor fingerprint is malformed", file=sys.stderr)
        return 2
    try:
        return check(root, {value.split(":", 1)[1] for value in fingerprints})
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"check-preset-icons: cannot inspect tracked artwork ({error})", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
