#!/usr/bin/env python3
"""Create release ZIPs. Use --install-only to skip the source archive."""
from argparse import ArgumentParser
from hashlib import sha256
from pathlib import Path
from struct import pack
from zipfile import ZipFile, ZIP_DEFLATED
import re
from class_background_assets import validate_assets
from window_background_assets import validate_assets as validate_window_assets
from navigation_assets import validate_assets as validate_navigation_assets

parser = ArgumentParser(description=__doc__)
parser.add_argument('--install-only', action='store_true')
args = parser.parse_args()

ROOT = Path(__file__).resolve().parents[1]
addon = ROOT / 'PahnsCodex'
toc = (addon / 'PahnsCodex.toc').read_text(encoding='utf-8')
version = re.search(r'^## Version:\s*(.+)$', toc, re.M).group(1).strip()
core_version = re.search(r'^PC\.version\s*=\s*"([^"]+)"', (addon / 'Core/Core.lua').read_text(encoding='utf-8'), re.M)
if not core_version or core_version.group(1) != version:
    raise SystemExit('Core and manifest versions differ')
manifest = [line.strip().replace('\\', '/') for line in toc.splitlines()
            if line.strip() and not line.startswith('#')]
for entry in manifest:
    path = (addon / entry).resolve()
    if not path.is_relative_to(addon.resolve()) or not path.is_file():
        raise SystemExit(f'Missing manifest file: {entry}')
excluded = {'.git', '__pycache__'}
image_extensions = {'.blp', '.dds', '.jpg', '.jpeg', '.png', '.tga', '.webp'}
files = [path for path in sorted(ROOT.rglob('*'))
         if path.is_file() and not any(part in excluded for part in path.relative_to(ROOT).parts)]
artwork, allowed_images = validate_assets(ROOT)
window_artwork, window_images = validate_window_assets(ROOT)
allowed_images.update(window_images)
navigation_artwork,navigation_images=validate_navigation_assets(ROOT)
allowed_images.update(navigation_images)
for name, digest in [
    ('artwork/biomes/BiomeIcons.png', '8c7e41adb34fd2d8d7940a61e312c6dea63862ee8366b3c8489dd6d6fc6a6002'),
    ('PahnsCodex/Media/BiomeIcons.blp', '2c765cc693690afa408d3fb634edff8097407699647fcbb20c34687ef6bfb16d'),
    ('artwork/launcher/MinimapButton.png', '29c1c28833b5bdb54e68273e7cb0e2d6b7535fbf94b6901e9f82590a00041f73'),
    ('PahnsCodex/Media/MinimapButton.blp', 'ef5cadd58e945a9454d8bfcac1b0d9e48b96b900c08e372a80e642bf70590d31'),
]:
    asset = ROOT / name
    raw = asset.read_bytes()
    if sha256(raw).hexdigest() != digest:
        raise SystemExit(f'Artwork mismatch: {name}')
    if asset.name == 'MinimapButton.blp':
        # The small launcher has one prefiltered DXT5 level with alpha.
        header = pack('<4sI4BIII60xI60x1024x', b'BLP2', 1, 2, 8, 7, 0, 128, 128, 1172, 128**2)
        if not raw.startswith(header) or len(raw) != len(header) + 128**2:
            raise SystemExit('Invalid minimap texture')
    allowed_images.add(asset.resolve())
unexpected_images = [path for path in files if path.suffix.lower() in image_extensions
                     and path.resolve() not in allowed_images]
if unexpected_images:
    raise SystemExit('Unapproved image asset: ' + unexpected_images[0].relative_to(ROOT).as_posix())
for required in ('PahnsCodex/LICENSE', 'PahnsCodex/ThirdParty/Licenses/PahnsCodex-original-MIT.txt',
                 'PahnsCodex/ThirdParty/Licenses/MapUtils-LICENSE.txt', 'PahnsCodex/ThirdParty/Notices/NOTICE-Navigation.md',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-Zones.md', 'tools/import_zone_levels.py',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-Journal.md', 'tools/import_journal_data.py', 'tools/reference_journal.lua',
                 'tools/check.py', 'tools/import_dungeon_data.py',
                 'PahnsCodex/Data/GuideArt.lua', 'PahnsCodex/Core/Launcher.lua',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-GuideArt.md', 'PahnsCodex/ThirdParty/Licenses/ClassicDB-LICENSE.txt',
                 'tools/import_guide_art.py', 'tools/guide_art_manifest.json',
                 'tools/class_background_manifest.json', 'tools/class_background_assets.py',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-ClassArt.md', 'artwork/class-backgrounds/prompts.json',
                 'artwork/class-backgrounds/selected-beta11.json',
                 'PahnsCodex/Core/Backgrounds.lua', 'tools/window_background_assets.py',
                 'tools/window_background_manifest.json', 'artwork/window-backgrounds/prompts.json',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-WindowArt.md', 'tools/reference_forever_npcs.lua',
                 'tools/import_forever_npc_data.py', 'tools/forever_npc_manifest.json',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-ForeverNPCs.md', 'PahnsCodex/Data/Wowhead.lua',
                 'tools/import_wowhead_supplement.py', 'tools/wowhead_supplement_manifest.json',
                 'tools/wowhead_supplement_facts.json', 'PahnsCodex/ThirdParty/Notices/NOTICE-Wowhead.md'):
    if not (ROOT / required).is_file():
        raise SystemExit(f'Missing source distribution file: {required}')
for required in ('PahnsCodex/Quests/Availability.lua','PahnsCodex/ThirdParty/Notices/NOTICE-Availability.md',
                 'tools/native_loading_art_manifest.json'):
    if not (ROOT / required).is_file():
        raise SystemExit(f'Missing Beta 15 source distribution file: {required}')
for required in ('PahnsCodex/Quests/QuestPoints.lua', 'PahnsCodex/Data/GuideSupplement.lua',
                 'tools/quest_point_storage.py', 'tools/reference_quests.lua',
                 'tools/import_guide_supplement.py', 'tools/guide_supplement_facts.json',
                 'tools/guide_supplement_manifest.json', 'tests/test_guide_supplement.py',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-GuideSupplement.md',
                 'docs/GUIDE_AUDIT_BETA20.md'):
    if not (ROOT / required).is_file():
        raise SystemExit(f'Missing confirmed-data source distribution file: {required}')
for required in ('PahnsCodex/Data/FishingVerified.lua', 'tools/import_fishing_verified.py',
                 'tools/fishing_verified_facts.json', 'tools/fishing_verified_manifest.json',
                 'tools/zone_level_review.json', 'tools/raid_loot_review.json',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-Fishing-Verified.md',
                 'docs/GUIDE_AUDIT_BETA21.md'):
    if not (ROOT / required).is_file():
        raise SystemExit(f'Missing source-verification source distribution file: {required}')
for required in ('PahnsCodex/Data/ZoneSources.lua', 'tools/import_zone_sources.py',
                 'tools/zone_source_facts.json', 'tools/zone_source_manifest.json',
                 'tools/audit_zone_layers.py', 'tools/zone_layers_review.json',
                 'tests/test_zone_sources.py', 'tests/test_zone_layers.py',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-ZoneSources.md'):
    if not (ROOT / required).is_file():
        raise SystemExit('Missing zone-source distribution file: ' + required)

for required in ('PahnsCodex/Data/ProfessionRanks.lua', 'PahnsCodex/Professions/ProfessionRanks.lua',
                 'tools/import_profession_ranks.py', 'tools/profession_rank_facts.json',
                 'tools/profession_rank_manifest.json', 'tests/test_profession_ranks.lua',
                 'tests/test_profession_rank_ui.lua', 'tests/test_profession_rank_data.py',
                 'PahnsCodex/ThirdParty/Notices/NOTICE-ProfessionRanks.md'):
    if not (ROOT / required).is_file():
        raise SystemExit('Missing profession-rank distribution file: ' + required)

output = ROOT.parent / 'deliverables'
output.mkdir(exist_ok=True)
install = output / f'PahnsCodex_{version}.zip'
source = output / f'PahnsCodex_Source_{version}.zip'

with ZipFile(install, 'w', ZIP_DEFLATED) as archive:
    for path in files:
        if path.is_relative_to(addon):
            archive.write(path, path.relative_to(ROOT))
packages = [install]
if not args.install_only:
    with ZipFile(source, 'w', ZIP_DEFLATED) as archive:
        for path in files:
            archive.write(path, Path('PahnsCodex-project') / path.relative_to(ROOT))
    packages.append(source)
for path in packages:
    with ZipFile(path) as archive:
        prefix = 'PahnsCodex/' if path == install else 'PahnsCodex-project/'
        if not all(name.startswith(prefix) and '..' not in Path(name).parts for name in archive.namelist()):
            raise SystemExit(f'Invalid ZIP structure: {path.name}')
        for entry in manifest:
            archive.getinfo(prefix + ('' if path == install else 'PahnsCodex/') + entry)
        failed = archive.testzip()
        if failed:
            raise SystemExit(f'Invalid ZIP member: {failed}')
    print(f'{path} ({path.stat().st_size} bytes)')
