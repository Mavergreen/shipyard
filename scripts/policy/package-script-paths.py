# platform: host-agnostic
# spec: tests/kext-facts-test.sh -- read the actual pre/postinstall paths chosen by PackageInfo.
from __future__ import unicode_literals

import os
import sys
from xml.parsers import expat


def installer_scripts(package_info):
    path = []
    scripts = {}
    phases = ("preinstall", "postinstall")

    def start(name, attributes):
        if not path and name != "pkg-info":
            raise ValueError("expected a pkg-info document")
        path.append(name)
        if path == ["pkg-info", "scripts", name] and name in phases:
            relative = attributes.get("file", "")
            if relative.startswith("./"):
                relative = relative[2:]
            if (name in scripts or any(part in ("", ".", "..") for part in relative.split("/"))
                    or any(character in relative for character in "\t\r\n")):
                raise ValueError("ambiguous or invalid installer script path")
            scripts[name] = relative

    def end(name):
        path.pop()

    def doctype(*args):
        raise ValueError("PackageInfo must not declare a DTD")

    parser = expat.ParserCreate(namespace_separator=" ")
    parser.StartElementHandler = start
    parser.EndElementHandler = end
    parser.StartDoctypeDeclHandler = doctype
    parser.ParseFile(package_info)
    return [(phase, scripts[phase]) for phase in phases if phase in scripts]


if __name__ == "__main__":
    try:
        with open(sys.argv[1], "rb") as package_info:
            scripts = installer_scripts(package_info)
        for phase, script in scripts:
            os.write(1, ("%s\t%s\n" % (phase, script)).encode("utf-8"))
    except (IOError, ValueError, expat.ExpatError) as error:
        sys.stderr.write("package-script-paths: %s\n" % error)
        sys.exit(1)
