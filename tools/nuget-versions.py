#!/usr/bin/env python3
"""Print "<package>/<version>" for the given NuGet package names, as referenced by osu!.deps.json.

Lets build.sh pick the linux-arm64 native libraries (and the osu-framework tag) that match
whatever osu! release is being repacked.

usage: nuget-versions.py <osu!.deps.json> <package> [<package> ...]
"""
import json
import sys

libraries = json.load(open(sys.argv[1]))["libraries"]
versions = {}
for key in libraries:
    name, _, version = key.partition("/")
    versions[name.lower()] = (name, version)

missing = []
for wanted in sys.argv[2:]:
    if wanted.lower() in versions:
        name, version = versions[wanted.lower()]
        print(f"{name}/{version}")
    else:
        missing.append(wanted)

if missing:
    sys.exit("not referenced by osu!.deps.json: " + ", ".join(missing))
