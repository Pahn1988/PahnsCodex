"""Read verified WoW Forever exports offline. The addon ships no CSVs."""
import csv
import hashlib
import json
from pathlib import Path

# World geometry and the equipment/recipe catalog have separate release cycles.
BUILD = "1.60.1.71619"
INSTANCE_AREAS_71427 = {16587, 16590, 16597, 16805, 16870, 16871, *range(17179, 17190)}
HASHES = {
    "QuestPOIBlob": "1528a4982cccac2713fcf9a7fc2ec168f057f893ef92368723f52ea81e0c02d9",
    "QuestPOIPoint": "eb20fac60ae0c4ef3590f7b4c247dff6215f3a479db149c3d4c76310026d7d9e",
    "TaxiPath": "3e5c18b53621ca7cd2618447e12498874e6aba7aa7f1f6bfda9a7977979da179",
    "AreaTable": "a27b4d7e8fecd42b8841ab57738fc503417fb8fceeb8015be78755540de060bf",
    "AreaGroupMember": "b90edf6f6601ee8eda54bc7c38bc0b1ade488ed671ec69d9be48aa05ff6b6c48",
    "TaxiNodes": "4360793e0edfbb8de62d12d87a69260b6a1bc6314b1e506b141c33e8802d8249",
    "UiMap": "1f4aac70eaac015b1d2d0ea0faf6e3d7fb2cf7afdf45e5bb6772d9b80a72346b",
    "UiMapAssignment": "79267e8be8034e47daab14350411b3acc0b1f64e86efc9d821a217497254ca0a",
    "UiMapXMapArt": "81092d619701f0b31a3537129ec5667b38630b5291e211034971a1dde05678dc",
    "WorldMapOverlay": "d8c884864504ab54d7dc1e048fd4e49e41177bee5cce3d43d8ee3c339e284d85",
    "WorldMapOverlayTile": "31d8b8c4cae7a1afd312f13a74ba75a461042e00b6e69e2b63809ce9809df02f",
}
CATALOG = json.loads(Path(__file__).with_name("recipe_additions.json").read_text(encoding="utf-8"))
CATALOG_BUILD = CATALOG["clientBuild"]
HASHES.update({k: v["sha256"] for k, v in CATALOG["clientInputs"].items()})


def rows(directory, table):
    path = directory / (table + ".csv")
    if hashlib.sha256(path.read_bytes()).hexdigest() != HASHES[table]:
        build = CATALOG_BUILD if table in CATALOG["clientInputs"] else BUILD
        raise ValueError(f"Expected {table} from Forever {build}")
    with path.open(encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream)


def world_areas(directory):
    """Match zone maps only. Battlegrounds and continents have different frames."""
    zones = {int(r["ID"]) for r in rows(directory, "UiMap") if int(r["Type"]) == 3}
    direct = {}
    for row in rows(directory, "UiMapAssignment"):
        area, ui = int(row["AreaID"]), int(row["UiMapID"])
        if area and ui in zones and direct.setdefault(area, ui) != ui:
            raise ValueError(f"Ambiguous zone for area {area}")
    result = {int(r["ID"]): (int(r["ParentAreaID"]), direct.get(int(r["ID"])), int(r["ContinentID"]))
              for r in rows(directory, "AreaTable")}
    if len(result) != 1421 or len(direct) != 50 or direct.keys() - result.keys():
        raise ValueError("Unexpected Forever area coverage")
    return result
