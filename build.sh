#!/bin/sh
# Repack an official osu!lazer Linux release as a native aarch64 Sailfish OS package.
#
#   ./build.sh            -> dist/osu-lazer-sfos/ + dist/osu-lazer-sfos-<ver>-aarch64.tar.xz
#   ./build.sh rpm        -> also dist/osu-lazer-<ver>-<rel>.aarch64.rpm (needs rpmbuild)
#
# Runs on any Linux host (x86_64 or aarch64). Needs: curl, unzip, 7z (or unsquashfs), git,
# python3, xz, tar. A .NET SDK >= 10 is used from PATH or downloaded into build/.
#
# The pulse ALSA plugin is Jolla's binary and is not downloaded; give one of:
#   ALSA_PULSE_DIR=<dir with libasound_module_{pcm,ctl}_pulse.so>
#   ALSA_PULSE_RPM=<alsa-plugins-pulseaudio-*.aarch64.rpm>          (needs rpm2cpio + cpio)
#   SFOS_DEVICE=defaultuser@phone   (copied from a device that has alsa-plugins-pulseaudio installed)
set -eu

OSU_VERSION=${OSU_VERSION:-2026.1117.0}
DOTNET_RUNTIME=${DOTNET_RUNTIME:-10.0.15}
NATIVE_PACKAGES="ppy.osu.Framework.NativeLibs ppy.SDL3-CS ppy.Veldrid.SPIRV Realm SQLite"

TOP=$(cd "$(dirname "$0")" && pwd)
B=$TOP/build
DL=$B/dl
OUT=$TOP/dist/osu-lazer-sfos
mkdir -p "$DL"
log() { printf '\n== %s\n' "$*"; }
# fetch <url> <name>: download once into build/dl
fetch() { [ -s "$DL/$2" ] && return 0; curl -fL --retry 3 -o "$DL/$2.part" "$1" && mv "$DL/$2.part" "$DL/$2"; }

# --- 1. official linux-x64 release -> app directory --------------------------------------
log "osu!lazer $OSU_VERSION (linux-x64)"
fetch "https://github.com/ppy/osu/releases/download/$OSU_VERSION-lazer/osulazer-$OSU_VERSION-lazer-linux-x64-full.nupkg" osu-x64.nupkg
rm -rf "$B/x64" && mkdir -p "$B/x64"
unzip -q -o "$DL/osu-x64.nupkg" 'lib/app/osulazer.AppImage' -d "$B/x64"
# the AppImage is never executed: cut out its squashfs and unpack that
python3 -I "$TOP/tools/extract-appimage.py" "$B/x64/lib/app/osulazer.AppImage" "$B/x64/img.sqfs"
if command -v 7z >/dev/null; then 7z x -o"$B/x64/root" "$B/x64/img.sqfs" >/dev/null
else unsquashfs -q -d "$B/x64/root" "$B/x64/img.sqfs"; fi
rm -f "$B/x64/img.sqfs" "$B/x64/lib/app/osulazer.AppImage"
DEPS="$B/x64/root/usr/bin/osu!.deps.json"

# --- 2. linux-arm64 native libraries from the same NuGet packages ------------------------
log "linux-arm64 native libraries"
rm -rf "$B/arm64" && mkdir -p "$B/arm64"
for p in $(python3 -I "$TOP/tools/nuget-versions.py" "$DEPS" $NATIVE_PACKAGES); do
    n=$(echo "${p%/*}" | tr A-Z a-z); v=$(echo "${p#*/}" | tr A-Z a-z)
    echo "  $p"
    fetch "https://api.nuget.org/v3-flatcontainer/$n/$v/$n.$v.nupkg" "$n.$v.nupkg"
    unzip -q -o "$DL/$n.$v.nupkg" 'runtimes/linux-arm64/native/*' -d "$B/arm64"
done

# --- 3. .NET runtime ----------------------------------------------------------------------
log ".NET runtime $DOTNET_RUNTIME linux-arm64"
fetch "https://builds.dotnet.microsoft.com/dotnet/Runtime/$DOTNET_RUNTIME/dotnet-runtime-$DOTNET_RUNTIME-linux-arm64.tar.gz" dotnet-runtime-arm64.tar.gz

# --- 4. patched osu.Framework ------------------------------------------------------------
FW_VERSION=$(python3 -I "$TOP/tools/nuget-versions.py" "$DEPS" ppy.osu.Framework | cut -d/ -f2)
log "osu-framework $FW_VERSION + patches/osu-framework-sailfish.patch"
DOTNET=dotnet
SDK_MAJOR=$(dotnet --version 2>/dev/null | cut -d. -f1 || true)
case "$SDK_MAJOR" in ''|*[!0-9]*) SDK_MAJOR=0 ;; esac
if [ "$SDK_MAJOR" -lt 10 ]; then
    case "$(uname -m)" in x86_64) HA=x64 ;; aarch64) HA=arm64 ;; *) echo "unsupported host" >&2; exit 1 ;; esac
    if [ ! -x "$B/sdk/dotnet" ]; then
        SDK=$(curl -fsL https://builds.dotnet.microsoft.com/dotnet/release-metadata/10.0/releases.json |
              python3 -I -c 'import json,sys; print(json.load(sys.stdin)["latest-sdk"])')
        fetch "https://builds.dotnet.microsoft.com/dotnet/Sdk/$SDK/dotnet-sdk-$SDK-linux-$HA.tar.gz" "dotnet-sdk-$HA.tar.gz"
        mkdir -p "$B/sdk" && tar xzf "$DL/dotnet-sdk-$HA.tar.gz" -C "$B/sdk"
    fi
    DOTNET=$B/sdk/dotnet
fi
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 DOTNET_CLI_HOME="$B/dotnet-home"
rm -rf "$B/osu-framework"
git clone -q --depth 1 -b "$FW_VERSION" https://github.com/ppy/osu-framework.git "$B/osu-framework"
git -C "$B/osu-framework" apply "$TOP/patches/osu-framework-sailfish.patch"
# same version => same assembly version/strong name, a drop-in for the shipped osu.Framework.dll
"$DOTNET" build "$B/osu-framework/osu.Framework/osu.Framework.csproj" -c Release -p:Version="$FW_VERSION" -v q -nologo
FW_DLL=$(ls "$B"/osu-framework/osu.Framework/bin/Release/net*/osu.Framework.dll | head -1)

# --- 5. pulse ALSA plugin ----------------------------------------------------------------
log "pulse ALSA plugin"
mkdir -p "$B/alsa"
if [ -n "${ALSA_PULSE_DIR:-}" ]; then
    cp "$ALSA_PULSE_DIR"/libasound_module_pcm_pulse.so "$ALSA_PULSE_DIR"/libasound_module_ctl_pulse.so "$B/alsa/"
elif [ -n "${ALSA_PULSE_RPM:-}" ]; then
    (cd "$B/alsa" && rpm2cpio "$ALSA_PULSE_RPM" | cpio -id --quiet './usr/lib64/alsa-lib/libasound_module_*_pulse.so' &&
     mv usr/lib64/alsa-lib/*.so . && rm -rf usr)
elif [ -n "${SFOS_DEVICE:-}" ]; then
    scp -q "$SFOS_DEVICE:/usr/lib64/alsa-lib/libasound_module_pcm_pulse.so" \
           "$SFOS_DEVICE:/usr/lib64/alsa-lib/libasound_module_ctl_pulse.so" "$B/alsa/"
fi
[ -s "$B/alsa/libasound_module_pcm_pulse.so" ] && [ -s "$B/alsa/libasound_module_ctl_pulse.so" ] || {
    echo "missing pulse ALSA plugin: set ALSA_PULSE_DIR, ALSA_PULSE_RPM or SFOS_DEVICE (see top of build.sh)" >&2; exit 1; }

# --- 6. assemble -------------------------------------------------------------------------
log "assemble $OUT"
rm -rf "$OUT" && mkdir -p "$OUT/dotnet"
cp -a "$B/x64/root/usr/bin" "$OUT/app"
python3 -I "$TOP/tools/make-framework-dependent.py" "$OUT/app" "$DOTNET_RUNTIME"
# x64 apphost, SDL2 (unused, SDL3 is the default) and stbi (no linux-arm64 build; images fall back)
rm -f "$OUT/app/osu!" "$OUT/app/libSDL2.so" "$OUT/app/libstbi.so"
cp -f "$B"/arm64/runtimes/linux-arm64/native/* "$OUT/app/"
python3 -I "$TOP/tools/pe-machine-arm64.py" "$OUT/app/osu!.dll"
cp -f "$FW_DLL" "$OUT/app/osu.Framework.dll"
tar xzf "$DL/dotnet-runtime-arm64.tar.gz" -C "$OUT/dotnet"
cp -a "$B/alsa" "$OUT/alsa"
cp "$B/x64/root/osu.png" "$OUT/"
cp "$TOP/package/osu.sh" "$TOP/package/install.sh" "$TOP/package/README.md" "$TOP/patches/osu-framework-sailfish.patch" "$OUT/"
mkdir -p "$OUT/rpm" && sed "s/^Version:.*/Version:    $OSU_VERSION/" "$TOP/package/rpm/osu-lazer.spec" > "$OUT/rpm/osu-lazer.spec"
chmod +x "$OUT/osu.sh" "$OUT/install.sh"

if command -v file >/dev/null; then
    bad=$(cd "$OUT/app" && file -L ./*.so* | grep -v 'ARM aarch64' || true)
    [ -z "$bad" ] || { echo "non-aarch64 native libraries left:" >&2; echo "$bad" >&2; exit 1; }
fi

TARBALL=$TOP/dist/osu-lazer-sfos-$OSU_VERSION-aarch64.tar.xz
log "$TARBALL"
(cd "$TOP/dist" && tar -cf - osu-lazer-sfos | xz -T0 -6 > "$TARBALL")

# --- 7. optional RPM ---------------------------------------------------------------------
if [ "${1:-}" = rpm ]; then
    log "RPM"
    rpmbuild -bb --target aarch64 --define "_topdir $B/rpmbuild" --define "_srcdir $OUT" "$OUT/rpm/osu-lazer.spec"
    cp "$B"/rpmbuild/RPMS/aarch64/osu-lazer-*.rpm "$TOP/dist/"
fi

log "done"
ls -la "$TOP/dist"
