# Porting notes

These notes record what went wrong while bringing osu!lazer up on Sailfish OS, and why each
workaround looks the way it does.

## Runtime

- **"assembly architecture is not compatible"**: `osu!.dll` is published for linux-x64, so
  its COFF header says AMD64 even though it contains only IL. Changing the header to
  0xAA64 is enough (`tools/pe-machine-arm64.py`). The other assemblies are AnyCPU.
- The self-contained build lists its runtime as `runtimepack.*` in `osu!.deps.json`.
  Removing that entry and its files, then pointing `runtimeconfig` at a shared framework,
  lets it run on Microsoft's arm64 runtime tarball (`tools/make-framework-dependent.py`).
- Every native library in the x64 build comes from a NuGet package that also ships a
  `linux-arm64` build, except `libstbi`. Without `libstbi`, osu falls back to its managed image
  decoder.

## Graphics (libhybris has no desktop GL)

- osu-framework asks for a GLES context only on iOS and Android (`RuntimeInfo.IsMobile`).
  `OSU_GLES=1` adds desktop Linux to that.
- On Wayland, SDL3 picks the EGL config inside `SDL_CreateWindow`. The ES profile attribute
  therefore has to be set before window creation, in the graphics surface constructor. Setting
  it later gives `EGL_BAD_ATTRIBUTE`.
- `SDL_OPENGL_LIBRARY=/usr/lib64/libGLESv2.so.2` and `SDL_EGL_LIBRARY` are needed, because
  SDL otherwise looks for `libGL.so.1`.

## Performance (Xperia 10 IV)

- **VSync is slower here, not smoother.** Traced with `strace`: libhybris'
  `eglSwapBuffers` waits for the GPU fence, and only then does SDL wait for the
  compositor's frame callback, so frames land every 2–3 vblanks. The results were 21 fps with
  VSync and 58 fps with osu's default "2x refresh rate".
- Pinning the GPU clock (`min_pwrlevel=0`) raises that to 75 fps.
- The scheduler kept the Update and Draw threads on the little cores, so `osu.sh` pins them to
  the cluster with the highest max frequency.

## Audio

- BASS outputs to ALSA, and Sailfish routes ALSA to PulseAudio only through the
  `alsa-plugins-pulseaudio` package. Installing that package system-wide also installs
  dangling `/etc/alsa/conf.d` symlinks, which break ALSA for every program. The package
  therefore bundles the two plugin `.so` files, and `osu.sh` writes a private
  `ALSA_CONFIG_PATH`.
- That private config must start with `</usr/share/alsa/alsa.conf>`. Without it, BASS fails to
  initialise and osu exits without an error.
- On the Pad 6, Sailfish's pulse policy (xpolicy, group `othermedia`) muted osu's
  sink-input while another media app held the player resource. `osu.sh` runs a small
  watchdog that unmutes osu's own stream, matched by `application.process.id`.

## Orientation

Sailfish's compositor (lipstick) handles Silica apps (wl_shell, `WindowWrapper.qml`) and other
Wayland apps (xdg-shell, `XdgWindowWrapper.qml`) differently. SDL2 and SDL3 both use
xdg-shell.

- For xdg windows, lipstick takes the client orientation from
  `wl_surface.set_buffer_transform`, and then rotates and reconfigures the window itself.
- The system UI orientation of an xdg window stays at the screen's primary orientation (portrait)
  unless dconf `/desktop/lipstick-jolla-home/xdg_window_rotation` is true. With that key set,
  the orientation sensor decides.
- The combination that gives landscape in all three ways of holding the phone:
  - buffer transform 3;
  - `qt_extended_surface` orientation mask landscape|inverted-landscape (10);
  - `xdg_window_rotation=true`;
  - the game rotating its own scene graph by 90° while its window is portrait-shaped,
    and by 180° while it's landscape-shaped.

  The 180° case is when lipstick has already rotated the window.
- Held upright, the game is landscape but the system UI stays portrait. lipstick offers this
  kind of window no way to change that.

Approaches that didn't work:

- self-rotation alone made the game vertical;
- the buffer transform alone gave inverted landscape;
- the orientation mask without `xdg_window_rotation` did nothing;
- buffer transform 1 inverted the game.

## Stylus

- lipstick never opens the pen's evdev device. Qt 5.6's `evdevtablet` plugin only produces
  `QTabletEvent`s, which lipstick and QtWayland 5.6 don't forward (porters channel,
  August 2025).
- Stylus apps such as Millink therefore run with `-plugin evdevtablet` and read the device
  themselves. `EvdevPen.cs` does the same:
  - it finds the first device that has `BTN_TOOL_PEN` and `INPUT_PROP_DIRECT`;
  - it reads `input_event`s and raises the SDL3Window pen events, so everything goes through
    osu's normal `PenHandler`.

  The user has to be in the `input` group, which Sailfish's default user is.
- The panel is native portrait, so the mapping depends on the window's shape. When lipstick
  shows a portrait-shaped window rotated by 180°, the window size doesn't reveal it. lipstick
  mirrors the topmost window's orientation to dconf
  `/desktop/lipstick-jolla-home/dialog_orientation` (8 = inverted landscape), so `EvdevPen`
  follows that key with `dconf watch`.

## Packaging

- The RPM sets `AutoReqProv: no` because it bundles a runtime. Its `Requires` lists
  sonames, not package names: GLES/EGL come from libhybris on Android-based ports and from Mesa
  on mainline ports. An early release required `libhybris-libEGL` and couldn't be installed on
  the Pad 6.
- The `.desktop` file disables Sailjail, because the app needs `/dev/input`, dconf and pactl.
