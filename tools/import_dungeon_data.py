#!/usr/bin/env python3
"""Import static MIT dungeon metadata, map projections and localized floor facts.

No art files, live position reconstruction or upstream position code is copied.

Requires lupa (development dependency only). The eight declarative data chunks
run in an empty Lua environment, without OS, IO, networking or client APIs.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import subprocess
import sys

PROJECT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PROJECT.parent / "research" / "test_dependencies"))

UPSTREAM = "https://github.com/Checkov23/ForeverDungeonRoutes"
REVISION = "86fce2408d45e3240d7a798d5a0fc182a7c9e0f2"
FILES = ("Dungeons", "Floors", "Rooms", "Pictures", "Encounters", "Entrances", "DefaultRoutes", "Minimaps")


def apply_supplement(data, supplement_path):
    """Apply reviewed, attributed facts without executing another addon's code.

    Additional entrance records are references, never inferred portal positions.
    Existing upstream entrances are preserved. Artwork is never imported;
    every map picture must reference original assets installed in the client.
    """
    raw = supplement_path.read_bytes()
    supplement = json.loads(raw)
    if supplement.get("schemaVersion") != 1:
        raise ValueError("Unsupported dungeon supplement schema")
    sources = supplement.get("sources", {})
    dungeons = {row["id"]: row for row in data["dungeons"]}
    for entry in supplement.get("courtyards", []):
        dungeon = dungeons[entry["dungeonID"]]
        if entry["floorID"] not in dungeon["floorIDs"] or not entry["areas"]:
            raise ValueError("Invalid courtyard floor or missing bounds")
        for area in entry["areas"]:
            if len(area) != 4 or not all(number(n) and 0 < n <= 1 for n in area):
                raise ValueError("Invalid courtyard bounds")
        dungeon["courtyard"] = dict(floorID=entry["floorID"], areas=entry["areas"])
    added = 0
    for entry in supplement.get("entrances", []):
        dungeon = dungeons.get(entry.get("dungeonID"))
        if not dungeon or entry.get("instanceID") != dungeon["instanceID"]:
            raise ValueError("Supplement entrance does not match its instance")
        source = sources.get(entry.get("sourceKey"))
        if not source or not all(source.get(key) for key in ("name", "url", "license")):
            raise ValueError("Supplement entrance lacks source attribution")
        if entry.get("reference") is not True or entry.get("isApproximate") is not True:
            raise ValueError("External entrance facts must retain reference status")
        if entry.get("locationType") not in ("entrance", "approach"):
            raise ValueError("Unknown entrance location meaning")
        map_id, x, y = (entry.get(key) for key in ("mapID", "x", "y"))
        if not number(map_id) or map_id <= 0 or int(map_id) != map_id:
            raise ValueError("Invalid supplement entrance map")
        if not all(number(value) and 0 <= value <= 1 for value in (x, y)):
            raise ValueError("Invalid supplement entrance coordinates")
        if any(point["mapID"] == map_id and point["x"] == x and point["y"] == y
               for point in dungeon["entrances"]):
            continue
        dungeon["entrances"].append({key: entry[key] for key in
                                    ("mapID", "x", "y", "sourceKey", "locationType", "reference", "isApproximate")})
        added += 1
    if supplement.get("artwork"):
        raise ValueError("Only original installed-client map resources are supported")
    from dungeon_geometry import compose, fit_reference, parchment_tiles, reproject_catalog
    native_maps = 0
    for entry in supplement.get("nativeMaps", []):
        dungeon = dungeons.get(entry.get("dungeonID"))
        floor_id = entry.get("floorID")
        floor = data["floors"].get(floor_id)
        source = sources.get(entry.get("sourceKey"))
        if not dungeon or entry.get("instanceID") != dungeon["instanceID"] or floor_id not in dungeon["floorIDs"] or not floor:
            raise ValueError("Native map supplement does not match its instance floor")
        if not source or not all(source.get(key) for key in ("name", "url", "license", "texturePathProof", "fileDataIDProof")):
            raise ValueError("Native map supplement lacks original-client source proof")
        if floor.get("nativeMapID") or floor["tiles"]:
            raise ValueError("Native map supplement must not replace an existing image or registered map")
        calibration = entry.get("calibration", {})
        if calibration.get("kind") != "static-reference-landmarks" or calibration.get("reference") is not True or calibration.get("isApproximate") is not True or calibration.get("verifiedInClient") is not False:
            raise ValueError("Reference map calibration must retain its unverified status")
        width, height = entry.get("width"), entry.get("height")
        if (width, height) != (1002, 668):
            raise ValueError("Unsupported original parchment dimensions")
        affine, error = fit_reference(calibration.get("landmarks", []), width, height)
        if not number(calibration.get("maxResidualPixels")) or error > calibration["maxResidualPixels"]:
            raise ValueError("Reference map landmarks do not agree")
        original = floor.get("affine")
        if not original:
            north0, west0, north1, west1 = floor["world"]
            original = [0, -1 / (west1-west0), west1 / (west1-west0), -1 / (north1-north0), 0, north1 / (north1-north0)]
        reproject_catalog(dungeon, floor_id, affine)
        floor["affine"] = compose(affine, original)
        floor["tiles"] = parchment_tiles(entry.get("fileIDs", []), width, height)
        floor["artKind"], floor["artSourceKey"] = "worldmap", entry["sourceKey"]
        floor["referenceCalibration"] = {
            "kind": calibration["kind"], "reference": True, "isApproximate": True,
            "verifiedInClient": False, "residualPixels": error,
            "measurementUncertaintyPixels": calibration.get("measurementUncertaintyPixels"),
            "sourceKey": entry["sourceKey"], "transform": affine,
        }
        native_maps += 1
    guide = json.loads((PROJECT / "tools/guide_supplement_facts.json").read_text())
    for entry in supplement.get("raidMaps", []):
        key, floor_id = entry["id"], entry["floorID"]
        raid = guide["instances"][key]
        if key in dungeons or floor_id in data["floors"] or raid["instanceID"] != entry["instanceID"]:
            raise ValueError("Raid map does not match the guide")
        tiles = entry["tiles"]
        if not tiles or any(len(tile) != 14 or not all(map(number, tile)) for tile in tiles):
            raise ValueError("Invalid raid minimap tile")
        data["floors"][floor_id] = dict(id=floor_id, name=raid["name"], nameDE=raid["nameDE"],
                                        artKind="minimap", tiles=tiles, world=entry["world"])
        pins = {pin["id"]: pin for pin in entry["bosses"]}
        stops = []
        for boss in guide["extraBosses"][key]:
            pin = pins.pop(boss["id"], None)
            if pin:
                stops.append(dict(boss, floorID=floor_id, x=pin["x"], y=pin["y"], encounterIDs=[pin["encounterID"]]))
        if pins:
            raise ValueError("Raid map contains an unknown boss")
        raid.update(floorIDs=[floor_id], entrances=[entry["entrance"]],
                    rooms=[dict(room, floorIDs=[floor_id]) for room in entry["rooms"]],
                    routes=[dict(id="1", stops=stops, links=[], paths=[], notes=[], referenceOnly=True)])
        if entry.get("outdoorsOnly"):
            raid["outdoorsOnly"] = True
        data["dungeons"].append(raid)
    data["source"]["researchedSupplement"] = {
        "file": supplement_path.name, "sha256": hashlib.sha256(raw).hexdigest(),
        "reviewedDate": supplement.get("reviewedDate"), "sources": sources,
        "entranceCount": added, "nativeMapCount": native_maps,
    }


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def array(value):
    return [value[index] for index in range(1, len(value) + 1)] if value is not None else []


def strings(record, field="name"):
    return {key: record[key] for key in (field, field + "DE") if isinstance(record[key], str)}


def room_names(record):
    fields = {"enUS": "name", "deDE": "nameDE", "frFR": "nameFR", "esES": "nameES", "ptBR": "namePT",
              "ruRU": "nameRU", "koKR": "nameKO", "zhCN": "nameCN", "zhTW": "nameTW"}
    return {locale: record[field] for locale, field in fields.items() if isinstance(record[field], str)}


def room_areas(boxes, floor):
    """Fit the rotated room sections to the same artwork as the boss pins."""
    from dungeon_geometry import transform
    calibration = floor.get("referenceCalibration", {}).get("transform")
    areas = []
    for box in boxes:
        floor_id, x, y, width, height, angle = array(box)
        if floor_id != floor["id"]:
            continue
        c, s = math.cos(angle), math.sin(angle)
        corners = []
        for dx in (-width / 2, width / 2):
            for dy in (-height / 2, height / 2):
                u, v = x + (dx*c - dy*s)/1002, y + (dx*s + dy*c)/668
                corners.append(transform(calibration, u, v) if calibration else (u, v))
        xs, ys = zip(*corners)
        left, right = max(0, min(xs)), min(1, max(xs))
        top, bottom = max(0, min(ys)), min(1, max(ys))
        if right > left and bottom > top:
            areas.append([round(n, 5) for n in ((left+right)/2, (top+bottom)/2, right-left, bottom-top)])
    return areas


def point(record):
    if record is None or not all(number(record[key]) for key in ("floor", "x", "y")):
        return None
    if not (0 <= record.x <= 1 and 0 <= record.y <= 1):
        return None
    return {"floorID": int(record.floor), "x": record.x, "y": record.y}


def lua_value(value, depth=0):
    if value is None:
        return "nil"
    if isinstance(value, bool):
        return "true" if value else "false"
    if number(value):
        return format(value, ".12g")
    if isinstance(value, str):
        return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r") + '"'
    if isinstance(value, list):
        return "{" + ",".join(lua_value(item, depth + 1) for item in value) + "}"
    if isinstance(value, dict):
        pieces = []
        for key, item in value.items():
            label = key if isinstance(key, str) and key.isidentifier() else "[" + lua_value(key) + "]"
            pieces.append(label + "=" + lua_value(item, depth + 1))
        separator = ",\n" + "    " * (depth + 1) if depth <= 1 else ","
        return "{" + separator.join(pieces) + "}"
    raise TypeError(type(value).__name__)


def import_data(source, questdb, supplement_path=None, *, client_tables):
    from lupa.lua54 import LuaRuntime

    actual = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=source, text=True).strip()
    if actual != REVISION:
        raise SystemExit("Source revision differs; review changes and update the pinned revision first.")
    license_text = (source / "LICENSE").read_text()
    if "MIT License" not in license_text or "Copyright (c) 2026 Checkov23" not in license_text:
        raise SystemExit("Expected upstream MIT license not found.")
    runtime = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    namespace = runtime.table()
    load_data = runtime.eval("function(source, name, namespace) local f, e = load(source, name, 't', {}); if not f then error(e) end; return f(name, namespace) end")
    hashes = {}
    for name in FILES:
        path = source / "ForeverDungeonRoutes" / "Data" / (name + ".lua")
        raw = path.read_bytes()
        hashes[name + ".lua"] = hashlib.sha256(raw).hexdigest()
        load_data(raw.decode("utf-8"), name, namespace)

    floors = {}
    dungeons = []
    room_sections = []
    for dungeon in array(namespace.Dungeons):
        floor_ids = [int(floor_id) for floor_id in array(dungeon.floors)]
        for floor_id in floor_ids:
            floor = namespace.Floors[floor_id]
            if floor is None:
                raise ValueError("Missing floor " + str(floor_id))
            tiles = []
            for tile in array(namespace.MinimapArt[floor_id]):
                values = array(tile)
                if len(values) != 14 or not all(number(v) for v in values):
                    raise ValueError("Malformed static texture tile")
                tiles.append(values)
            art_kind = "minimap"
            if not tiles:
                art_kind = "worldmap"
                for index, file_id in enumerate(array(floor.tiles)):
                    tiles.append([file_id, (index % 4) * 256, (index // 4) * 256, 256, 256,
                                  0, 0, 0, 1, 1, 0, 1, 1, 0])
            if not tiles:
                art_kind = "missing"
            bounds = array(floor.world)
            affine = array(floor.frame)
            if len(bounds) != 4 or not all(number(v) for v in bounds) or bounds[0] >= bounds[2] or bounds[1] >= bounds[3]:
                raise ValueError("Malformed static world rectangle for floor " + str(floor_id))
            if affine and (len(affine) != 6 or not all(number(v) for v in affine)
                           or abs(affine[0] * affine[4] - affine[1] * affine[3]) < 1e-18):
                raise ValueError("Malformed static affine projection for floor " + str(floor_id))
            floors[floor_id] = dict(id=floor_id, **strings(floor), nativeMapID=floor_id if floor_id < 1000000 else None,
                                    artKind=art_kind, tiles=tiles, world=bounds)
            if affine:
                floors[floor_id]["affine"] = affine
        routes = []
        candidate = namespace.DefaultRoutes[dungeon.key]
        variants = [candidate] if candidate is not None and candidate.stops is not None else array(candidate)
        for variant_index, variant in enumerate(variants, 1):
            stops = []
            for stop_index, stop in enumerate(array(variant.stops), 1):
                location = point(stop)
                if location is None or location["floorID"] not in floor_ids:
                    continue
                stops.append(dict(id=str(dungeon.key) + ":" + str(variant_index) + ":" + str(stop_index),
                                  **location, **strings(stop), **strings(stop, "note"), kind=stop.kind or "boss",
                                  encounterIDs=[int(value) for value in array(stop.encounters) if number(value)]))
            paths = []
            for path in array(variant.paths):
                points = array(path.pts)
                if path.floor not in floor_ids or len(points) < 4 or len(points) % 2:
                    continue
                if not all(number(v) and 0 <= v <= 1 for v in points):
                    continue
                paths.append({"floorID": int(path.floor), "points": points, "kind": path.kind or "main"})
            links = []
            for link in array(variant.links):
                location = point(link)
                if location and location["floorID"] in floor_ids and link.to in floor_ids:
                    links.append(dict(**location, toFloorID=int(link.to), label=link.label or ""))
            notes = []
            for note in array(variant.notes):
                location = point(note)
                if location and location["floorID"] in floor_ids:
                    notes.append(dict(**location, **strings(note, "text")))
            routes.append(dict(id=variant.id or str(variant_index), **strings(variant), stops=stops,
                               paths=paths, links=links, notes=notes, referenceOnly=True))
        entrance = namespace.Entrances[dungeon.key]
        entrances = []
        if entrance is not None and all(number(entrance[key]) for key in ("map", "x", "y")):
            if 0 <= entrance.x <= 1 and 0 <= entrance.y <= 1:
                entrances.append({"mapID": int(entrance.map), "x": entrance.x, "y": entrance.y})
        rooms = []
        for room in array(namespace.Rooms[dungeon.key]):
            room_floors = sorted({int(box[1]) for box in array(room.boxes)
                                  if number(box[1]) and int(box[1]) in floor_ids})
            if room_floors:
                rooms.append({"names": room_names(room), "floorIDs": room_floors})
                if len(room_floors) == 1:
                    room_sections.append((rooms[-1], array(room.boxes), floors[room_floors[0]]))
        dungeons.append(dict(id=dungeon.key, instanceID=int(dungeon.instanceID), **strings(dungeon),
                             levels=array(dungeon.levels), raid=dungeon.raid is True, floorIDs=floor_ids,
                             entrances=entrances, routes=routes, rooms=rooms))
    data = {"source": {"name": "ForeverDungeonRoutes", "url": UPSTREAM, "revision": REVISION,
                       "license": "MIT", "sha256": hashes,
                       "floorTableBuild": "12.1.0.69933", "floorMapIDs": "unverified-retail-candidates",
                       "routePositions": "artwork-relative", "entrancePositions": "published-source"}, "dungeons": dungeons, "floors": floors}
    # The clean MIT LibQuestDB release supplies Naxxramas' outdoor doorway,
    # which is absent from the route catalog. Do not substitute old Era maps.
    from forever_tables import world_areas
    from import_quest_data import read_packed_table, map_for_area, SOURCE_SHA256, RELEASE, RELEASE_URL
    zone_path = questdb / "Data/Forever/_core/Zones.lua"
    zone_hash = hashlib.sha256(zone_path.read_bytes()).hexdigest()
    if zone_hash != SOURCE_SHA256["Data/Forever/_core/Zones.lua"]:
        raise SystemExit("LibQuestDB zone data differs from its reviewed release.")
    area_data = world_areas(client_tables)
    supplementary = {}
    for value in read_packed_table(zone_path, "LoadDungeons").values():
        instance, _, packed = value.split(chr(31))
        entries = supplementary.setdefault(int(instance), [])
        for coordinate in packed.split(";"):
            area, xy = coordinate.split(":")
            x, y = map(int, xy.split(","))
            map_id = map_for_area(int(area), area_data)
            if map_id and 0 <= x <= 10000 and 0 <= y <= 10000:
                entries.append({"mapID": map_id, "x": x / 10000, "y": y / 10000})
    for dungeon in dungeons:
        if not dungeon["entrances"]:
            dungeon["entrances"] = supplementary.get(dungeon["instanceID"], [])
    data["source"]["entranceSupplement"] = {"name": "LibQuestDB", "version": RELEASE, "url": RELEASE_URL,
                                                 "license": "MIT", "zoneSHA256": zone_hash}
    if supplement_path is not None:
        apply_supplement(data, supplement_path)
    for room, boxes, floor in room_sections:
        areas = room_areas(boxes, floor)
        if areas:
            room["areas"] = areas
    header = "-- Generated by tools/import_dungeon_data.py. Static geometry and localized floor facts.\n"
    header += "-- Retained Retail floor IDs are candidates only; the Forever client must validate every native map and its geometry.\n"
    header += "-- Projections consume ordinary public coordinates only; no position reconstruction code is included.\n"
    header += "-- Texture fileIDs reference the installed WoW client. No artwork is redistributed.\n"
    header += "-- Supplemental entrance facts: LibQuestDB © 2026 Pimptasty, MIT; see ThirdParty/Licenses/LibQuestDB-LICENSE.txt.\n"
    header += "--[=[\nAdapted static metadata from " + UPSTREAM + "\n" + license_text + "]=]\n"
    return header + "local addonName, PC = ...\n\nPC.DungeonData = " + lua_value(data) + "\n", data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=PROJECT.parent / "research" / "ForeverDungeonRoutes")
    parser.add_argument("--output", type=Path, default=PROJECT / "PahnsCodex" / "Data" / "Dungeons.lua")
    parser.add_argument("--client-tables", type=Path, required=True, help="Forever CSV directory")
    parser.add_argument("--questdb", type=Path, default=PROJECT.parent / "research" / "QuestDB-release" / "QuestDB")
    parser.add_argument("--supplement", type=Path, default=PROJECT / "tools" / "dungeon_supplement.json")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    output, data = import_data(args.source, args.questdb, args.supplement, client_tables=args.client_tables)
    if args.check:
        if not args.output.exists() or args.output.read_text() != output:
            raise SystemExit("Generated dungeon data differs from the checked-in file.")
    else:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(output)
    entrance_count = sum(bool(dungeon["entrances"]) for dungeon in data["dungeons"])
    missing_art = sum(not floor["tiles"] for floor in data["floors"].values())
    print(f"{len(data['dungeons'])} dungeons/raids, {len(data['floors'])} floors, "
          f"{entrance_count} with entrance/access references, {missing_art} without artwork")


if __name__ == "__main__":
    main()
