#!/usr/bin/env python3
"""Encode and validate the class-neutral window backgrounds."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import tempfile

from class_background_assets import ROOT, check_blp, encode_texture, sha256

MANIFEST = Path('tools/window_background_manifest.json')
SOURCE = Path('artwork/window-backgrounds')
RUNTIME = Path('PahnsCodex/Media/Windows')
WINDOWS = {'quests': 'Quests', 'recipes': 'Recipes', 'settings': 'Settings', 'biomes': 'Biomes', 'factions': 'Factions'}


def texture_size(page: str) -> int:
    return 512 if page == 'factions' else 1024


def validate_assets(root: Path = ROOT) -> tuple[dict, set[Path]]:
    manifest = json.loads((root / MANIFEST).read_text(encoding='utf-8'))
    assets = manifest.get('assets', [])
    if manifest.get('kind') != 'original-ai-generated-window-backgrounds' or len(assets) != len(WINDOWS):
        raise ValueError('Expected the registered window backgrounds')
    pages = [entry['page'] for entry in assets]
    if len(set(pages)) != len(WINDOWS) or set(pages) != set(WINDOWS):
        raise ValueError('Duplicate, missing or unsupported window artwork')
    allowed = set()
    for entry in assets:
        name = WINDOWS[entry['page']]
        if entry['source'] != (SOURCE / (name + '.png')).as_posix() or entry['runtime'] != (RUNTIME / (name + '.blp')).as_posix():
            raise ValueError('Unexpected window artwork path')
        for key in ('source', 'runtime'):
            path = root / entry[key]
            if sha256(path) != entry[key + '_sha256']:
                raise ValueError('Window artwork hash mismatch: ' + entry[key])
            allowed.add(path.resolve())
        if check_blp((root / entry['runtime']).read_bytes(), texture_size(entry['page'])) != entry['texture']:
            raise ValueError('Window texture geometry differs from its manifest')
    return manifest, allowed


def build_assets() -> None:
    (ROOT / RUNTIME).mkdir(parents=True, exist_ok=True)
    previous = json.loads((ROOT / MANIFEST).read_text(encoding='utf-8')) if (ROOT / MANIFEST).is_file() else {}
    cached = {entry['page']: entry for entry in previous.get('assets', [])}
    assets = []
    with tempfile.TemporaryDirectory(prefix='pahn-window-art-') as directory:
        for page, name in WINDOWS.items():
            source, runtime = SOURCE / (name + '.png'), RUNTIME / (name + '.blp')
            source_hash = sha256(ROOT / source)
            old = cached.get(page, {})
            edge = texture_size(page)
            if (old.get('source') == source.as_posix() and old.get('runtime') == runtime.as_posix()
                    and old.get('texture', {}).get('width') == edge
                    and old.get('source_sha256') == source_hash and (ROOT / runtime).is_file()
                    and old.get('runtime_sha256') == sha256(ROOT / runtime)):
                check_blp((ROOT / runtime).read_bytes(), edge)
                assets.append(old)
                print(f'{page}: approved encoded texture retained', flush=True)
                continue
            info = encode_texture(ROOT / source, ROOT / runtime, Path(directory), edge)
            assets.append({'page': page, 'source': source.as_posix(), 'source_sha256': source_hash,
                           'runtime': runtime.as_posix(), 'runtime_sha256': sha256(ROOT / runtime),
                           'texture': info})
            print(f'{page}: {info["file_bytes"]:,} bytes, {info["mip_levels"]} mip levels', flush=True)
    manifest = {'schema_version': 1, 'kind': 'original-ai-generated-window-backgrounds',
                'generator': 'built-in image_gen', 'original_set_date': '2026-11-29',
                'prompts': (SOURCE / 'prompts.json').as_posix(),
                'runtime_format': 'BLP2-DXT1', 'assets': assets}
    (ROOT / MANIFEST).write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--build', action='store_true')
    args = parser.parse_args()
    if args.build:
        build_assets()
    manifest, _ = validate_assets()
    print(f'{len(manifest["assets"])} window backgrounds validated; originals stay outside the install folder.')
