# platform: host-agnostic
# spec: tests/assert_update_trusted.bats -- select the single real enclosure in the live RSS feed.
from __future__ import unicode_literals

import hashlib
import os
import re
import sys
from xml.parsers import expat


ITEM = ["rss", "channel", "item"]
NAMESPACE = "http://www.andymatuschak.org/xml-namespaces/sparkle "
VERSION = NAMESPACE + "shortVersionString"
FLOOR = NAMESPACE + "minimumSystemVersion"
ITEM_FIELDS = (VERSION, FLOOR, "description")


def read_appcast(feed, permit_missing_enclosure, permit_other_document=False):
    path = []
    root = []
    enclosures = []
    channels = []
    items = []

    def start(name, attributes):
        path.append(name)
        if len(path) == 1:
            root.append(name)
        if permit_other_document and root[0] != "rss":
            return
        if path == ["rss", "channel"]:
            channels.append(name)
        if path == ITEM:
            items.append({})
        if path[:-1] == ITEM and name in ITEM_FIELDS:
            if name in items[-1]:
                raise ValueError("repeated release field")
            items[-1][name] = []
        if path[:-2] == ITEM and path[-2] in ITEM_FIELDS:
            raise ValueError("nested markup in a release field")
        if name.rsplit(" ", 1)[-1] == "enclosure":
            if path != ITEM + ["enclosure"]:
                raise ValueError("enclosure outside an RSS channel item")
            enclosures.append((attributes, items[-1]))

    def character_data(text):
        if path[:-1] == ITEM and path[-1] in ITEM_FIELDS:
            items[-1][path[-1]].append(text)

    def end(name):
        path.pop()

    def doctype(*args):
        raise ValueError("a live appcast must not declare a DTD")

    parser = expat.ParserCreate(namespace_separator=" ")
    parser.StartElementHandler = start
    parser.EndElementHandler = end
    parser.CharacterDataHandler = character_data
    parser.StartDoctypeDeclHandler = doctype
    parser.ParseFile(feed)
    if permit_other_document and root != ["rss"]:
        return None, None
    if len(channels) == 1 and not enclosures and permit_missing_enclosure and len(items) <= 1:
        return {"url": "-"}, items[0] if items else {}
    if len(channels) != 1 or len(enclosures) != 1:
        raise ValueError("appcast must offer one channel and one enclosure")
    enclosure, item = enclosures[0]
    url = enclosure.get("url", "")
    if not url or any(character.isspace() for character in url):
        raise ValueError("missing or invalid enclosure URL")
    return enclosure, item


def artifact_fields(enclosure, item):
    length = enclosure.get("length", "0")
    if not re.match(r"\A[0-9]+\Z", length):
        raise ValueError("invalid enclosure length")
    version = "".join(item.get(VERSION, ())).strip() or "unknown"
    floor = "".join(item.get(FLOOR, ())).strip() or "none"
    if any(character.isspace() for character in version + floor):
        raise ValueError("invalid space in release version or floor")
    digest = "-"
    if "description" in item:
        body = "".join(item["description"])
        normalized = "".join(line + "\n" for line in body.split("\n")
                             if line.strip(" \t\r\v\f") and not re.match(r"<style[ >]", line))
        if normalized:
            digest = hashlib.sha256(normalized.encode("utf-8")).hexdigest()
    return " ".join((enclosure["url"], length, version, floor, digest))


if __name__ == "__main__":
    try:
        args = sys.argv[1:]
        mode = args[0] if len(args) == 2 else ""
        artifact = mode in ("--artifact", "--other-xml-allowed")
        if artifact:
            args = args[1:]
        if len(args) != 1:
            sys.exit(2)
        with open(args[0], "rb") as feed:
            enclosure, item = read_appcast(feed, artifact, mode == "--other-xml-allowed")
        if enclosure is None:
            sys.exit(4)
        result = artifact_fields(enclosure, item) if artifact else enclosure["url"]
        os.write(1, result.encode("utf-8") + b"\n")
    except (IOError, ValueError, expat.ExpatError) as error:
        sys.stderr.write("sparkle-appcast-read: %s\n" % error)
        sys.exit(1)
