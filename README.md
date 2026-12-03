# osu!lazer on Sailfish OS, natively

Scripts and patches that repack the official osu!lazer Linux release into a native aarch64
Sailfish OS app. It doesn't use Android App Support, Box64 or emulation. The managed game code
runs on Microsoft's arm64 .NET runtime, with a few small patches to osu-framework.

Tested on SFOS 5.2:

| Device | GPU stack | Status |
|---|---|---|
| Sony Xperia 10 IV (murray) | libhybris, Adreno 619 | plays, 58 fps in the menu (75 with the GPU clock pinned), audio, landscape |
| Xiaomi Pad 6 (pipa), mainline | Mesa, Adreno 650 | plays, audio, landscape, stylus |

## Repository layout

```
build.sh                        fetch + repack + build osu.Framework -> dist/
patches/osu-framework-sailfish.patch   the only source change (against osu-framework 2026.1117.0)
tools/
  extract-appimage.py           cut the squashfs out of the AppImage (never runs it)
  nuget-versions.py             read package versions from osu!.deps.json
  make-framework-dependent.py   drop the bundled x64 runtime, target shared Microsoft.NETCore.App
  pe-machine-arm64.py           osu!.dll COFF machine AMD64 -> ARM64 (IL-only assembly)
package/                        what ends up next to the app on the phone
  osu.sh                        launcher (all Sailfish-specific env + workarounds)
  install.sh                    per-user install, no root
  README.md                     end-user README (settings, performance, limits, licences)
  rpm/osu-lazer.spec            RPM that repackages the built tree (nothing compiled)
docs/NOTES.md                   how each problem was found and solved
```

## Building

```sh
SFOS_DEVICE=defaultuser@phone ./build.sh        # or ALSA_PULSE_DIR=... / ALSA_PULSE_RPM=...
SFOS_DEVICE=defaultuser@phone ./build.sh rpm    # also build the RPM (needs rpmbuild)
```

Results:

- `dist/osu-lazer-sfos/`: the unpacked app tree;
- `dist/osu-lazer-sfos-<version>-aarch64.tar.xz`: the tarball;
- `dist/osu-lazer-<version>-<release>.aarch64.rpm`: the RPM, built only with `rpm`.

Host requirements: Linux (x86_64 or aarch64), `curl unzip git python3 xz tar`, and `7z` or
`unsquashfs`. A .NET 10 SDK is taken from `PATH` or downloaded into `build/`. Only
osu.Framework is compiled. Everything else is the official build.

The pulse ALSA plugin is Jolla's `alsa-plugins-pulseaudio` binary, so the script doesn't download it.
Choose one source:

- `SFOS_DEVICE`: copies the plugin over scp from a phone that has the package installed;
- `ALSA_PULSE_RPM`: extracts it from the RPM;
- `ALSA_PULSE_DIR`: takes it from a directory that already has both `.so` files.

The RPM build was tested natively on a Sailfish device, where `rpm-build` is in the Jolla repos.
There, from the unpacked tarball:

```sh
rpmbuild -bb --define "_topdir $HOME/rpmbuild-osu" --define "_srcdir $PWD/osu-lazer-sfos" \
    osu-lazer-sfos/rpm/osu-lazer.spec
```

### A newer osu! release

Run `OSU_VERSION=<new> ./build.sh`. The native package versions and the osu-framework tag are
read from that release's `osu!.deps.json`. If the patch no longer applies to the new
framework tag, rebase `patches/osu-framework-sailfish.patch`.

## What the repack does

1. Downloads the official `osulazer-<ver>-lazer-linux-x64-full.nupkg`. It unpacks the AppImage's
   squashfs without running it, and takes `usr/bin`, which holds the managed DLLs.
2. Deletes the bundled x64 .NET runtime and rewrites `osu!.deps.json` and
   `osu!.runtimeconfig.json` so the app depends on the shared `Microsoft.NETCore.App`. It also
   turns off Sentry's native x64 crash handler.
3. Replaces every native library with the `linux-arm64` build from the same NuGet package
   versions:
   - `ppy.osu.Framework.NativeLibs`: BASS and ffmpeg;
   - `ppy.SDL3-CS`;
   - `ppy.Veldrid.SPIRV`;
   - `Realm`;
   - `SQLite`.

   `libstbi` has no arm64 build and is left out; images load through the fallback.
4. Patches `osu!.dll`'s PE machine field from x64 to arm64. The file is IL-only, but the
   runtime checks this field.
5. Rebuilds `osu.Framework.dll` from the matching tag with the Sailfish patch, using the same
   version so the assembly identity doesn't change.
6. Adds the .NET 10 linux-arm64 runtime, the pulse ALSA plugin and the launcher.

## The osu-framework patch

All the changes are switched on by environment variables, and `osu.sh` sets them. Without
those variables the framework behaves exactly like upstream.

| File | Change |
|---|---|
| `SDL3GraphicsSurface.cs`, `SDL2GraphicsSurface.cs` | `OSU_GLES=1`: request a GLES 3 context on desktop Linux. The profile mask is set in the constructor, because on Wayland SDL picks the EGL config at window creation. |
| `ForcedRotationContainer.cs`, `GameHost.cs` | `OSU_SCREEN_ROTATION*`: rotate the whole scene graph, depending on whether the window is portrait- or landscape-shaped. |
| `WaylandBufferTransform.cs`, `SDL3Window.cs` | `OSU_WAYLAND_BUFFER_TRANSFORM`: `wl_surface.set_buffer_transform` plus the `qt_extended_surface` content orientation mask, so lipstick treats the window as landscape. |
| `EvdevPen.cs`, `SDL3Window*.cs` | `OSU_EVDEV_PEN`: reads the stylus from `/dev/input` itself, because lipstick never forwards pen input, and feeds it into osu's normal pen handling. |

[`docs/NOTES.md`](docs/NOTES.md) explains why each change is needed. The end-user settings
are in [`package/README.md`](package/README.md).

## Licences

- These scripts and the patch are MIT, the same licence as osu-framework.
- The packages they produce contain:
  - osu! and osu-framework: MIT, ppy Pty Ltd;
  - osu! game resources: CC BY-NC 4.0;
  - BASS: freeware, non-commercial use only;
  - .NET: MIT.

Share the produced packages only for personal, non-commercial use. This project is not
affiliated with ppy.
