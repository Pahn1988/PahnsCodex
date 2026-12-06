#!/usr/bin/env python3
"""Import numeric Forever exploration rectangles; never execute upstream Lua."""
from __future__ import annotations

import argparse
import math
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
RELATIVE = Path('ForeverPlusPlus/Modules/Map/WorldMap/UnexploredAreas/Data.lua')
URL = 'https://github.com/xIGBClutchIx/ForeverPlusPlus'


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('repository', type=Path, help='local ForeverPlusPlus checkout')
    parser.add_argument('--output', type=Path, default=ROOT / 'PahnsCodex/Data/Fog.lua')
    args = parser.parse_args()
    source = (args.repository / RELATIVE).read_text(encoding='utf-8')
    license_text = (args.repository / 'LICENSE').read_text(encoding='utf-8')
    if 'MIT License' not in license_text or 'Copyright (c) 2026 Cameron Weaver' not in license_text:
        raise SystemExit('Expected upstream MIT license was not found; review before importing.')
    revision = subprocess.check_output(['git', '-C', str(args.repository), 'rev-parse', 'HEAD'], text=True).strip()
    build_match = re.search(r'build (\d+\.\d+\.\d+\.\d+)', source)
    if not build_match:
        raise SystemExit('Upstream data has no client build provenance.')
    # Accept only this generated subset: art-ID keys, integer arrays and braces.
    payload = source.partition('ns.modules.WorldMap.internal.unexploredAreas.overlays = {')[2]
    if not payload:
        raise SystemExit('Expected generated overlay table not found.')
    data: dict[int, list[list[int]]] = {}
    current: int | None = None
    for line in payload.splitlines():
        body = line.split('--', 1)[0].strip()
        if not body or body == '}':
            continue
        art = re.fullmatch(r'\[(\d+)\] = \{', body)
        if art:
            current = int(art[1])
            if current in data:
                raise SystemExit(f'Duplicate map art ID {current}')
            data[current] = []
            continue
        if body == '},':
            current = None
            continue
        area = re.fullmatch(r'\{\s*([\d,\s]+)\s*\},', body)
        if not area or current is None:
            raise SystemExit(f'Unexpected upstream Lua syntax: {body[:100]}')
        values = [int(part.strip()) for part in area[1].split(',') if part.strip()]
        if len(values) < 5:
            raise SystemExit(f'Missing overlay file IDs for map art {current}')
        width, height, x, y = values[:4]
        if not (0 < width <= 4096 and 0 < height <= 4096 and 0 <= x <= 8192 and 0 <= y <= 8192):
            raise SystemExit(f'Invalid overlay bounds for map art {current}')
        if len(values) - 4 != math.ceil(width / 256) * math.ceil(height / 256) or min(values[4:]) < 1:
            raise SystemExit(f'Unexpected tile layout for map art {current}')
        data[current].append(values)
    if not data or any(not areas for areas in data.values()):
        raise SystemExit('Expected nonempty generated map data.')
    out = [
        'local addonName, PC = ...', '',
        '-- Numeric metadata adapted from ForeverPlusPlus (MIT), Cameron Weaver.',
        '-- Blizzard client art is referenced by file ID, never redistributed.',
        '-- Reproduce with tools/import_fog_data.py and the recorded upstream revision.',
        'PC.Data = PC.Data or {}',
        'PC.Data.Fog = {',
        f'    build = "{build_match[1]}",',
        f'    revision = "{revision}",',
        f'    source = "{URL}",',
        '    license = "MIT",',
        '    tileWidth = 256, tileHeight = 256,',
        '    overlays = {',
    ]
    for art_id in sorted(data):
        out.append(f'        [{art_id}] = {{')
        for area in data[art_id]:
            out.append('            {' + ', '.join(map(str, area)) + '},')
        out.append('        },')
    out.extend(['    },', '}', ''])
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text('\n'.join(out), encoding='utf-8')
    notice = ROOT / 'PahnsCodex/ThirdParty/Notices/NOTICE-Fog.txt'
    notice.write_text(
        f'Fog reveal numeric metadata adapted from {URL}\n'
        f'Upstream revision: {revision}\nClient build: {build_match[1]}\n'
        f'Source file: {RELATIVE.as_posix()}\n'
        'No Blizzard textures or images are included. IDs reference installed client art.\n\n'
        + license_text, encoding='utf-8')
    print(f'Imported {sum(map(len, data.values()))} overlay rectangles across {len(data)} map-art IDs.')


if __name__ == '__main__':
    main()
