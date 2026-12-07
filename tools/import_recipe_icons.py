#!/usr/bin/env python3
"""Rebuild recipe icons from the WoW Forever 1.60.1.71309 DB2 CSV exports."""
import argparse
import csv
from pathlib import Path

from lupa.lua51 import LuaRuntime


ROOT = Path(__file__).resolve().parents[1]
BUILD = "1.60.1.71309"
PLACEHOLDERS = {134400, 136235}  # INV_Misc_QuestionMark and Temp


def records(directory, table):
    with (directory / f"{table}.csv").open(encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream)


def icon(value):
    value = int(value)
    return value if value > 0 and value not in PLACEHOLDERS else None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tables", type=Path, help="directory with Item, ItemAppearance, ItemModifiedAppearance and SpellMisc CSVs")
    parser.add_argument("--output", type=Path, default=ROOT / "PahnsCodex/Data/RecipeIcons.lua")
    args = parser.parse_args()
    items = {int(r["ID"]): icon(r["IconFileDataID"]) for r in records(args.tables, "Item")}
    appearances = {int(r["ID"]): icon(r["DefaultIconFileDataID"]) for r in records(args.tables, "ItemAppearance")}
    base_appearances = {}
    for r in records(args.tables, "ItemModifiedAppearance"):
        if int(r["ItemAppearanceModifierID"]) == 0 and int(r["OrderIndex"]) == 0:
            item = int(r["ItemID"])
            artwork = appearances.get(int(r["ItemAppearanceID"]))
            if artwork and base_appearances.setdefault(item, artwork) != artwork:
                raise ValueError(f"Ambiguous default appearance for item {item}")
    spells = {int(r["SpellID"]): icon(r["SpellIconFileDataID"]) for r in records(args.tables, "SpellMisc")
              if int(r["DifficultyID"]) == 0}
    lua = LuaRuntime(unpack_returned_tuples=True)
    pc = lua.table()
    lua.execute("return assert(loadfile(...))", str(ROOT / "PahnsCodex/Data/Professions.lua"))("PahnsCodex", pc)
    lines = [f"-- Generated from the WoW Forever {BUILD} client tables by tools/import_recipe_icons.py.",
             "-- Only client texture file IDs are stored here. See ThirdParty/Notices/NOTICE-Data.md.",
             "local _, PC = ...", "PC.ProfessionData.recipeIcons = {"]
    for spell, recipe in sorted(pc.ProfessionData.recipes.items()):
        product = recipe.craftedItemID
        if product:
            artwork = items.get(product) or base_appearances.get(product)
        else:
            artwork = spells.get(spell) or items.get(recipe.itemID)
        if not artwork:
            raise ValueError(f"Missing artwork for recipe {spell}, product {product}")
        lines.append(f"    [{spell}] = {artwork},")
    args.output.write_text("\n".join([*lines, "}", ""]), encoding="utf-8")


if __name__ == "__main__":
    main()
