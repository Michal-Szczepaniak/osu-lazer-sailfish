#!/usr/bin/env python3
"""Set the COFF machine field of an IL-only .NET assembly from AMD64 (0x8664) to ARM64 (0xAA64).

osu!.dll is published with the x64 RID, so its PE header says AMD64 and the arm64 runtime
refuses it ("assembly architecture is not compatible"). The file contains only IL, so
changing the header field is enough.

usage: pe-machine-arm64.py <assembly>
"""
import struct
import sys

path = sys.argv[1]
data = bytearray(open(path, "rb").read())
offset = struct.unpack_from("<I", data, 0x3C)[0] + 4  # PE signature + 4 = IMAGE_FILE_HEADER.Machine
machine = struct.unpack_from("<H", data, offset)[0]

if machine == 0xAA64:
    print(f"{path}: already arm64")
    sys.exit(0)
if machine != 0x8664:
    sys.exit(f"{path}: unexpected machine {machine:#x}")

struct.pack_into("<H", data, offset, 0xAA64)
open(path, "wb").write(data)
print(f"{path}: machine 0x8664 -> 0xaa64")
