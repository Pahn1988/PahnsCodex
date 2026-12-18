"""Generate compact item groups for browsing without requesting the entire item cache."""
import argparse
import json
from collections import defaultdict
from pathlib import Path
from lupa.lua51 import LuaRuntime

from forever_tables import CATALOG_BUILD as BUILD, rows

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "PahnsCodex"
OUTPUT = ADDON / "Data/ItemFilters.lua"
# Item subclass -> proficiency. Include trainable skills, irrespective of character level.
WEAPONS = {0:44, 1:172, 2:45, 3:46, 4:54, 5:160, 6:229, 7:43, 8:55, 10:136, 13:473,
           15:173, 16:176, 18:226, 19:228}
ARMOR = {1:415, 2:414, 3:413, 4:293, 6:433}
RELICS = {7:2, 8:1024, 9:64}  # Libram, idol, totem
# BonusStatIndex. Keep only the presence of positive stat categories used by the suggestions.
STATS = {3:"A",4:"S",5:"I",6:"W",12:"T",13:"T",14:"T",15:"T",16:"P",17:"R",18:"M",
         19:"P",20:"R",21:"M",37:"P",38:"P",39:"R",41:"H",42:"M",43:"W",44:"P",45:"B",
         47:"M",48:"T",83:"P",84:"L",85:"F",86:"N",87:"C",88:"D",89:"X"}


def load_catalog(with_filters=False):
    vm = LuaRuntime(unpack_returned_tuples=True)
    pc = vm.eval('{Translate=function(s) return s end, catalogLocale="enUS"}')
    for name in (ADDON / "PahnsCodex.toc").read_text(encoding="utf-8").splitlines():
        if not with_filters and name == "Data/ItemFilters.lua":
            continue
        if name == "Quests/QuestPoints.lua" or name.startswith("Data/"):
            vm.execute((ADDON / name).read_text(encoding="utf-8"), "PahnsCodex", pc)
    return pc


def catalog(pc=None):
    if pc is None:
        pc = load_catalog()
    drops = {item for bosses in pc.Data.GuideBosses.values() for boss in bosses.values()
             if boss.confirmedLoot for item in boss.itemIDs.values()}
    drops.update(item for npc in pc.Data.GuideNPCs.values() if npc.confirmed
                 for item in (npc.itemIDs or {}).values())
    products = {r.craftedItemID for r in pc.ProfessionData.recipes.values() if r.craftedItemID}
    scrolls = {r.itemID:r.craftedItemID for r in pc.ProfessionData.recipes.values()
               if r.itemID in drops and r.craftedItemID}
    recipes = {r.itemID:r.id for r in pc.ProfessionData.recipes.values() if r.itemID}
    return drops | products, scrolls, recipes


def rewards():
    """Group requirements separately from the shared equipment facts.

    Reviewed faction rows group IDs by level and standing. Set rows alternate
    rare and epic pieces in the same slot order as the prices table.
    """
    source = json.loads((ROOT / "tools/faction_rewards.json").read_text())
    groups = defaultdict(list)
    for faction, entries in source["reputation"].items():
        for level, standing, *items in entries:
            groups[int(faction)].extend((item, level, standing) for item in items)
    for side, data in source["honor"].items():
        for gear in data["sets"]:
            if len(gear) != 16:
                raise ValueError("Incomplete PvP set")
            for idx, slot in enumerate((1, 3, 5, 9, 10, 6, 7, 8)):
                honor, bg, marks, rank, price, seal = source["prices"][str(slot)]
                rare, epic = gear[2*idx:2*idx+2]
                groups[side].append((rare, 55, 0, honor, bg, marks, 0, 0))
                groups[side].append((epic, 60, rank, price, 0, 0, rare, seal))
        for item, rank, honor, bg, marks in data["accessories"] + data["weapons"]:
            level = 60 if rank == 14 else 0 if rank == 2 else 55
            groups[side].append((item, level, rank, honor, bg, marks, 0, 0))
    return groups


def reward_lines(groups, sparse, recipes):
    lines = ["-- Reputation: item, level, standing (zero-based), base price in copper.",
             "-- Honor: item, level, rank, honor, battleground, marks, required item, seal, copper.",
             "PC.FactionRewards={"]
    for key, entries in groups.items():
        if len(set(entry[0] for entry in entries)) != len(entries):
            raise ValueError(f"Duplicate reward for {key}")
        lines.append(f"    [{json.dumps(key)}]={{")
        parts = []
        for record in entries:
            item, level, required = record[:3]
            data = sparse.get(item)
            if data:
                if int(data["RequiredLevel"]) != level:
                    raise ValueError(f"Check level for {item}")
                if isinstance(key, int) and (int(data["MinReputation"]) not in (0, required)
                                             or int(data["MinFactionID"]) not in (0, key)):
                    raise ValueError(f"Check standing for {item}")
            copper = int(data["BuyPrice"]) if data else 0
            parts.append(",".join(map(str, (*record, copper))))
        lines.extend("        " + ", ".join(parts[i:i+4]) + "," for i in range(0, len(parts), 4))
        lines.append("    },")
    lines.append("    -- Reputation recipes: profession spell, level, standing, base price.")
    for faction, entries in sorted(recipes.items()):
        lines.append(f"    [{faction}]={{")
        parts = [",".join(map(str, record)) for record in sorted(entries)]
        lines.extend("        " + ", ".join(parts[i:i+5]) + "," for i in range(0, len(parts), 5))
        lines.append("    },")
    return lines + ["}"]


def build(tables, read=rows, pc=None):
    wanted, scrolls, recipes = catalog(pc)
    reputation_recipes = defaultdict(list)
    reward_groups = rewards()
    original = wanted.copy()
    reward_items = {entry[0] for entries in reward_groups.values() for entry in entries}
    wanted.update(reward_items)
    reward_data = {}
    skills = defaultdict(int)
    for r in read(tables, "SkillRaceClassInfo"):
        skills[int(r["SkillID"])] |= int(r["ClassMask"])
    all_classes = skills[415]
    if all_classes != 1503 or not all(skills[i] for i in (*WEAPONS.values(), *ARMOR.values())):
        raise ValueError("Check Forever class proficiencies")
    sparse = {}
    for r in read(tables, "ItemSparse"):
        item = int(r["ID"])
        if item in recipes and int(r["MinFactionID"]):
            faction = int(r["MinFactionID"])
            if faction not in (529, 576, 609, 2740, 2758, 2787):
                raise ValueError(f"Review new recipe faction {faction}")
            reputation_recipes[faction].append((recipes[item], int(r["RequiredLevel"]),
                                                int(r["MinReputation"]), int(r["BuyPrice"])))
        if item in wanted:
            stats = {STATS.get(int(r[f"StatModifier_bonusStat_{j}"]), "") for j in range(10)
                     if int(r[f"StatPercentEditor_{j}"]) > 0}
            sparse[item] = int(r["AllowableClass"]), "".join(sorted(stats))
            if item in reward_items:
                reward_data[item] = r
    groups = defaultdict(list)
    for r in read(tables, "Item"):
        item = int(r["ID"])
        if item not in wanted:
            continue
        kind, sub, slot = (int(r[k]) for k in ("ClassID", "SubclassID", "InventoryType"))
        allowed, stats = sparse.get(item, (-1, None))
        if item == 272491 and stats is None:
            allowed = 4  # Hunter Premier Chain Headguard, absent from ItemSparse
        mask = all_classes & allowed
        if kind == 2 and sub in WEAPONS:
            mask &= skills[WEAPONS[sub]]
        elif kind == 4 and slot == 28:
            mask &= RELICS[sub]
        elif kind == 4 and sub in ARMOR:
            mask &= skills[ARMOR[sub]]
        groups[kind, sub, slot, mask, stats].append(item)
    if {i for ids in groups.values() for i in ids} != wanted:
        raise ValueError("Missing item identity in the Forever Item export")
    lines = [f"-- WoW Forever {BUILD}. Generated by tools/import_item_filters.py.",
             "-- Item class, subclass, slot, eligible class mask and stat tags. Missing stats are read in game.",
             "local _,PC=...", "local groups={"]
    items = {}
    def group_order(pair):
        (kind, _, _, mask, _), ids = pair
        first = min(i if i in original else i+1000000 for i in ids)
        # Append the new hat, staff and mount groups without renumbering existing gear.
        if first in (21524, 266151, 280603):
            return 2, first
        return int(kind == 15 and mask != all_classes), first

    for index, (group, ids) in enumerate(sorted(groups.items(), key=group_order), 1):
        kind, sub, slot, mask, stats = group
        part = '' if stats is None else f',stats="{stats}"'
        lines.append(f'    {{kind={kind},sub={sub},slot={slot},mask={mask}{part}}},')
        items.update({i:index for i in ids})
    lines.extend(["}", "PC.ItemFacts={"])
    for item, index in sorted(items.items()):
        lines.append(f"    [{item}]=groups[{index}],")
    lines.extend(["}", "PC.LootProducts={"])
    for item, product in sorted(scrolls.items()):
        lines.append(f"    [{item}]={product},")
    lines.extend(["}", "PC.ItemProficiencies={"])
    for kind, table in [(2, WEAPONS), (4, ARMOR)]:
        masks = {sub:skills[skill] for sub, skill in table.items()}
        if kind == 4:
            masks.update(RELICS)
        entries = ",".join(f"[{sub}]={mask}" for sub, mask in masks.items())
        lines.append(f"    [{kind}]={{{entries}}},")
    lines.append("}")
    lines.extend(reward_lines(reward_groups, reward_data, reputation_recipes))
    return "\n".join(lines + [""])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tables", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output = build(args.tables)
    if args.check:
        if OUTPUT.read_text(encoding="utf-8") != output:
            raise SystemExit("Item filters are stale")
    else:
        OUTPUT.write_text(output, encoding="utf-8")
