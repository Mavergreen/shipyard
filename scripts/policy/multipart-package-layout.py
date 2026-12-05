# platform: host-agnostic
# spec: tests/set-install-floor-base-test.sh -- bind installer choices to the actual components and validated manifest origin.
from __future__ import unicode_literals

import os
import sys
from xml.etree.ElementTree import TreeBuilder
from xml.parsers import expat


BASE_ID = "dev.mavergreen.base"


def read_xml(path, root_tag):
    if os.path.islink(path) or not os.path.isfile(path):
        raise ValueError("expected a regular " + os.path.basename(path))
    builder = TreeBuilder()
    parser = expat.ParserCreate(namespace_separator=" ")

    def reject_doctype(*args):
        raise ValueError("package metadata must not declare a DTD")

    parser.StartDoctypeDeclHandler = reject_doctype
    parser.StartElementHandler = builder.start
    parser.EndElementHandler = builder.end
    parser.CharacterDataHandler = builder.data
    with open(path, "rb") as source:
        parser.ParseFile(source)
    document = builder.close()
    if document.tag != root_tag:
        raise ValueError("expected a " + root_tag + " document")
    return document


def component_inventory(expanded):
    components = {}
    for name in sorted(os.listdir(expanded)):
        directory = os.path.join(expanded, name)
        metadata = os.path.join(directory, "PackageInfo")
        if not os.path.lexists(metadata):
            continue
        if os.path.islink(directory):
            raise ValueError("component directory must not be a symbolic link")
        info = read_xml(metadata, "pkg-info")
        identifier = info.get("identifier", "")
        version = info.get("version", "")
        if not identifier or not version or identifier in components:
            raise ValueError("component inventory has a missing or repeated identity")
        components[identifier] = (name, version)
        if identifier.startswith("dev.mavergreen.") and ".part-" in identifier:
            if info.find(".//scripts") is not None or os.path.lexists(os.path.join(directory, "Scripts")):
                raise ValueError("additional part " + identifier + " carries installer scripts")
    return components


def validate_layout(expanded, origins_path):
    distribution = read_xml(os.path.join(expanded, "Distribution"), "installer-gui-script")
    components = component_inventory(expanded)
    parts = [name for name in components if name.startswith("dev.mavergreen.") and ".part-" in name]
    primary_names = {name.rsplit(".part-", 1)[0] for name in parts}
    if len(primary_names) != 1 or BASE_ID in primary_names:
        raise ValueError("multipart package must have one primary product identifier")
    primary = primary_names.pop()
    order = [BASE_ID, primary] + ["%s.part-%d" % (primary, index) for index in range(2, len(parts) + 2)]
    if set(components) != set(order):
        raise ValueError("multipart package must contain the base, primary and contiguous parts from part-2")

    outlines = distribution.findall("choices-outline")
    default = list(outlines[0]) if len(outlines) == 1 else []
    if len(default) != 1 or default[0].tag != "line" or default[0].attrib != {"choice": "default"}:
        raise ValueError("expected the shared multipart installer choices outline")
    lines = list(default[0])
    if [line.get("choice") for line in lines] != order or any(line.tag != "line" or list(line) for line in lines):
        raise ValueError("component choices must order base, product, then numbered parts")

    seen_choices = set()
    for choice in distribution.findall("choice"):
        identifier = choice.get("id")
        expected = [] if identifier == "default" else [identifier]
        references = list(choice)
        if any(choice.get(key, "true") != "true" for key in ("enabled", "selected", "start_enabled", "start_selected")):
            raise ValueError("multipart choices must be selected and enabled")
        if (identifier in seen_choices or [ref.get("id") for ref in references] != expected
                or any(ref.tag != "pkg-ref" or list(ref) or ref.get("active", "true") != "true" for ref in references)):
            raise ValueError("each multipart choice must select its own component once")
        seen_choices.add(identifier)
    if seen_choices != set(order + ["default"]):
        raise ValueError("the installer choices do not match the multipart component set")

    versioned = [(ref.get("id"), ref.get("version"), (ref.text or "").strip())
                 for ref in distribution.findall("pkg-ref") if "version" in ref.attrib]
    expected = [(identifier, components[identifier][1], "#" + components[identifier][0]) for identifier in order]
    if len(versioned) != len(expected) or set(versioned) != set(expected):
        raise ValueError("multipart package references must select the actual component files and versions")

    with open(origins_path, "r") as source:
        origins = [line.rstrip("\n").split("\t") for line in source]
    if (len(origins) != 3 or origins[0] != ["schema", "shipyard-pkg-manifest-origins/v1"]
            or len(origins[1]) != 5 or origins[1][0] != "origin" or origins[1][2] != primary
            or origins[1][4] != "file" or origins[2] != ["end", "1"]):
        raise ValueError("exactly one regular manifest must come from " + primary)


if __name__ == "__main__":
    try:
        if len(sys.argv) != 3:
            sys.exit(2)
        validate_layout(sys.argv[1], sys.argv[2])
    except ValueError as error:
        sys.stderr.write("multipart-package-layout: %s\n" % error)
        sys.exit(1)
    except (IOError, OSError, expat.ExpatError) as error:
        sys.stderr.write("multipart-package-layout: %s\n" % error)
        sys.exit(2)
