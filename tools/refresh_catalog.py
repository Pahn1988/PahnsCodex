"""Reconcile the shipped catalog with Forever DB2. Only pinned exports may be written."""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import import_item_filters as items
import import_recipe_categories as categories
import import_recipe_icons as icons
import import_profession_data as professions
import import_zone_sources as zones
from forever_tables import CATALOG_BUILD as BUILD
from import_profession_data import forever_recipe_ids, recipe_links
from import_recipe_icons import records

MANIFEST = json.loads((items.ROOT / 'tools/recipe_additions.json').read_text(encoding='utf-8'))
INPUTS = MANIFEST['clientInputs']


def fetch(url):
    return subprocess.check_output(['curl', '--fail', '--silent', '--show-error', '--location',
                                    '--proto', '=https', '--compressed', '--retry', '2',
                                    '--max-time', '60', url])


def latest_build(builds):
    versions = [row['version'] for row in builds['wowf'] if row['product'] == 'wowf'
                and not row['is_bgdl'] and re.fullmatch(r'\d+\.\d+\.\d+\.\d+', row['version'])]
    return max(versions, key=lambda version: tuple(map(int, version.split('.'))))


def download(directory, version):
    def get(table):
        url = INPUTS[table]['url'].replace('build=' + BUILD, 'build=' + version)
        (directory / (table + '.csv')).write_bytes(fetch(url))
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(get, INPUTS))


def verify(tables, version):
    for table, facts in INPUTS.items():
        data = (tables / (table + '.csv')).read_bytes()
        digest = hashlib.sha256(data).hexdigest()
        if digest != facts['sha256']:
            if version == BUILD:
                raise ValueError(f'Unexpected {table} export for {BUILD}')
            print(f'Changed table: {table} {digest}')


def check_recipes(tables, recipes, allowed):
    """Match actual links, including alternate scrolls, before selecting any source."""
    scrolls, products = recipe_links(tables, recipes, records)
    for language, table in [('enUS', 'SpellName'), ('deDE', 'SpellName-deDE')]:
        names = {int(r['ID']): r['Name_lang'] for r in records(tables, table)}
        for spell, recipe in recipes.items():
            if names.get(spell) != recipe.names[language]:
                raise ValueError(f'Review {language} name for recipe {spell}')
    sparse = {int(r['ID']): r for r in records(tables, 'ItemSparse')}
    parents = {int(r['ID']): int(r['ParentSkillLineID']) for r in records(tables, 'SkillLine')}
    taught = crafted = 0
    for spell, recipe in recipes.items():
        if (spell, recipe.professionID) not in allowed:
            raise ValueError(f'Review Forever profession for recipe {spell}')
        if recipe.craftedItemID:
            if products[spell] != {recipe.craftedItemID}:
                raise ValueError(f'Review product for recipe {spell}')
            crafted += 1
        if recipe.itemID:
            if recipe.itemID not in scrolls[spell]:
                raise ValueError(f'Review teaching item for recipe {spell}')
            taught += 1
            row = sparse.get(recipe.itemID)
            if row:
                skill = int(row['RequiredSkill'])
                if (parents.get(skill) or skill) != recipe.professionID or int(row['RequiredSkillRank']) != (recipe.requiredSkill or 0):
                    raise ValueError(f'Review requirement for recipe {spell}, item {recipe.itemID}')
        for source in recipe.sources.values():
            if source.startItemID:
                letter = sparse[source.startItemID]
                if int(letter['StartQuestID']) != source.sourceID or letter['Display_lang'] != source.name:
                    raise ValueError(f'Review quest starter {source.startItemID}')
    print(f'{len(recipes)} recipes, {taught} teaching items, {crafted} crafted outputs verified.')


def compare_release(tables, version, write=False):
    if write and version != BUILD:
        raise ValueError('New builds require review before writing')
    verify(tables, version)
    pc = items.load_catalog(with_filters=True)
    recipes = dict(pc.ProfessionData.recipes.items())
    allowed = forever_recipe_ids(tables, records)
    print(f'Forever {version}: {len(allowed)} profession entries. Only confirmed sources are listed.')
    check_recipes(tables, recipes, allowed)
    generated = {
        'ZoneSources.lua': zones.build(),
        'RecipeIcons.lua': icons.build(tables),
        'RecipeCategories.lua': categories.build(tables, allowed),
        'ItemFilters.lua': items.build(tables, records),
    }
    if version == BUILD:
        generated['Professions.lua'] = professions.refresh(tables, items.ADDON / 'Data/Professions.lua')
    changed = [name for name, body in generated.items()
               if (items.ADDON / 'Data' / name).read_text(encoding='utf-8') != body]
    if changed and not write:
        raise ValueError('Review changes in ' + ', '.join(changed))
    for name in changed:
        (items.ADDON / 'Data' / name).write_text(generated[name], encoding='utf-8')
    print(f'{len(list(pc.ItemFacts.keys()))} item IDs checked. Updated {len(changed)} files.')


def compare_new_build(old, new):
    # Source evidence is separate. A client row alone never unlocks a recipe.
    # Spells can have skill entries long before their items and scrolls ship.
    def links(path):
        spells = {spell for spell, _ in forever_recipe_ids(path, records)}
        scrolls, products = recipe_links(path, spells, records)
        return {spell: (sorted(scrolls.get(spell, ())), sorted(products.get(spell, ())))
                for spell in spells}
    before, after = links(old), links(new)
    for spell in sorted(before.keys() | after.keys()):
        if before.get(spell) != after.get(spell):
            print(f'Recipe {spell} (teaching items, products): {before.get(spell)} -> {after.get(spell)}')
    pc = items.load_catalog(with_filters=True)
    ids = set(pc.ItemFacts.keys()) | {r.itemID for r in pc.ProfessionData.recipes.values() if r.itemID}
    def subset(directory):
        return {int(row['ID']): row for row in records(directory, 'ItemSparse') if int(row['ID']) in ids}
    base, current = subset(old), subset(new)
    for item in sorted(base.keys() | current.keys()):
        if item not in base:
            print(f'Item {item}: new ItemSparse row')
        elif item not in current:
            print(f'Item {item}: no longer in ItemSparse')
        elif base[item] != current[item]:
            fields = [k for k in current[item] if base[item].get(k) != current[item][k]]
            print(f'Item {item}: {", ".join(fields)}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tables', nargs='?', type=Path, help='Local export directory. Omit to download the pinned CSVs.')
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--write', action='store_true', help='Refresh generated data from the verified build.')
    modes.add_argument('--latest', action='store_true', help='Also compare the latest published wowf build, read-only.')
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        tables = args.tables or Path(temp)
        if not args.tables:
            download(tables, BUILD)
        compare_release(tables, BUILD, args.write)
        if args.latest:
            latest = latest_build(json.loads(fetch('https://wago.tools/api/builds')))
            if latest != BUILD:
                print(f'::warning::Review Forever {latest}. The packaged catalog uses {BUILD}.', flush=True)
                candidate = Path(temp) / latest
                candidate.mkdir()
                download(candidate, latest)
                compare_new_build(tables, candidate)
                compare_release(candidate, latest)


if __name__ == '__main__':
    main()
