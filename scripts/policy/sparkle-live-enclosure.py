# platform: host-agnostic
# spec: tests/assert_update_trusted.bats -- select the single real enclosure in the live RSS feed.
from __future__ import unicode_literals

import os
import sys
from xml.parsers import expat


def enclosure_url(feed):
    path = []
    enclosures = []
    channels = []

    def start(name, attributes):
        path.append(name)
        if path == ["rss", "channel"]:
            channels.append(name)
        if name.rsplit(" ", 1)[-1] == "enclosure":
            if path != ["rss", "channel", "item", "enclosure"]:
                raise ValueError("enclosure outside an RSS channel item")
            enclosures.append(attributes.get("url", ""))

    def end(name):
        path.pop()

    def doctype(*args):
        raise ValueError("a live appcast must not declare a DTD")

    parser = expat.ParserCreate(namespace_separator=" ")
    parser.StartElementHandler = start
    parser.EndElementHandler = end
    parser.StartDoctypeDeclHandler = doctype
    parser.ParseFile(feed)
    if len(channels) != 1 or len(enclosures) != 1:
        raise ValueError("appcast must offer one channel and one enclosure")
    url = enclosures[0]
    if not url or any(character.isspace() for character in url):
        raise ValueError("missing or invalid enclosure URL")
    return url


if __name__ == "__main__":
    try:
        with open(sys.argv[1], "rb") as feed:
            url = enclosure_url(feed)
        os.write(1, url.encode("utf-8") + b"\n")
    except (IOError, ValueError, expat.ExpatError):
        sys.exit(1)
