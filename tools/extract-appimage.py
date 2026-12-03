#!/usr/bin/env python3
"""Cut the squashfs image out of an AppImage, without running the AppImage.

usage: extract-appimage.py <AppImage> <out.sqfs>   (then: 7z x -o<dir> out.sqfs, or unsquashfs)
"""
import sys

data = open(sys.argv[1], "rb").read()
start = data.find(b"hsqs")
if start < 0:
    sys.exit("no squashfs magic found")
open(sys.argv[2], "wb").write(data[start:])
print(f"squashfs at offset {start}")
