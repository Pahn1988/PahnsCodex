"""Refresh biome names and memberships while preserving reviewed map and instance aliases."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re

from forever_tables import BUILD, INSTANCE_AREAS_71427, rows

TARGET = Path(__file__).resolve().parents[1] / "PahnsCodex/Data/Biomes.lua"
# Ordered like the icon sheet. Volcanic has no confirmed area group.
GROUPS = (9161, 9162, 9163, 9097, 9164, 9165, 9202, 9324, 9326)
AREA = re.compile(r'\barea\((\d+),"[^"]*",(\d+|nil),(\d+|nil),[\d,]+\)(?:\nsubarea\([^\n]*\))*')


def build(tables, existing):
    areas = {int(r["ID"]): r for r in rows(tables, "AreaTable")}
    children = defaultdict(list)
    for key, row in areas.items():
        parent = int(row["ParentAreaID"])
        if parent in INSTANCE_AREAS_71427:
            children[parent].append(key)
    groups = defaultdict(set)
    for r in rows(tables, "AreaGroupMember"):
        group = int(r["AreaGroupID"])
        if group in GROUPS:
            groups[int(r["AreaID"])].add(GROUPS.index(group) + 1)

    seen = set()

    def fields(key, maps=""):
        name = areas[key]["AreaName_lang"]
        if key in seen or not name or (maps and not groups[key]):
            raise ValueError(f"Check biome area {key}")
        seen.add(key)
        indices = "".join(f",{i}" for i in sorted(groups[key]))
        return f"{key},{json.dumps(name, ensure_ascii=False)}{maps}{indices}"

    def update(match):
        area, ui, instance = match.groups()
        key = int(area)
        if key in INSTANCE_AREAS_71427:
            instance = areas[key]["ContinentID"]
        lines = ["area(" + fields(key, f",{ui},{instance}") + ")"]
        for child in sorted(children[key]):
            if areas[child]["ContinentID"] != instance:
                raise ValueError(f"Check biome instance for {child}")
            lines.append(f"subarea({instance},{fields(child)})")
        return "\n".join(lines)

    result = re.sub(r"^-- WoW Forever [\d.]+ ", f"-- WoW Forever {BUILD}. ", existing)
    result = AREA.sub(update, result)
    if (INSTANCE_AREAS_71427 - seen or sum(bool(groups[k]) for k in seen) != 115
            or sum(len(groups[k]) for k in seen) != 251):
        raise ValueError("Unexpected biome area coverage")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tables", type=Path, help="Forever CSV directory")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    previous = TARGET.read_text(encoding="utf-8")
    result = build(args.tables, previous)
    if args.check:
        if result != previous:
            raise SystemExit("Biome areas are stale")
    else:
        TARGET.write_text(result, encoding="utf-8")
