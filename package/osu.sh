#!/bin/sh
# osu!lazer on Sailfish OS: arm64 .NET runtime + patched osu.Framework (GLES, forced rotation).
# Relocatable: everything is resolved relative to this script.
H=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)

export DOTNET_ROOT="$H/dotnet"
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_gcServer=0
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-../../display/wayland-0}"

# Video: SDL3 on Wayland, libhybris GLES (no desktop GL on Sailfish)
export SDL_VIDEO_DRIVER=wayland
export SDL_OPENGL_LIBRARY=/usr/lib64/libGLESv2.so.2
export SDL_EGL_LIBRARY=/usr/lib64/libEGL.so.1
export OSU_GRAPHICS_RENDERER=gl
export OSU_GLES=1
# Orientation (landscape, all three ways of holding the phone):
# - tell lipstick the content is landscape (wl_surface buffer transform 3 + qt_extended_surface
#   orientation mask landscape|inverted-landscape), like Silica apps do;
# - lipstick only rotates its own UI for non-Silica (xdg) windows when xdg_window_rotation is on;
# - the game rotates itself 90 degrees while its window is portrait-shaped (phone held landscape)
#   and 180 degrees when lipstick hands it a landscape-shaped window (phone held upright).
export OSU_WAYLAND_BUFFER_TRANSFORM="${OSU_WAYLAND_BUFFER_TRANSFORM:-3}"
export OSU_SCREEN_ROTATION="${OSU_SCREEN_ROTATION:-90}"
export OSU_SCREEN_ROTATION_LANDSCAPE="${OSU_SCREEN_ROTATION_LANDSCAPE:-180}"
# OSU_ENABLE_XDG_ROTATION=0 leaves the lipstick setting alone (system UI then stays portrait)
if [ "${OSU_ENABLE_XDG_ROTATION:-1}" = 1 ] && command -v dconf >/dev/null \
   && [ "$(dconf read /desktop/lipstick-jolla-home/xdg_window_rotation)" != true ]; then
    dconf write /desktop/lipstick-jolla-home/xdg_window_rotation true
fi

# Audio: BASS talks ALSA; route ALSA "default" to PulseAudio with the bundled plugin,
# without touching the system ALSA config.
if [ -z "$ALSA_CONFIG_PATH" ]; then
    C="$XDG_RUNTIME_DIR/osu-lazer-alsa.conf"
    cat > "$C" <<EOF
</usr/share/alsa/alsa.conf>
pcm_type.pulse { lib "$H/alsa/libasound_module_pcm_pulse.so" }
ctl_type.pulse { lib "$H/alsa/libasound_module_ctl_pulse.so" }
pcm.!default { type pulse hint { show on description "PulseAudio" } }
ctl.!default { type pulse }
EOF
    export ALSA_CONFIG_PATH="$C"
fi

# CPU: the scheduler keeps osu's Update/Draw threads on the little cores; pin them to the
# fastest cluster (detected by max frequency). OSU_PIN_BIG_CORES=0 disables.
if [ "${OSU_PIN_BIG_CORES:-1}" != 0 ] && command -v taskset >/dev/null; then
    BIG=$(for c in /sys/devices/system/cpu/cpu[0-9]*; do
              f=$(cat "$c/cpufreq/cpuinfo_max_freq" 2>/dev/null) && echo "$f ${c##*cpu}"
          done | sort -n | awk '{f[NR]=$1; c[NR]=$2} END {for (i = 1; i <= NR; i++) if (f[i] == f[NR]) s = s (s ? "," : "") c[i]; print s}')
    if [ -n "$BIG" ]; then
        (
            PID=$$
            # threads appear (and the renderer may be recreated) after startup; re-apply for a minute
            for i in $(seq 30); do
                sleep 2
                [ -d "/proc/$PID" ] || exit 0
                for t in /proc/$PID/task/*; do
                    case "$(cat "$t/comm" 2>/dev/null)" in
                        Update*|Draw*) taskset -p -c "$BIG" "${t##*/}" >/dev/null 2>&1 ;;
                    esac
                done
            done
        ) &
    fi
fi

# Audio policy: Sailfish's pulseaudio policy can mute "othermedia" streams (e.g. while another
# media player holds the player resource). Keep osu's own stream unmuted. OSU_UNMUTE=0 disables.
if [ "${OSU_UNMUTE:-1}" != 0 ] && command -v pactl >/dev/null; then
    (
        PID=$$
        while [ -d "/proc/$PID" ]; do
            sleep 2
            pactl list sink-inputs 2>/dev/null | awk -v pid="$PID" '
                /^Sink Input #/ { id = substr($3, 2); muted = 0 }
                /^[ \t]*Mute: yes/ { muted = 1 }
                /application\.process\.id = / { v = $3; gsub(/"/, "", v); if (v == pid && muted) print id }' |
            while read -r i; do pactl set-sink-input-mute "$i" 0; done
        done
    ) &
fi

cd "$H/app" || exit 1
exec "$H/dotnet/dotnet" "osu!.dll" "$@"
