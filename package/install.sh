#!/bin/sh
# Install / uninstall osu!lazer for Sailfish OS for the current user (no root needed).
#   sh install.sh               install to ~/.local/opt/osu-lazer (default)
#   sh install.sh /some/dir     install elsewhere
#   sh install.sh --uninstall   remove program + launcher (keeps ~/.local/share/osu, your beatmaps/scores)
set -e
SRC=$(cd "$(dirname "$0")" && pwd)
DEST_DEFAULT="$HOME/.local/opt/osu-lazer"
DESKTOP="$HOME/.local/share/applications/osu-lazer.desktop"

if [ "$1" = "--uninstall" ]; then
    D=$(sed -n 's|^Exec=\(.*\)/osu.sh$|\1|p' "$DESKTOP" 2>/dev/null)
    D=${D:-$DEST_DEFAULT}
    if [ -f "$D/osu.sh" ] && [ -d "$D/app" ]; then rm -rf "$D"; echo "removed $D"; fi
    rm -f "$DESKTOP"
    echo "launcher removed; game data in ~/.local/share/osu was kept"
    exit 0
fi

case "$(uname -m)" in aarch64) ;; *) echo "this build is for aarch64 Sailfish OS only" >&2; exit 1;; esac

DEST=${1:-$DEST_DEFAULT}
if [ "$SRC" != "$DEST" ]; then
    if [ -e "$DEST" ] && ! [ -f "$DEST/osu.sh" ]; then
        echo "$DEST exists and is not an osu-lazer install, refusing to overwrite" >&2; exit 1
    fi
    rm -rf "$DEST"
    mkdir -p "$DEST"
    cp -a "$SRC/." "$DEST/"
fi
chmod +x "$DEST/osu.sh" "$DEST/dotnet/dotnet"

mkdir -p "$(dirname "$DESKTOP")"
cat > "$DESKTOP" <<EOF
[Desktop Entry]
Type=Application
Name=osu!
Comment=osu!lazer rhythm game
Icon=$DEST/osu.png
Exec=$DEST/osu.sh
X-Nemo-Application-Type=no-invoker
X-Nemo-Single-Instance=no

[X-Sailjail]
Sandboxing=Disabled
EOF
command -v update-desktop-database >/dev/null && update-desktop-database "$(dirname "$DESKTOP")" 2>/dev/null || true
echo "installed to $DEST; launch \"osu!\" from the app grid (or run $DEST/osu.sh)"
