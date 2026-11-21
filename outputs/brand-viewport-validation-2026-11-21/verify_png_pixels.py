"""Read-only RGB evidence for original, non-interlaced 8-bit PNGs.

Usage: python3 verify_png_pixels.py image.png [x y width height]
Prints pixel counts; never changes or re-encodes an image.
"""
import hashlib
import json
from pathlib import Path
import struct
import sys
import zlib


def inspect(filename, rectangle=None):
    data = Path(filename).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    offset, compressed = 8, bytearray()
    while offset < len(data):
        length = struct.unpack(">I", data[offset:offset + 4])[0]
        kind = data[offset + 4:offset + 8]
        value = data[offset + 8:offset + 8 + length]
        offset += length + 12
        if kind == b"IHDR":
            width, height, depth, color, _, _, interlace = struct.unpack(">IIBBBBB", value)
        if kind == b"IDAT":
            compressed.extend(value)
    assert depth == 8 and color in (2, 6) and interlace == 0
    channels = 3 if color == 2 else 4
    stride = width * channels
    decoded = zlib.decompress(compressed)
    previous, offset, blue, center = bytearray(stride), 0, 0, None
    x0, y0, rw, rh = rectangle or (0, 0, width, height)
    assert 0 <= x0 < x0 + rw <= width and 0 <= y0 < y0 + rh <= height
    for y in range(height):
        filter_type = decoded[offset]
        offset += 1
        row = bytearray(decoded[offset:offset + stride])
        offset += stride
        for i in range(stride):
            left = row[i - channels] if i >= channels else 0
            above = previous[i]
            diagonal = previous[i - channels] if i >= channels else 0
            if filter_type == 0:
                predictor = 0
            elif filter_type == 1:
                predictor = left
            elif filter_type == 2:
                predictor = above
            elif filter_type == 3:
                predictor = (left + above) // 2
            else:
                assert filter_type == 4
                p = left + above - diagonal
                distances = [abs(p - left), abs(p - above), abs(p - diagonal)]
                predictor = (left, above, diagonal)[distances.index(min(distances))]
            row[i] = (row[i] + predictor) & 255
        if y0 <= y < y0 + rh:
            blue += sum(1 for i in range(x0 * channels, (x0 + rw) * channels, channels)
                        if row[i + 2] > row[i] + 45 and row[i + 2] > row[i + 1] + 10)
        if y == y0 + rh // 2:
            i = (x0 + rw // 2) * channels
            center = list(row[i:i + 3])
        previous = row
    return dict(file=str(filename), sha256=hashlib.sha256(data).hexdigest(),
                dimensions=[width, height], rectangle=[x0, y0, rw, rh],
                blue_pixels=blue, center_RGB=center,
                blue_rule="B > R+45 and B > G+10")


if __name__ == "__main__":
    print(json.dumps(inspect(sys.argv[1], list(map(int, sys.argv[2:])) or None), indent=2))
