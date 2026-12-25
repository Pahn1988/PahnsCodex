"""Reconcile the shipped catalog with Forever DB2. Only pinned exports may be written."""
import argparse
import hashlib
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
from forever_tables import CATALOG, CATALOG_BUILD as BUILD
from import_profession_data import forever_recipe_ids, recipe_links
from import_recipe_icons import records

INPUTS = CATALOG['clientInputs']


def fetch(url):
    return subprocess.check_output(['curl', '--fail', '--silent', '--show-error', '--location',
                                    '--proto', '=https', '--compressed', '--retry', '2',
                                    '--max-time', '60', url])


def latest_build(versions):
    # The wowf versions endpoint lists live regions only. Refuse an inconsistent EU row.
    for line in versions.decode('utf-8-sig').splitlines():
        fields = line.split('|')
        if len(fields) >= 6 and fields[0] == 'eu':
            version = fields[5]
            if re.fullmatch(r'\d+\.\d+\.\d+\.\d+', version) and version.split('.')[-1] == fields[4]:
                return version
    raise ValueError('Missing live EU build for WoW Forever')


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


def check_recipes(tables, recipes, allowed, scrolls, products):
    """Match actual links, including alternate scrolls, before selecting any source."""
    names_by_locale = professions.recipe_names(tables, recipes, records)
    for language, names in names_by_locale.items():
        for spell, recipe in recipes.items():
            if names.get(spell) != recipe.names[language]:
                raise ValueError(f'Review {language} name for recipe {spell}')
    starters = [s for r in recipes.values() for s in r.sources.values() if s.startItemID]
    requirements, letters = professions.recipe_requirements(tables, scrolls, records, {s.startItemID for s in starters})
    for source in starters:
        if letters.get(source.startItemID) != (source.sourceID, source.name):
            raise ValueError(f'Review quest starter {source.startItemID}')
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
            rank = requirements.get(recipe.itemID)
            if rank and rank != (recipe.professionID, recipe.requiredSkill or 0):
                raise ValueError(f'Review requirement for recipe {spell}, item {recipe.itemID}')
    print(f'{len(recipes)} recipes, {taught} teaching items, {crafted} crafted outputs verified.')
    return requirements, names_by_locale


def compare_release(tables, version, write=False, previous=None):
    if write and version != BUILD:
        raise ValueError('New builds require review before writing')
    verify(tables, version)
    if previous is None:
        pc = items.load_catalog(with_filters=True)
    else:
        old, pc, before = previous
    recipes = dict(pc.ProfessionData.recipes.items())
    allowed = forever_recipe_ids(tables, records)
    print(f'Forever {version}: {len(allowed)} profession entries. Only confirmed sources are listed.')
    # Include unlisted spells in the comparison without adding unconfirmed sources.
    spells = {spell for spell, _ in allowed}
    scrolls, products = recipe_links(tables, spells, records)
    links = {s: (sorted(scrolls.get(s, ())), sorted(products.get(s, ()))) for s in spells}
    if previous is not None:
        compare_new_build(old, tables, pc, before, links)
    requirements, names = check_recipes(tables, recipes, allowed, scrolls, products)
    generated = {
        'RecipeIcons.lua': icons.build(tables, recipes=recipes),
        'RecipeCategories.lua': categories.build(tables, allowed, recipes),
        'ItemFilters.lua': items.build(tables, records, pc),
    }
    if version == BUILD:
        generated['ZoneSources.lua'] = zones.build()
        generated['Professions.lua'] = professions.refresh(
            items.ADDON / 'Data/Professions.lua', scrolls, products, requirements, names, tables)
    changed = [name for name, body in generated.items()
               if (items.ADDON / 'Data' / name).read_text(encoding='utf-8') != body]
    if changed and not write:
        raise ValueError('Review changes in ' + ', '.join(changed))
    for name in changed:
        (items.ADDON / 'Data' / name).write_text(generated[name], encoding='utf-8')
    print(f'{len(list(pc.ItemFacts.keys()))} item IDs checked. Updated {len(changed)} files.')
    return tables, pc, links


def compare_new_build(old, new, pc, before, after):
    for spell in sorted(before.keys() | after.keys()):
        if before.get(spell) != after.get(spell):
            print(f'Recipe {spell} (teaching items, products): {before.get(spell)} -> {after.get(spell)}')
    ids = set(pc.ItemFacts.keys()) | {r.itemID for r in pc.ProfessionData.recipes.values() if r.itemID}
    base = {int(row['ID']): row for row in records(old, 'ItemSparse') if int(row['ID']) in ids}
    for row in records(new, 'ItemSparse'):
        item = int(row['ID'])
        if item not in ids:
            continue
        prior = base.pop(item, None)
        if prior is None:
            print(f'Item {item}: new ItemSparse row')
        elif prior != row:
            fields = sorted(k for k in prior.keys() | row.keys() if prior.get(k) != row.get(k))
            print(f'Item {item}: {", ".join(fields)}')
    for item in sorted(base):
        print(f'Item {item}: no longer in ItemSparse')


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
        previous = compare_release(tables, BUILD, args.write)
        if args.latest:
            latest = latest_build(fetch('https://us.version.battle.net/v2/products/wowf/versions'))
            if latest != BUILD:
                print(f'::warning::Review Forever {latest}. The packaged catalog uses {BUILD}.', flush=True)
                candidate = Path(temp) / latest
                candidate.mkdir()
                download(candidate, latest)
                compare_release(candidate, latest, previous=previous)


if __name__ == '__main__':
    main()
