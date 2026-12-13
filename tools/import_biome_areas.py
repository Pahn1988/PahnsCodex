"""Refresh biome names and memberships while preserving reviewed map and instance aliases."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re

from forever_tables import rows

TARGET = Path(__file__).resolve().parents[1] / "PahnsCodex/Data/Biomes.lua"
# Ordered like the icon sheet. Volcanic has no confirmed area group.
GROUPS = (9161, 9162, 9163, 9097, 9164, 9165, 9202, 9324, 9326)
AREA = re.compile(r'\barea\((\d+),"[^"]*",(\d+|nil),(\d+|nil),[\d,]+\)')


def build(tables, existing):
    names = {int(r["ID"]): r["AreaName_lang"] for r in rows(tables, "AreaTable")}
    groups = defaultdict(set)
    for r in rows(tables, "AreaGroupMember"):
        group = int(r["AreaGroupID"])
        if group in GROUPS:
            groups[int(r["AreaID"])].add(GROUPS.index(group) + 1)

    seen = set()

    def update(match):
        area, ui, instance = match.groups()
        key = int(area)
        if key in seen or not names.get(key) or not groups[key]:
            raise ValueError(f"Check biome area {area}")
        seen.add(key)
        name = json.dumps(names[key], ensure_ascii=False)
        indices = ",".join(map(str, sorted(groups[key])))
        return f"area({area},{name},{ui},{instance},{indices})"

    result = AREA.sub(update, existing)
    if len(seen) != 99 or sum(len(groups[k]) for k in seen) != 219:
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
