#!/usr/bin/env python3
"""Compile Forever client data and the MIT ProfessionDB/QuestDB releases.

This evaluates only the release's declarative Data/*.lua into a capture object;
no addon bootstrap, bundled library, version checker, SQL or game code is copied.
Requires lupa (Lua 5.1). Historical acquisition facts retain their donor marker.
See ThirdParty/Notices/NOTICE-Data.md for the client and source snapshots.
"""
from __future__ import annotations

import argparse
from collections import defaultdict
import json
from pathlib import Path

from lupa.lua51 import LuaRuntime, lua_type

from forever_tables import BUILD as MAP_BUILD, CATALOG, CATALOG_BUILD as BUILD, HASHES, rows as client_rows, world_areas


# Spells with several client scrolls retain the choice from the reviewed
# LibProfessionDB base. Spell 9513 still has both scrolls in the final catalog.
SCROLL_CHOICES = {7153: 5974, 9513: 7678, 16741: 12720, 19068: 15742, 23664: 19216,
                  23665: 19217, 23706: 19329, 25081: 20732, 25082: 20733}
# Keep 2554 out of the base catalogue and leave 7994 to the Wowhead supplement.
EXCLUDED_SCROLLS = {(2334, 2554), (9957, 7994)}
ENCHANTS = {1219579: 274393, 1219580: 274394, 1219587: 274399, 1220624: 274401}


def recipe_links(tables, spells, read):
    """Distinguish creating an item from using one to learn a spell."""
    products, learned = defaultdict(set), defaultdict(set)
    for r in read(tables, "SpellEffect"):
        if int(r["DifficultyID"]):
            continue
        spell = int(r["SpellID"])
        if r["Effect"] == "24" and spell in spells and int(r["EffectItemType"]):
            products[spell].add(int(r["EffectItemType"]))
        elif r["Effect"] == "36" and int(r["EffectTriggerSpell"]) in spells:
            learned[spell].add(int(r["EffectTriggerSpell"]))

    effects = {}
    for r in read(tables, "ItemEffect"):
        spell = int(r["SpellID"])
        if r["TriggerType"] == "6" and spell in spells:
            effects[int(r["ID"])] = {spell}
        elif r["TriggerType"] == "0" and spell in learned:
            effects[int(r["ID"])] = learned[spell]

    candidates = defaultdict(set)
    for r in read(tables, "ItemXItemEffect"):
        for spell in effects.get(int(r["ItemEffectID"]), ()):
            item = int(r["ItemID"])
            candidates[spell].add(item)
    return candidates, products


def recipe_requirements(tables, candidates, read, starters=()):
    """Keep the needed ranks and quest letters, not the entire ItemSparse table."""
    wanted = {item for group in candidates.values() for item in group}
    parents = {int(r["ID"]): int(r["ParentSkillLineID"]) for r in read(tables, "SkillLine")}
    requirements, letters = {}, {}
    for r in read(tables, "ItemSparse"):
        item = int(r["ID"])
        if item in wanted:
            skill = int(r["RequiredSkill"])
            requirements[item] = (parents.get(skill) or skill, int(r["RequiredSkillRank"]))
        if item in starters:
            letters[item] = int(r["StartQuestID"]), r["Display_lang"]
    return requirements, letters


def select_scrolls(spells, candidates, requirements):
    # Apply base-only exclusions without changing links shared with the supplements.
    items = {}
    for spell in spells:
        valid = {item for item in candidates.get(spell, ())
                 if item in requirements and (spell, item) not in EXCLUDED_SCROLLS}
        if not valid:
            continue
        choice = next(iter(valid)) if len(valid) == 1 else SCROLL_CHOICES.get(spell)
        if choice not in valid:
            raise ValueError(f"Review teaching items for {spell}")
        items[spell] = choice
    return items


def recipe_items(tables, spells):
    candidates, products = recipe_links(tables, spells, client_rows)
    requirements, _ = recipe_requirements(tables, candidates, client_rows)
    return select_scrolls(spells, candidates, requirements), requirements, products


def apply_requirements(recipes, requirements):
    """Preserve old ranks for audit and reject any unreviewed difference."""
    changes = []
    ranks = {}
    for spell, record in recipes.items():
        item = record.get("itemID")
        if not item:
            continue
        if item not in requirements:
            raise ValueError(f"Unknown teaching item identity for {spell}")
        skill, rank = requirements[item]
        if skill != record["professionID"]:
            raise ValueError(f"Profession identity changed for {spell}")
        if spell in ENCHANTS:
            if item != ENCHANTS[spell] or skill != 333 or rank != 300:
                raise ValueError(f"Teaching item identity or rank changed for {spell}")
            changes.append({"spellID": spell, "itemID": item, "previousRequiredSkill": 320, "requiredSkill": rank})
        if record.get("requiredSkill") not in ((rank, 320) if spell in ENCHANTS else (rank,)) or record.get("borrowed", {}).get("requiredSkill"):
            raise ValueError(f"Review the existing requirement before replacing spell {spell}")
        ranks[spell] = rank
    if len(changes) != len(ENCHANTS):
        raise ValueError("Missing reviewed Enchanting teaching item")
    for spell, rank in ranks.items():
        recipes[spell]["requiredSkill"] = rank
    for change in changes:
        recipes[change["spellID"]]["requiredSkillProvenance"] = {
            "source": "Blizzard ItemSparse", "clientBuild": BUILD,
            "itemID": change["itemID"], "reference": True,
            "previousRequiredSkill": 320, "previousClientBuild": "1.60.1.70938",
        }
    return {"name": "Blizzard ItemSparse", "clientBuild": BUILD,
            "url": "https://wago.tools/db2/ItemSparse?build=" + BUILD,
            "sha256": {k: HASHES[k] for k in ("ItemSparse", "ItemEffect", "ItemXItemEffect", "SpellEffect", "SkillLine")},
            "requirements": sorted(changes, key=lambda x: x["spellID"]),
            "meaning": "Learning requirements for the four corrected Enchanting formulas"}


def recipe_names(tables, spells, read):
    return {locale: {int(r["ID"]): r["Name_lang"] for r in read(tables, table) if int(r["ID"]) in spells}
            for locale, table in (("enUS", "SpellName"), ("deDE", "SpellName-deDE"))}


def apply_client_recipes(recipes, names_by_locale, requirements, products):
    for locale, names in names_by_locale.items():
        for spell, record in recipes.items():
            if not names.get(spell):
                raise ValueError(f"Missing {locale} name for {spell}")
            record.setdefault("names", {})[locale] = names[spell]
    for spell, record in recipes.items():
        if spell in products:
            if len(products[spell]) != 1:
                raise ValueError(f"Review crafted items for {spell}")
            record["craftedItemID"] = next(iter(products[spell]))
    if sum("craftedItemID" in r for r in recipes.values()) != 1824 or sum("itemID" in r for r in recipes.values()) != 1500:
        raise ValueError("Unexpected product or teaching item coverage")
    # The supplement adds plans 7994. Its item requirement takes precedence
    # over the crafting spell's learned-at value.
    if 7994 not in requirements or requirements[7994][0] != recipes[9957]["professionID"]:
        raise ValueError("Check Orcish War Leggings profession")
    recipes[9957]["requiredSkill"] = requirements[7994][1]
    return apply_requirements(recipes, requirements)


def plain(value):
    if lua_type(value) == "table":
        return {plain(k): plain(v) for k, v in value.items()}
    return value


def lua(value):
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return str(value)
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=False).replace("\\u001f", "\\031")
    if isinstance(value, (list, tuple)):
        return "{" + ",".join(lua(v) for v in value) + "}"
    return "{" + ",".join("[" + lua(k) + "]=" + lua(v) for k, v in sorted(value.items(), key=lambda p: (str(type(p[0])), p[0]))) + "}"


def read_release(methods: list[str], files: list[Path]):
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute("captured={}; lib={}; function LibStub() return lib end; function GetLocale() return 'enUS' end; function lib:IsGameVersion() return true end; function lib:WantsLocale() return true end")
    for method in methods:
        runtime.execute("function lib:" + method + "(...) local a={...}; local r=captured['" + method + "'] or {}; captured['" + method + "']=r; r[#r+1]=a end")
    for file in files:
        runtime.execute(file.read_text(encoding="utf-8-sig"))
    return plain(runtime.globals().captured)


def calls(captured, name):
    return [v for _, v in sorted(captured.get(name, {}).items())]


def forever_recipe_ids(tables: Path, read=None) -> set[tuple[int, int]]:
    """Match the actual profession category and skill line, never a spell ID range."""
    read = read or client_rows
    categories = {int(r["ID"]): r for r in read(tables, "TradeSkillCategory")}
    # The twelve Forever profession trees. Separate seasonal trees
    # reuse the same skill lines and must never establish recipe membership.
    roots = {i: int(categories[i]["SkillLineID"]) for i in range(2424, 2436)}
    books = {(3413, 185), (7732, 356), (7924, 129)}
    result = set()
    for row in read(tables, "SkillLineAbility"):
        spell, skill = int(row["Spell"]), int(row["SkillLine"])
        category = int(row["TradeSkillCategoryID"])
        # These two seasonal leftovers also have ordinary category entries.
        if spell in (424641, 470349):
            continue
        if not category:
            if (spell, skill) in books:
                result.add((spell, skill))
            continue
        parent = int(categories[category]["ParentTradeSkillCategoryID"])
        if roots.get(parent) == skill:
            result.add((spell, skill))
    for spell, recipe in CATALOG["recipes"].items():
        if (int(spell), recipe["professionID"]) not in result:
            raise ValueError(f"Unmatched Forever recipe addition {spell}")
    return result


def filter_forever_recipes(recipes: dict, tables: Path) -> None:
    allowed = forever_recipe_ids(tables)
    for spell, recipe in list(recipes.items()):
        if (spell, recipe["professionID"]) not in allowed:
            del recipes[spell]


def retain_confirmed_recipes(recipes: dict, sources: dict) -> set[int]:
    """Apply the shipped evidence before export, without scanning at login."""
    from import_quest_data import pooled_catalog
    folder = Path(__file__).resolve().parents[1] / "PahnsCodex/Data"
    vm = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    pc = vm.eval("{Data={Quests={}}}")
    # Joining the real supplements on a copy keeps their changes out of the
    # base tables. ZoneSources also supplies two current client recipes.
    base = {"recipes": recipes, "sources": sources}
    vm.execute(pooled_catalog({"ProfessionData": base}, namespace="PC"), "PahnsCodex", pc)
    for name in ("Wowhead", "ZoneSources", "ProfessionRanks", "RecipeSources"):
        vm.execute((folder / (name + ".lua")).read_text(encoding="utf-8"), "PahnsCodex", pc)
    merged = pc.ProfessionData.recipes
    keep = {spell for spell, row in merged.items()
            if row.autoTaught or row.worldDrop or (row.dropAreas and len(row.dropAreas))
            or any(ref.confirmed and not ref.reference for ref in row.sources.values())}
    keep.update(spell for spell, row in merged.items() if row.craftedBy in keep)
    if set(merged.keys()) - recipes.keys() - keep:
        raise ValueError("A supplemental recipe lacks a confirmed learning method")
    excluded = recipes.keys() - keep
    for spell in excluded:
        del recipes[spell]
    prefixes = {"container": "item", "quest": "quest", "object": "object"}
    used = {f"{prefixes.get(ref.kind, 'npc')}:{ref.sourceID}"
            for spell in keep for ref in merged[spell].sources.values()}
    for key in sources.keys() - used:
        del sources[key]
    return excluded


def apply_client_training(training, tables):
    """Spell levels are not always the class trainer's purchase requirements."""
    levels = {int(r["SpellID"]): int(r["SpellLevel"]) for r in client_rows(tables, "SpellLevels")
              if r["DifficultyID"] == "0"}
    # Class-specific ranks, pet training and weapon/armor proficiencies.
    exceptions = {3127, 1804, 4187, 24545, 24507, 674, 750, 8737}
    for spells in training.values():
        for spell, row in spells.items():
            if not row.get("requiredLevel") or spell in exceptions:
                continue
            if levels.get(spell) != row["requiredLevel"]:
                raise ValueError(f"Review trainer level for spell {spell}")
            row["requiredLevel"] = levels[spell]

    # The same spell name can refer to different mounts. Keep the existing
    # Human and Dwarf hints, including their recorded quest areas.
    paladin = training["PALADIN"]
    mounts = {int(r["PlayerConditionID"]): int(r["SourceSpellID"]) for r in client_rows(tables, "Mount")
              if int(r["SourceSpellID"]) in (13819, 23214, 1279399, 1296534)}
    if len(mounts) != 4:
        raise ValueError("Missing Paladin mount")
    for condition in client_rows(tables, "PlayerCondition"):
        spell = mounts.pop(int(condition["ID"]), None)
        if not spell:
            continue
        level, quest = levels[spell], int(condition["PrevQuestID_0"])
        if condition["ClassMask"] != "2" or not quest:
            raise ValueError(f"Review mount condition for spell {spell}")
        if condition["RaceMasks_0"] == "5" and spell in (13819, 23214):
            paladin[spell]["faction"] = "Alliance"
        elif condition["RaceMasks_0"] == "16" and spell in (1279399, 1296534):
            paladin[spell] = {"id": spell, "race": 5, "requiredLevel": level,
                              "questHints": [{"quests": [quest], "level": level}]}
        else:
            raise ValueError(f"Review mount races for spell {spell}")
    if mounts:
        raise ValueError("Missing Paladin mount conditions")


def render(result):
    from import_quest_data import pooled_catalog
    comments = ["-- Generated by tools/import_profession_data.py; do not edit.",
                "-- MIT: LibProfessionDB/LibQuestDB, Copyright (c) 2026 Pimptasty;",
                "-- WhatsTraining, Copyright (c) 2019. See ThirdParty/Notices/NOTICE-Data.md and exact licenses.",
                f"-- Recipes, training levels and Forsaken mounts: Blizzard Forever {BUILD}.",
                f"-- Zone maps: Blizzard Forever {MAP_BUILD}.",
                "-- Other client recipe facts build 1.60.1.70938; acquisition/spawns marked ClassicReference",
                "-- are historical references, not verified Forever availability. Capture points approximate."]
    return pooled_catalog({"ProfessionData": result}, namespace="PC", preamble=comments)


def refresh(path, scrolls, products, requirements, names, tables):
    """Reuse reviewed sources and trainer data. Rebuild recipe facts from DB2."""
    from import_quest_data import generated_catalog
    result = generated_catalog(path, "PC")["ProfessionData"]
    recipes = result["recipes"]
    if recipes.keys() & {int(s) for s in CATALOG["recipes"]}:
        raise ValueError("Recipe addition already exists in base catalog")
    links = select_scrolls(recipes, scrolls, requirements)
    for spell, recipe in recipes.items():
        # A changed scroll can also invalidate a vendor, quest or drop source.
        if links.get(spell) != recipe.get("itemID"):
            raise ValueError(f"Review teaching item and sources for {spell}")
        if spell in links:
            recipe["itemID"] = links[spell]
        if recipe.get("craftedItemID") and spell not in products:
            raise ValueError(f"Missing create-item effect for {spell}")
    result["supplements"]["recipeRequirements"] = apply_client_recipes(recipes, names, requirements, products)
    apply_client_training(result["training"], tables)
    return render(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--client-tables", type=Path, required=True,
                        help="Forever DB2 CSVs listed in NOTICE-Data.md")
    parser.add_argument("--profession-db", type=Path, required=True)
    parser.add_argument("--quest-db", type=Path, required=True)
    parser.add_argument("--whats-training", type=Path, required=True)
    parser.add_argument("--output", type=Path, default=Path("PahnsCodex/Data/Professions.lua"))
    args = parser.parse_args()
    p, q = args.profession_db, args.quest_db
    core = p / "Data/Forever/_core"
    professions = ("Alchemy", "Blacksmithing", "Cooking", "Enchanting", "Engineering", "Firstaid",
                   "Fishing", "Herbalism", "Leatherworking", "Mining", "Skinning", "Tailoring")
    source_files = ("AcquireMethods", "Sources", "SourceNames", "VendorSources", "HiddenRecipes")
    methods = ["LoadEnchantsCore", "LoadCore", "LoadBorrowed", "LoadAcquireMethods", "LoadSources",
               "LoadSourceNames", "LoadVendorCosts", "LoadSourceFactions", "LoadHiddenRecipes"]
    data = read_release(methods, [core / f"{name}.lua" for name in professions + source_files])
    recipes, borrowed = {}, {}
    for row in calls(data, "LoadCore"):
        for spell, raw in row[2].items():
            record = {"id": spell, "professionID": row[1], "requiredSkill": raw.get("requiredSkill"), "requiredSpec": raw.get("requiredSpec")}
            record["professionIDs"] = sorted(set(recipes.get(spell, {}).get("professionIDs", []) + [row[1]]))
            recipes[spell] = {k: v for k, v in record.items() if v is not None}
    assert len(recipes) == 2516, f"Upstream recipe count changed: {len(recipes)}"
    filter_forever_recipes(recipes, args.client_tables)
    for row in calls(data, "LoadBorrowed"):
        for spell in row[3].values():
            borrowed.setdefault(spell, {})[row[1]] = row[2]
    items, requirements, products = recipe_items(args.client_tables, recipes)
    source_names, factions, costs, source_sets = {}, {}, {}, {}
    for row in calls(data, "LoadAcquireMethods"):
        for spell, method in row[1].items():
            if spell in recipes:
                recipes[spell]["autoTaught"] = method == 1
    for row in calls(data, "LoadSourceNames"):
        source_names.update(row[1])
    for row in calls(data, "LoadSourceFactions"):
        factions.update(row[1])
    for row in calls(data, "LoadVendorCosts"):
        costs.update(row[1])
    # Keep which exact vendor pairs were seen on Forever, independent of a
    # spell's borrowed general source set. Do not promote the other pairs.
    vendor_only = read_release(methods, [core / "VendorSources.lua"])
    confirmed = set()
    for row in calls(vendor_only, "LoadSources"):
        for spell, raw in row[1].items():
            confirmed.update((spell, npc) for npc in raw.get("v", {}).values())
    for row in calls(data, "LoadSources"):
        for spell, raw in row[1].items():
            target = source_sets.setdefault(spell, {})
            for key, values in raw.items():
                if isinstance(values, dict):
                    target.setdefault(key, set()).update(values.values())
                else:
                    target[key] = max(target.get(key, 0), values)
    qcore = q / "Data/Forever/_core"
    qmethods = ["LoadTradeHubs", "LoadNPCSpawns", "LoadObjectSpawns", "LoadNPCs", "LoadNPCText", "LoadObjectText"]
    qfiles = [qcore / x for x in ["NPCSpawns.lua", "ObjectSpawns.lua", "NPCs.lua", "HarvestNPCs.lua"]]
    qfiles += [q / "Data/Forever/enUS" / x for x in ["NPCText.lua", "ObjectText.lua"]]
    qdata = read_release(qmethods, qfiles)
    areas = world_areas(args.client_tables)
    npcs, objects, npc_headers, npc_text, object_text = {}, {}, {}, {}, {}
    for method, dest in [("LoadNPCSpawns", npcs), ("LoadObjectSpawns", objects), ("LoadNPCs", npc_headers)]:
        for row in calls(qdata, method):
            dest.update(row[1])
    for method, dest in [("LoadNPCText", npc_text), ("LoadObjectText", object_text)]:
        for row in calls(qdata, method):
            dest.update(row[2])
    from import_quest_data import map_for_area
    def locations(raw):
        result, seen = [], set()
        for group in (raw or "").split("|"):
            if ":" not in group:
                continue
            area, points = group.split(":", 1)
            map_id = map_for_area(int(area), areas)
            if not map_id:
                continue
            # One actually recorded representative spawn per map. Additional
            # spawn points are not turned into a screen full of duplicate pins.
            for point in points.split(";"):
                x, y = map(int, point.split(","))
                if map_id not in seen and 0 <= x <= 10000 and 0 <= y <= 10000:
                    result.append({"mapID": map_id, "x": x / 10000, "y": y / 10000})
                    seen.add(map_id)
        return result
    kind_map = {"t": "trainer", "v": "vendor", "q": "quest", "c": "container", "d": "drop"}
    sources = {}
    for spell, record in recipes.items():
        if spell in items:
            record["itemID"] = items[spell]
        if spell in borrowed:
            record["borrowed"] = borrowed[spell]
        record["sources"] = []
        for key, kind in kind_map.items():
            values = source_sets.get(spell, {}).get(key, set())
            for source_id in sorted(values):
                is_confirmed = (spell, source_id) in confirmed and kind == "vendor"
                ref = {"kind": kind, "sourceID": source_id, "confirmed": is_confirmed}
                if not is_confirmed:
                    ref["borrowed"] = "Vanilla"
                vendor_cost = costs.get(spell, {}).get(source_id)
                if vendor_cost:
                    ref["cost"] = [v for _, v in sorted(vendor_cost.items())]
                record["sources"].append(ref)
                # ProfessionDB's c ids are OPENABLE ITEMS (e.g. lockboxes),
                # not gameobjects. Joining them to ObjectSpawns would create
                # plausible but false map positions from unrelated ID spaces.
                source_key = ("item:" if kind == "container" else "quest:" if kind == "quest" else "npc:") + str(source_id)
                if source_key not in sources:
                    is_npc = kind in {"trainer", "vendor", "drop"}
                    raw_text = npc_text.get(source_id, "") if is_npc else ""
                    source = {"id": source_id, "name": (raw_text.split("\x1f")[0] or source_names.get(source_id, "")) if is_npc else "", "locations": locations(npcs.get(source_id)) if is_npc else []}
                    if source_id in factions and kind != "container":
                        source["faction"] = factions[source_id]
                    elif kind in {"vendor", "trainer", "drop"}:
                        header = npc_headers.get(source_id, "").split("\x1f")
                        if len(header) > 5 and header[5] in {"A", "H"}:
                            source["faction"] = {"A": "Alliance", "H": "Horde"}[header[5]]
                    source["approximate"] = source_id >= 200000 and kind != "container"
                    source["locationReference"] = "ForeverCapture" if source["approximate"] else "ClassicReference"
                    sources[source_key] = source
        totals = {kind_map[k]: source_sets[spell].get(k + "n", len(v)) for k, v in source_sets.get(spell, {}).items() if k in kind_map}
        if totals:
            record["sourceTotals"] = totals
    # Class trainer roles are a reference layer, never evidence that the
    # player is missing a spell. Actual service availability is read live.
    trainers = {}
    for npc, raw in npc_headers.items():
        fields = raw.split("\x1f")
        if len(fields) >= 9 and fields[7] == "0" and fields[8]:
            trainers[npc] = {"id": npc, "classID": int(fields[8]), "name": npc_text.get(npc, "").split("\x1f")[0], "locations": locations(npcs.get(npc)), "borrowed": "Vanilla"}
            if fields[5] in {"A", "H"}:
                trainers[npc]["faction"] = {"A": "Alliance", "H": "Horde"}[fields[5]]
    runtime = LuaRuntime(unpack_returned_tuples=True)
    runtime.execute("wt={ClassData={}}; function wt.forClass(name) wt.ClassData[name]=wt.ClassData[name] or {}; return wt.ClassData[name] end")
    for class_name in ["Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Shaman", "Mage", "Warlock", "Druid"]:
        file = args.whats_training / "Classes/Camelot" / (class_name + ".lua")
        runtime.execute("assert(loadstring(...))('PahnsCodex',wt)", file.read_text(encoding="utf-8-sig"))
    runtime.execute("assert(loadstring(...))('PahnsCodex',wt)", (args.whats_training / "Classes/Camelot/QuestSpells.lua").read_text(encoding="utf-8-sig"))
    class_data, quest_spells = plain(runtime.globals().wt.ClassData), plain(runtime.globals().wt.QuestSpells)
    training, overrides = {}, {}
    for class_token, raw in class_data.items():
        training[class_token] = {}
        for level, rows in raw.get("spellsByLevel", {}).items():
            for row in rows.values():
                entry = dict(row)
                entry["requiredLevel"] = level
                if "requiredIds" in entry:
                    entry["requiredIds"] = [v for _, v in sorted(entry["requiredIds"].items())]
                training[class_token][entry["id"]] = entry
        overrides[class_token] = [[v for _, v in sorted(group.items())] for _, group in sorted(raw.get("overriddenGroups", {}).items())]
        for spell, hints in quest_spells.get(class_token, {}).items():
            for hint in hints.values():
                for field in ["races", "quests", "areas"]:
                    if field in hint:
                        hint[field] = [v for _, v in sorted(hint[field].items())]
            training[class_token].setdefault(spell, {"id": spell})["questHints"] = [v for _, v in sorted(hints.items())]
    apply_client_training(training, args.client_tables)
    excluded = retain_confirmed_recipes(recipes, sources)
    names = recipe_names(args.client_tables, recipes, client_rows)
    supplement = apply_client_recipes(recipes, names, requirements, products)
    result = {"schema": 1, "build": "1.60.1.70938", "release": "LibProfessionDB 1.10.1 / LibQuestDB 0.2.0 / WhatsTraining 59763c2", "supplements": {"recipeRequirements": supplement}, "recipes": recipes, "sources": sources, "classTrainers": trainers, "training": training, "trainingOverrides": overrides}
    assert len(recipes) == 1979, f"Confirmed base recipe count changed: {len(recipes)}"
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(render(result), encoding="utf-8")
    print(json.dumps({"recipes": len(recipes), "sources": len(sources), "classTrainers": len(trainers), "trainingSpells": sum(len(v) for v in training.values()), "confirmedVendorPairs": len(confirmed), "supplementedRequirements": len(supplement["requirements"]), "excludedUnconfirmed": len(excluded), "bytes": args.output.stat().st_size}))


if __name__ == "__main__":
    main()
