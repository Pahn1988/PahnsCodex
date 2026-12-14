#!/usr/bin/env python3
"""Build and validate PahnsCodex' own generated class art; no web-asset imports.

Image creation/editing is performed with image_gen. This offline tool only
resamples and encodes the approved PNGs for the client's native BLP2 reader.
ImageMagick supplies BC1 blocks and a complete mip chain; Python writes the
small BLP2 container. No image decoding or conversion runs inside the addon.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = Path('tools/class_background_manifest.json')
SOURCE = Path('artwork/class-backgrounds')
RUNTIME = Path('PahnsCodex/Media/Classes')
CLASSES = {
    'DRUID': 'Druid', 'SHAMAN': 'Shaman', 'WARRIOR': 'Warrior',
    'HUNTER': 'Hunter', 'ROGUE': 'Rogue', 'MAGE': 'Mage',
    'PRIEST': 'Priest', 'PALADIN': 'Paladin', 'WARLOCK': 'Warlock',
}
SIZE = 1024
HEADER = struct.Struct('<4sI4BII16I16I')
DATA_OFFSET = HEADER.size + 1024  # conventional unused BLP2 palette


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_blp(data: bytes, edge: int = SIZE) -> dict:
    """Reject truncated, opaque-incompatible or malformed mip chains."""
    if len(data) < DATA_OFFSET:
        raise ValueError('Truncated BLP2 class background')
    values = HEADER.unpack_from(data)
    if values[:8] != (b'BLP2', 1, 2, 0, 0, 1, edge, edge):
        raise ValueError(f'Expected opaque {edge}x{edge} BLP2 DXT1 with mipmaps')
    offsets, lengths = values[8:24], values[24:40]
    offset, levels, size = DATA_OFFSET, 0, edge
    while True:
        length = max(1, (size + 3) // 4) ** 2 * 8
        if offsets[levels] != offset or lengths[levels] != length:
            raise ValueError('Invalid BLP2 mip offset or length')
        offset += length
        levels += 1
        if size == 1:
            break
        size //= 2
    if any(offsets[levels:]) or any(lengths[levels:]) or offset != len(data):
        raise ValueError('Unexpected BLP2 mip data or trailing bytes')
    return {'width': edge, 'height': edge, 'mip_levels': levels,
            'texture_bytes': offset - DATA_OFFSET, 'file_bytes': len(data)}


def validate_assets(root: Path = ROOT) -> tuple[dict, set[Path]]:
    manifest = json.loads((root / MANIFEST).read_text(encoding='utf-8'))
    assets = manifest.get('assets', [])
    if manifest.get('kind') != 'original-ai-generated-class-backgrounds' or len(assets) != len(CLASSES):
        raise ValueError('Expected the nine approved original class backgrounds')
    tokens = [entry['class'] for entry in assets]
    if len(set(tokens)) != len(CLASSES) or set(tokens) != set(CLASSES):
        raise ValueError('Duplicate, missing or unsupported class artwork')
    overview = root / SOURCE / 'approved-overview.png'
    if sha256(overview) != manifest['approved_overview_sha256']:
        raise ValueError('Approved artwork overview differs from its manifest')
    allowed = {overview.resolve()}
    for entry in assets:
        name = CLASSES[entry['class']]
        if entry['source'] != (SOURCE / (name + '.png')).as_posix() or entry['runtime'] != (RUNTIME / (name + '.blp')).as_posix():
            raise ValueError('Unexpected class artwork path')
        for key in ('source', 'runtime'):
            path = root / entry[key]
            if sha256(path) != entry[key + '_sha256']:
                raise ValueError('Class artwork hash mismatch: ' + entry[key])
            allowed.add(path.resolve())
        info = check_blp((root / entry['runtime']).read_bytes())
        if info != entry['texture']:
            raise ValueError('Class texture geometry differs from its manifest')
    return manifest, allowed


def encode_texture(source: Path, runtime: Path, directory: Path, edge: int = SIZE) -> dict:
    """Offline encoding shared by class and window art; source PNG is unchanged."""
    dds = directory / (runtime.stem + '.dds')
    subprocess.run([
        'magick', '-limit', 'thread', '2', '-seed', '42', str(source), '-resize', f'{edge}x{edge}',
        '-alpha', 'off', '-strip', '-define', 'dds:compression=dxt1',
        '-define', 'dds:cluster-fit=true', str(dds),
    ], check=True)
    data = dds.read_bytes()
    if (data[:4] != b'DDS ' or len(data) < 128
            or struct.unpack_from('<I', data, 4)[0] != 124
            or struct.unpack_from('<II', data, 12) != (edge, edge)
            or struct.unpack_from('<I', data, 28)[0] != edge.bit_length()
            or data[84:88] != b'DXT1'):
        raise ValueError('Unexpected encoder output: ' + runtime.stem)
    offsets, lengths, offset, size = [], [], DATA_OFFSET, edge
    while True:
        length = max(1, (size + 3) // 4) ** 2 * 8
        offsets.append(offset)
        lengths.append(length)
        offset += length
        if size == 1:
            break
        size //= 2
    padding = [0] * (16 - len(offsets))
    header = HEADER.pack(b'BLP2', 1, 2, 0, 0, 1, edge, edge,
                         *(offsets + padding), *(lengths + padding))
    blp = header + bytes(1024) + data[128:]
    info = check_blp(blp, edge)
    runtime.write_bytes(blp)
    return info


def build_assets() -> None:
    (ROOT / RUNTIME).mkdir(parents=True, exist_ok=True)
    previous = json.loads((ROOT / MANIFEST).read_text(encoding='utf-8')) if (ROOT / MANIFEST).is_file() else {}
    cached = {entry['class']: entry for entry in previous.get('assets', [])
              if isinstance(entry, dict) and 'class' in entry}
    assets = []
    with tempfile.TemporaryDirectory(prefix='pahn-class-art-') as directory:
        for token, name in CLASSES.items():
            source = SOURCE / (name + '.png')
            runtime = RUNTIME / (name + '.blp')
            source_hash = sha256(ROOT / source)
            old = cached.get(token, {})
            if (old.get('source') == source.as_posix()
                    and old.get('runtime') == runtime.as_posix()
                    and old.get('source_sha256') == source_hash
                    and (ROOT / runtime).is_file()
                    and old.get('runtime_sha256') == sha256(ROOT / runtime)):
                check_blp((ROOT / runtime).read_bytes())
                assets.append(old)
                print(f'{token}: approved encoded texture retained', flush=True)
                continue
            info = encode_texture(ROOT / source, ROOT / runtime, Path(directory))
            assets.append({'class': token, 'source': source.as_posix(),
                           'source_sha256': source_hash,
                           'runtime': runtime.as_posix(),
                           'runtime_sha256': sha256(ROOT / runtime),
                           'texture': info})
            print(f'{token}: {info["file_bytes"]:,} bytes, {info["mip_levels"]} mip levels', flush=True)
    manifest = {
        'schema_version': 1, 'kind': 'original-ai-generated-class-backgrounds',
        'generator': 'built-in image_gen', 'approval_date': '2026-11-29',
        'approved_overview': (SOURCE / 'approved-overview.png').as_posix(),
        'approved_overview_sha256': sha256(ROOT / SOURCE / 'approved-overview.png'),
        'prompts': (SOURCE / 'prompts.json').as_posix(),
        'runtime_format': 'BLP2-DXT1', 'assets': assets,
    }
    (ROOT / MANIFEST).write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--build', action='store_true', help='Re-encode the local approved PNG sources with ImageMagick')
    args = parser.parse_args()
    if args.build:
        build_assets()
    manifest, _ = validate_assets()
    print(f'{len(manifest["assets"])} class backgrounds validated; originals remain outside the install folder.')
