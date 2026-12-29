#!/usr/bin/env python3
"""Make src/mgfontdata.inc (ASCII 32..126, 8x16 and 16x32) from Debian's Terminus console fonts."""
import gzip, os, struct

FONTS = "/usr/share/consolefonts/Lat15-Terminus%s.psf.gz"

def load(path):
    d = gzip.open(path).read()
    if d[:2] == b"\x36\x04":                       # PSF1, 8 pixels wide
        mode, size = d[2], d[3]
        count, start, width = (512 if mode & 1 else 256), 4, 8
        psf2 = False
    elif d[:4] == b"\x72\xb5\x4a\x86":             # PSF2
        _, start, _, count, size, _, width = struct.unpack("<7I", d[4:32])
        psf2 = True
    else:
        raise SystemExit("not a PSF font: " + path)
    glyphs = [d[start + i * size:start + (i + 1) * size] for i in range(count)]
    table, pos, index = {}, start + count * size, {}
    for i in range(count):                         # which characters each glyph draws
        if psf2:
            end = d.index(b"\xff", pos)
            chars = d[pos:end].split(b"\xfe")[0].decode("utf-8")
            pos = end + 1
        else:
            chars = ""
            while True:
                (u,) = struct.unpack_from("<H", d, pos)
                pos += 2
                if u == 0xFFFF:
                    break
                chars += chr(u)
            chars = chars.split("\ufffe")[0]
        for c in chars:
            index.setdefault(ord(c), i)
    stride = (width + 7) // 8
    return [[int.from_bytes(glyphs[index[c]][y:y + stride], "big") for y in range(0, size, stride)]
            for c in range(32, 127)]

out = ["{ Made by tools/make-font.py from Terminus Font, Copyright (c) Dimitar Toshkov Zhekov,",
       "  SIL Open Font License 1.1: see third_party/terminus-font/OFL.txt. }", "const"]
for name, src, kind, rows, digits in (("Small", "16", "Byte", 16, 2), ("Big", "32x16", "Word", 32, 4)):
    glyphs = load(FONTS % src)
    out.append("  %sFont: array[32..126, 0..%d] of %s = (" % (name, rows - 1, kind))
    lines = ["    (" + ",".join("$%0*X" % (digits, v) for v in g) + ")" for g in glyphs]
    out.append(",\n".join(lines) + ");")
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src", "mgfontdata.inc")
open(path, "w").write("\n".join(out) + "\n")
