#!/usr/bin/env python3
"""Create synthetic JD fixtures; copy only to explicit simulator LocalStorage roots.

Usage: python3 scripts/qa/prepare_jd_matrix.py --output /Volumes/Extra/.../fixtures \
  --file-provider-root '/Users/.../Devices/UUID/data/Containers/Shared/AppGroup/UUID/File Provider Storage'
Repeat --file-provider-root for each QA simulator. Never touches JobPal storage.
"""
import argparse
import hashlib
import json
import pathlib
import plistlib
import shutil
import struct
import zlib


def png(color, notch):
    def chunk(kind, data):
        return (struct.pack('>I', len(data)) + kind + data
                + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff))
    rows = b''.join(b'\x00' + b''.join(
        bytes((255, 255, 255) if x < 40 or y < 40 or (80 < y < 110 and x < 80 + notch) else color)
        for x in range(240)) for y in range(320))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 240, 320, 8, 2, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(rows)) + chunk(b'IEND', b''))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', required=True, type=pathlib.Path)
    parser.add_argument('--file-provider-root', action='append', default=[], type=pathlib.Path)
    args = parser.parse_args()
    for root in args.file_provider_root:
        metadata = root.parent / '.com.apple.mobile_container_manager.metadata.plist'
        if (root.name != 'File Provider Storage' or '/CoreSimulator/Devices/' not in str(root)
                or not root.is_dir() or not metadata.is_file()
                or plistlib.loads(metadata.read_bytes()).get('MCMMetadataIdentifier')
                != 'group.com.apple.FileProvider.LocalStorage'):
            parser.error('Expected an existing simulator LocalStorage File Provider Storage: ' + str(root))
    args.output.mkdir(parents=True, exist_ok=True)
    fixtures = {'JD-Matrix-' + name + '.png': png(color, ord(name) - ord('A')) for name, color in [
        ('A', (220, 40, 50)), ('B', (30, 170, 70)), ('C', (30, 90, 230))]}
    fixtures['JD-Matrix-Bad.png'] = b'Not a PNG. Synthetic JobPal QA invalid image.\n'
    # Idempotent for our fixtures, refuse to overwrite any different existing file.
    for root in [args.output] + args.file_provider_root:
        for name, data in fixtures.items():
            target = root / name
            if target.exists() and target.read_bytes() != data:
                parser.error('Refusing to overwrite a different file: ' + str(target))
    for name, data in fixtures.items():
        (args.output / name).write_bytes(data)
        for root in args.file_provider_root:
            shutil.copyfile(args.output / name, root / name)
    (args.output / 'manifest.json').write_text(json.dumps({
        'synthetic': True,
        'files': {name: hashlib.sha256(data).hexdigest() for name, data in fixtures.items()},
        'system_file_provider_roots': [str(root) for root in args.file_provider_root],
    }, indent=2) + '\n')


if __name__ == '__main__':
    main()
