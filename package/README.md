# osu!lazer for Sailfish OS (aarch64)

Unofficial, native (no Android App Support) repack of osu!lazer **2026.1117.0** for
aarch64 Sailfish OS. Tested on an Xperia 10 IV (libhybris, Adreno 619) and a Xiaomi Pad 6 mainline port (Mesa, Adreno 650, stylus), SFOS 5.2.

## Install

```sh
tar xJf osu-lazer-sfos-2026.1117.0-aarch64.tar.xz
sh osu-lazer-sfos/install.sh            # -> ~/.local/opt/osu-lazer + app grid icon
sh osu-lazer-sfos/install.sh --uninstall   # removes program, keeps ~/.local/share/osu
```

No root needed, nothing outside your home directory is touched.

## Settings (edit `osu.sh` or set in the environment)

| Variable | Default | Meaning |
|---|---|---|
| `OSU_WAYLAND_BUFFER_TRANSFORM` | `3` | Tells lipstick the content is landscape (like Silica apps report it). Unset = no hint. |
| `OSU_SCREEN_ROTATION` | `90` | Game rotates itself by this while its window is portrait-shaped (phone held landscape). |
| `OSU_SCREEN_ROTATION_LANDSCAPE` | `180` | Rotation used when lipstick gives a landscape-shaped window (phone held upright). |
| `OSU_ENABLE_XDG_ROTATION` | `1` | Launcher turns on lipstick's `/desktop/lipstick-jolla-home/xdg_window_rotation`, without which the system UI (status area, edge swipes) stays portrait for non-Silica apps. **This also makes other non-Silica apps follow the sensor.** `0` = don't touch it. Undo: `dconf reset /desktop/lipstick-jolla-home/xdg_window_rotation`. |
| `OSU_GLES` | `1` | Use an OpenGL ES 3 context (libhybris has no desktop GL). |
| `OSU_EVDEV_PEN` | `auto` | Stylus: lipstick never forwards pen input to apps, so osu reads the pen's evdev device itself (like Millink's `-plugin evdevtablet`). `auto` = first direct pen device, or a path like `/dev/input/event4`, `0` = off. Needs the `input` group (default user has it). |
| `OSU_EVDEV_PEN_MODE` | `mouse` | `mouse`: hover moves the cursor, touching clicks (tablet-style). `touch`: pen taps act like fingers. |
| `OSU_EVDEV_PEN_LANDSCAPE_MAP` | `ccw` | Pen mapping while held upright; `cw` if the cursor is mirrored there. |
| `OSU_EVDEV_PEN_FOLLOW_LIPSTICK` | `1` | Follow lipstick's orientation (dconf `dialog_orientation`) so the pen isn't mirrored in reverse-landscape. |
| `OSU_UNMUTE` | `1` | Sailfish's audio policy can mute osu's stream (e.g. while another media player is open); the launcher keeps osu's own stream unmuted. `0` disables. |
| `OSU_PIN_BIG_CORES` | `1` | Pin osu's Update/Draw threads to the fastest CPU cluster (the scheduler otherwise keeps them on little cores). `0` disables. |

### Orientation

The game is always landscape. Held landscape or reverse-landscape, the Sailfish UI turns
with it; held upright, the game stays landscape but the Sailfish UI stays portrait (lipstick
has no way for this kind of window to change that).

### Performance

**Do not use VSync** (Settings → Rendering → Frame limiter). Keep the default "2x refresh rate".
With VSync, every frame first waits for the GPU fence inside libhybris' `eglSwapBuffers` and
*then* for the compositor's frame callback, serially, so it lands on every 2nd–3rd vblank.
Measured on Xperia 10 IV, main menu:

| Frame limiter | GPU governor | GPU floor at max clock (root) |
|---|---|---|
| VSync | 21 fps | 32 fps |
| 2x refresh rate | **58 fps** | **75 fps** |

Optional, needs root, resets on reboot: lock the GPU to its top clock while playing:
`echo 0 > /sys/class/kgsl/kgsl-3d0/min_pwrlevel` (restore with the old value, 5 on the
Xperia 10 IV). Costs battery and heat.

## What is in here / how it works

- `app/`: the managed assemblies from the official linux-x64 release, with
  - every native library replaced with the linux-arm64 build of the same NuGet package
    (SDL3, BASS, ffmpeg, Realm, SQLite, veldrid-spirv);
  - `osu!.dll` PE machine field changed x64 → arm64 (it is IL-only);
  - `osu.Framework.dll` rebuilt from osu-framework tag 2026.1117.0 with
    `osu-framework-sailfish.patch` (`OSU_GLES` switch, `ForcedRotationContainer`, Wayland orientation hint, evdev pen,
    see Orientation above).
- `dotnet/`: Microsoft .NET runtime 10.0.15 linux-arm64.
- `alsa/`: Jolla's `alsa-plugins-pulseaudio` pulse plugin. `osu.sh` writes a private ALSA
  config pointing at it, so BASS's audio goes to PulseAudio without installing anything.
  Don't install the system `alsa-plugins-pulseaudio` RPM instead: it ships dangling
  symlinks in `/etc/alsa/conf.d` that break ALSA for every program.

## Known limits

- The in-game updater does not work; a new osu! version needs a new repack.
- Held upright, the Sailfish UI stays portrait (see Orientation above).
- Some settings that read the raw window size (resolution list) show portrait numbers.
- `libstbi` has no linux-arm64 build and is left out; images still load through the fallback.
- Performance is "a bit laggy" on an Adreno 619.

## Licences

osu! and osu-framework code: MIT (ppy Pty Ltd). osu! game resources: CC BY-NC 4.0.
BASS: proprietary freeware, non-commercial use only (un4seen.com). .NET: MIT.
Not affiliated with or supported by ppy. **Personal / non-commercial sharing only.**
