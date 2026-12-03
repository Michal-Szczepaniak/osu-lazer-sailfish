#!/usr/bin/env python3
"""Turn the self-contained linux-x64 osu!lazer app directory into a framework-dependent one.

The official Linux build bundles the x64 .NET runtime ("runtimepack.*" in osu!.deps.json).
This deletes those runtime files, rewrites osu!.deps.json to a RID-less target and points
osu!.runtimeconfig.json at a shared Microsoft.NETCore.App, so the managed DLLs run on the
linux-arm64 runtime in ../dotnet.

usage: make-framework-dependent.py <app dir> <runtime version, e.g. 10.0.15>
"""
import json
import os
import sys

app, runtime_version = sys.argv[1], sys.argv[2]
os.chdir(app)

deps = json.load(open("osu!.deps.json"))
(target_key,) = [k for k in deps["targets"] if k.endswith("/linux-x64")]
tfm = target_key.split("/")[0]  # ".NETCoreApp,Version=v10.0"
target = deps["targets"][target_key]

(runtimepack,) = [k for k in target if k.startswith("runtimepack.")]
files = list(target[runtimepack].get("runtime", {})) + list(target[runtimepack].get("native", {}))
removed = 0
for f in files:
    if os.path.exists(f):
        os.remove(f)
        removed += 1

del target[runtimepack]
deps["libraries"].pop(runtimepack, None)
deps["targets"] = {tfm: target}
deps["runtimeTarget"] = {"name": tfm, "signature": ""}
json.dump(deps, open("osu!.deps.json", "w"), indent=1)

rc = json.load(open("osu!.runtimeconfig.json"))
opts = rc["runtimeOptions"]
opts.pop("includedFrameworks", None)
opts["framework"] = {"name": "Microsoft.NETCore.App", "version": runtime_version}
# Sentry's native crash handler is x64-only
opts.setdefault("configProperties", {})["Sentry.Native.IsEnabled"] = False
json.dump(rc, open("osu!.runtimeconfig.json", "w"), indent=1)

print(f"removed {removed} bundled x64 runtime files, now framework-dependent on {runtime_version}")
