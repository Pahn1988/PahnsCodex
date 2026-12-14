"""Read verified WoW Forever exports offline. The addon ships no CSVs."""
import csv
import hashlib
import json
from pathlib import Path

# World geometry and the equipment/recipe catalog have separate release cycles.
BUILD = "1.60.1.71346"
HASHES = {
    "AreaTable": "9aac5960ef4b8f3c01d9f46f399628ce7bb633ff865709d59fb59d9ce4cb43df",
    "AreaGroupMember": "3acc931e34591bea18fd047924b2b6fe9f67c7c247e8d1e5696e23ea2a189127",
    "TaxiNodes": "4360793e0edfbb8de62d12d87a69260b6a1bc6314b1e506b141c33e8802d8249",
    "UiMap": "1f4aac70eaac015b1d2d0ea0faf6e3d7fb2cf7afdf45e5bb6772d9b80a72346b",
    "UiMapAssignment": "79267e8be8034e47daab14350411b3acc0b1f64e86efc9d821a217497254ca0a",
    "UiMapXMapArt": "81092d619701f0b31a3537129ec5667b38630b5291e211034971a1dde05678dc",
    "WorldMapOverlay": "d8c884864504ab54d7dc1e048fd4e49e41177bee5cce3d43d8ee3c339e284d85",
    "WorldMapOverlayTile": "31d8b8c4cae7a1afd312f13a74ba75a461042e00b6e69e2b63809ce9809df02f",
}
_recipes = json.loads(Path(__file__).with_name("recipe_additions.json").read_text(encoding="utf-8"))
CATALOG_BUILD = _recipes["clientBuild"]
HASHES.update({k: v["sha256"] for k, v in _recipes["clientInputs"].items()})


def rows(directory, table):
    path = directory / (table + ".csv")
    if hashlib.sha256(path.read_bytes()).hexdigest() != HASHES[table]:
        build = CATALOG_BUILD if table in _recipes["clientInputs"] else BUILD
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
    if len(result) != 1404 or len(direct) != 50 or direct.keys() - result.keys():
        raise ValueError("Unexpected Forever area coverage")
    return result
