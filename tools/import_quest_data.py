#!/usr/bin/env python3
"""Build the offline Forever quest index from the MIT LibQuestDB release.

No addon code is executed. Only explicitly selected packed data tables are read.
The release uses Forever's own map rectangles; never substitute Era spawn files.
Run: python tools/import_quest_data.py --archive /path/QuestDB-v0.2.0.zip --dondata /path/DonData-1.7.0 --client-tables /path/to/csv
An extracted release can instead be supplied with --source /path/QuestDB.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[1]
RELEASE = "QuestDB-v0.2.0"
RELEASE_URL = "https://mediafilez.forgecdn.net/files/9768/606/QuestDB-QuestDB-v0.2.0.zip"
RELEASE_SHA256 = "f61039d23b5cee0e25c5fda9cc104528c313e91106cb1d36d2e364ad11681622"
SEPARATOR = chr(31)
SOURCE_SHA256 = {
    'Data/Forever/_core/Quests.lua': 'ea489332b5b08bb776245412ff286258a0a046b77fa400f503c029217e4d1553',
    'Data/Forever/_core/Harvest.lua': '03f466357fe579eaed351e7c12657a180fb4e25261b2a5746fefda7a111a6fa8',
    'Data/Forever/_core/NPCSpawns.lua': 'f4a5a1641c9ae950704daafb1b90c252d9e619e3e1bba822e0b7d9604b9240a2',
    'Data/Forever/_core/ObjectSpawns.lua': 'd53ecb91642d1b506a6a8da9c8d9384377e65ae125f4f0945af50c9e6051f4be',
    'Data/Forever/_core/Drops.lua': '9e726945df960204c52a6024d14a8ff7c7758e4ef3f2164393fe0595d9a39c38',
    'Data/Forever/_core/Zones.lua': '934ef1f27146a2e34593b5491da4215277227c675c676c335f7c5c4bf0311033',
    'Data/Forever/_core/HarvestPlaces.lua': '956f77c654db7859d1ec9f04370537a8f3665fe0ed78424935b585cc1a422830',
    'Data/Forever/_core/HarvestNPCs.lua': 'cf69a0ce00ab1e594c09065bb347985fb90d37fbd9ff754aed6ee742f3fd1f40',
    'Data/Forever/enUS/NPCText.lua': '8b9ce8d0a44e5528ab33d4d3cfcc54b045e755a21ce8b5924dc9e90068f5cf89',
    'Data/Forever/enUS/ObjectText.lua': 'e497934bcb0170c15bdf579f0b0c3ab703e90632471e9322cc4cc2569c1fd253',
    'Data/Forever/enUS/Text.lua': 'ee94589caa3e4881fca1182dd4ca09c1964f7d732366cd80e91ef9016adb714c',
    'Data/Forever/enUS/HarvestText.lua': '5c7158e16fc57cc59648ca9dbe9b16328ca71926589db0b451988381d2a3bec5',
    'Data/Forever/enUS/HarvestNPCText.lua': 'c9748cde0d9cbfd5a93a5d889fabed90137b5ad139188b32f43b3e800d0f82f7',
}
DONDATA_REVISION = "4e36d3af05afc2611e0ad7e533d94e4587670b63"
ATT_QUEST_REVISION = "a0a956a8fbbd11291dba42bc463fea48f192b294"
DONDATA_HASHES = {
    "Data/ATT_Quests.lua": "684669171786f92cda2d0c3f4880e3b0b3d4a3293fcb97e908e7b3acbf019126",
    "LICENSE.txt": "46421fde2380c5c2df80c068738e40e12dabebd6f4c766af991009029febf71a",
    "THIRD_PARTY_LICENSES.txt": "625ac27343d09e14eb870976c3f59c843695f5319ad7e704c2b4fe70f0cd0439",
}


def split_lua_fields(row: str) -> list[str]:
    """Split this release's one-line tuple without executing any Lua code."""
    result, start, depth, quoted, escaped = [], 0, 0, False, False
    for index, char in enumerate(row):
        if quoted:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                quoted = False
        elif char == '"':
            quoted = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth < 0:
                raise ValueError("Unbalanced ATT quest tuple")
        elif char == "," and depth == 0:
            result.append(row[start:index].strip())
            start = index + 1
    if quoted or depth:
        raise ValueError("Unclosed ATT quest tuple")
    result.append(row[start:].strip())
    return result


def read_att_quest_starts(source: Path) -> dict[int, dict]:
    """Read only current-Forever, single-NPC starter references from DonData.

    Its converted map percentages are already in Forever's map frames. Never
    reinterpret them as Era area percentages or apply the conversion twice.
    """
    texts = {}
    for name, expected in DONDATA_HASHES.items():
        raw = (source / name).read_bytes()
        if hashlib.sha256(raw).hexdigest() != expected:
            raise ValueError(f"Unreviewed DonData source: {name}")
        texts[name] = raw.decode("utf-8-sig")
    text = texts["Data/ATT_Quests.lua"]
    if ("MIT License" not in texts["LICENSE.txt"] or "MIT License" not in text
            or "-- ATT commit: " + ATT_QUEST_REVISION not in text
            or "Forever map frame applied" not in text):
        raise ValueError("Expected licensed Forever-frame ATT quest source")
    match = re.search(r"^ns\.ATT_QUESTS = \{\s*\n(.*?)^\}", text, re.M | re.S)
    if not match:
        raise ValueError("Missing ATT quest table")
    result, seen = {}, set()
    for line in match[1].splitlines():
        entry = re.fullmatch(r"\[(\d+)\]=\{(.*)\},", line.strip())
        if not entry:
            if line.strip():
                raise ValueError("Unexpected ATT quest row")
            continue
        quest_id = int(entry[1])
        if quest_id in seen:
            raise ValueError(f"Duplicate ATT quest id {quest_id}")
        seen.add(quest_id)
        fields = split_lua_fields(entry[2])
        fields += ["nil"] * max(0, 15 - len(fields))
        # Old/zzOLD rows, item starts, objects and ambiguous multiple NPCs are
        # outside this deliberately narrow supplement. No faction, restriction,
        # level, giver-to-finisher or objective assumptions are imported.
        if fields[13] != "nil":
            continue
        if fields[7] != "nil" and not re.fullmatch(r'"(?:\\.|[^"\\])*"', fields[7]):
            raise ValueError("Unexpected ATT quest flags")
        flags = "" if fields[7] == "nil" else unquote_lua_string(fields[7][1:-1])
        if "i" in flags:
            continue
        giver = re.fullmatch(r"\{\s*([1-9]\d*)\s*\}", fields[6])
        if not giver or not re.fullmatch(r"[1-9]\d*", fields[0]):
            continue
        if not all(re.fullmatch(r"\d+(?:\.\d+)?", value) for value in fields[1:3]):
            continue
        map_id, x, y = int(fields[0]), float(fields[1]), float(fields[2])
        if not (0 <= x <= 100 and 0 <= y <= 100):
            continue
        result[quest_id] = {"mapID": map_id, "x": x / 100, "y": y / 100,
                            "npcID": int(giver[1]), "source": "AllTheThings",
                            "sourceDataset": "DonData", "sourceRevision": DONDATA_REVISION,
                            "locationReference": "ATTReference", "reference": True}
    return result


def select_att_starts(quests: dict, harvested_ids: set[int], points: dict, candidates: dict) -> dict:
    """Fill empty starter positions on existing harvested quests only."""
    result = {}
    for quest_id, point in sorted(candidates.items()):
        record = quests.get(quest_id)
        if record is None or quest_id not in harvested_ids:
            continue
        if any(points.get(kind + str(entity)) for kind, entity in record.get("_starts", [])):
            continue
        result[quest_id] = [point]
    return result


def unquote_lua_string(value: str) -> str:
    """Decode Lua 5.1 short strings, without evaluating source code."""
    escapes = {"a": "\a", "b": "\b", "f": "\f", "n": "\n", "r": "\r",
               "t": "\t", "v": "\v", "\\": "\\", '"': '"', "'": "'"}
    def replace(match):
        token = match.group(1)
        if token.isdigit():
            code = int(token)
            if code > 255:
                raise ValueError("Invalid Lua byte escape")
            return chr(code)
        if token not in escapes:
            raise ValueError(f"Unexpected Lua escape: {token!r}")
        return escapes[token]
    return re.sub(r"\\([0-9]{1,3}|.)", replace, value)


def read_packed_table(path: Path, method: str) -> dict[int, str]:
    """Read a named LibQuestDB Load* table; useful to the other importers too."""
    source = path.read_text(encoding="utf-8-sig")
    pattern = r"lib:" + re.escape(method) + r'\((?:"[^"\n]+",\s*)?\{\s*\n(.*?)\n\}(?:\)|,)'
    blocks = re.findall(pattern, source, flags=re.S)
    if not blocks:
        raise ValueError(f"No {method} table in {path}")
    result = {}
    for block in blocks:
        for line in block.splitlines():
            if not line.strip() or line.lstrip().startswith("--"):
                continue
            match = re.fullmatch(r'\s*\[(\d+)\]\s*=\s*"((?:\\.|[^"\\])*)",?\s*', line)
            if not match:
                raise ValueError(f"Unexpected data row in {path}: {line[:100]}")
            key = int(match.group(1))
            if key in result:
                raise ValueError(f"Repeated data id {key} in {path}")
            result[key] = unquote_lua_string(match.group(2))
    return result


def map_for_area(area_id: int, areas: dict) -> int | None:
    """Spawns are zone-map percentages; ascend only the source's area parents."""
    visited = set()
    while area_id and area_id not in visited:
        visited.add(area_id)
        row = areas.get(area_id)
        if row is None:
            return None
        if row[1] is not None:
            return row[1]
        area_id = row[0]
    return None


def parse_spawns(row: str, areas: dict) -> tuple[list[tuple[int, int, int]], int]:
    points, skipped = [], 0
    seen = set()
    for group in row.split("|"):
        area, packed = group.split(":", 1)
        map_id = map_for_area(int(area), areas)
        for xy in packed.split(";"):
            x, y = (int(part) for part in xy.split(","))
            # -1,-1 means instance-only, not an actual coordinate.
            if map_id is None or not (0 <= x <= 10000 and 0 <= y <= 10000):
                skipped += 1
                continue
            point = map_id, x, y
            if point not in seen:
                seen.add(point)
                points.append(point)
    return points, skipped


def ids(value: str) -> list[int]:
    return [int(v) for v in value.split(",") if v]


def pairs(value: str) -> list[tuple[int, int]]:
    return [tuple(map(int, v.split(":"))) for v in value.split(",") if v]


def lua(value) -> str:
    if value is None:
        return "nil"
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, (int, float)):
        # Lua 5.1 has one numeric type. Canonicalize integral float spellings so
        # an offline re-emission and an upstream Python build match byte-for-byte.
        if isinstance(value,float) and value.is_integer() and str(value)!="-0.0":
            return str(int(value))
        return str(value)
    if isinstance(value, str):
        # JSON escaping is a Lua-compatible subset for these Unicode data files.
        return json.dumps(value, ensure_ascii=False).replace("\\/", "/")
    if isinstance(value, dict):
        return "{" + ",".join((str(k) if isinstance(k, str) and re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", k)
                                else "[" + lua(k) + "]") + "=" + lua(v)
                               for k, v in value.items() if v is not None) + "}"
    return "{" + ",".join(lua(v) for v in value) + "}"


def generated_catalog(path: Path, namespace: str = "PC.Data") -> dict:
    """Read only this importer's own generated catalog for offline re-emission.

    The Lua chunk receives no filesystem, addon, game or Python bridge APIs.
    Upstream addon/source files still use the non-executing parsers above.
    """
    from lupa.lua51 import LuaRuntime, lua_type
    text = path.read_text(encoding="utf-8")
    if not text.startswith(("-- Generated by tools/import_quest_data.py;", "-- Generated by tools/import_profession_data.py;")):
        raise ValueError("Only the importer's own generated catalog may be re-emitted")
    if namespace not in ("PC.Data", "PC"):
        raise ValueError("Unsupported generated namespace")
    runtime = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    data = runtime.eval("""function(path,whole)
        local pc={};local chunk=assert(loadfile(path))
        setfenv(chunk,{ipairs=ipairs,setmetatable=setmetatable,getmetatable=getmetatable,rawget=rawget})
        chunk('PahnsCodex',pc)
        if whole then return pc end
        return pc.Data
    end""")(str(path), namespace == "PC")
    identify = runtime.eval("""function()
        local seen,nextID={},0
        return function(value)
            local id=seen[value]
            if not id then nextID=nextID+1;id=nextID;seen[value]=id end
            return id
        end
    end""")()
    public_entries = runtime.eval("""function(value)
        local meta=getmetatable(value)
        if not meta or not meta.__pahnStaticPoint then return value end
        local result={x=rawget(value,1),y=rawget(value,2)}
        for key,child in pairs(meta) do
            if key~='__index' and key~='__pahnStaticPoint' then result[key]=child end
        end
        return result
    end""")
    pending, nodes = [(identify(data), data)], {}
    while pending:
        node_id, value = pending.pop()
        if node_id in nodes:
            continue
        node = {}
        nodes[node_id] = node
        for key, child in public_entries(value).items():
            if lua_type(key) == "table":
                raise ValueError("Generated catalog has an unsupported table key")
            if lua_type(child) == "table":
                child_id = identify(child)
                node[key] = ("__quest_table_ref__", child_id)
                if child_id not in nodes:
                    pending.append((child_id, child))
            else:
                node[key] = child
    # Tables retain identity while becoming plain Python containers. Lua has
    # no distinct empty-array type, so every table can be emitted as a mapping.
    for node in nodes.values():
        for key, value in list(node.items()):
            if isinstance(value, tuple) and value[0] == "__quest_table_ref__":
                node[key] = nodes[value[1]]
    result = nodes[1]
    if namespace == "PC.Data":
        from quest_point_storage import expand_points
        result = expand_points(result)
    return result


def client_quests(reference: Path, tables: Path) -> str:
    """Merge verified client facts offline, before the existing point and table pools."""
    from forever_tables import rows
    from quest_point_storage import confirmed_catalog
    data = generated_catalog(reference)
    quests = data["Quests"]
    starters = {}
    for row in rows(tables, "ItemSparse"):
        qid = int(row["StartQuestID"])
        if qid in quests:
            starters.setdefault(qid, set()).add(int(row["ID"]))
    for qid, items in starters.items():
        # Equal reference records may share a table. Retain alternate sources and finishers.
        quest = quests[qid]
        items.update(quest.get("startItems", {}).values())
        quests[qid] = dict(quest, startItems=sorted(items))

    # Testing the Wells has two single-point objectives. Exclude the hand-in
    # and routing POIs (indices -1 and 32) from the objective list.
    assignment, = (r for r in rows(tables, "UiMapAssignment")
                   if r["UiMapID"] == "1436" and r["AreaID"] == "40")
    south, east, north, west = (float(assignment[f"Region_{i}"]) for i in (0, 1, 3, 4))
    points = {r["QuestPOIBlobID"]: r for r in rows(tables, "QuestPOIPoint")}
    objectives = {}
    for r in rows(tables, "QuestPOIBlob"):
        if r["QuestID"] != "92742" or r["ObjectiveIndex"] not in ("0", "1"):
            continue
        index = int(r["ObjectiveIndex"]) + 1
        if r["UiMapID"] != "1436" or r["NumPoints"] != "1" or index in objectives:
            raise ValueError("Review Westfall well locations")
        point = points[r["ID"]]
        x = (west - int(point["Y"])) / (west - east)
        y = (north - int(point["X"])) / (north - south)
        objectives[index] = {"type": "item", "id": (254546, 254547)[index-1],
                             "index": index, "indexVerified": True,
                             "points": [{"mapID": 1436, "x": round(x, 4), "y": round(y, 4),
                                         "confirmed": True, "source": "QuestPOI"}]}
    if len(objectives) != 2 or quests[92742].get("objectives"):
        raise ValueError("Review Testing the Wells objectives")
    quests[92742] = dict(quests[92742], objectives=objectives)
    return packed_catalog(confirmed_catalog(data))


def packed_catalog(data: dict) -> str:
    from quest_point_storage import pack_points
    records, bank = pack_points(data)
    text = pooled_catalog(records, compact_points=False)
    text = text.replace("-- No runtime decompression, interning, database scan or forced collection.",
                        "-- Fixed-width point facts are read individually; no full-catalog decode or forced collection.")
    return text + 'PC.Data.QuestPointBank=' + lua(bank) + '\nPC.Data.QuestPointCount=' + str(len(bank)//12) + '\n'


def pooled_catalog(data: dict, compact_points: bool = True, namespace: str = "PC.Data", preamble: list[str] | None = None) -> str:
    """Precompute a readable DAG of immutable data tables, never a decoder.

    The runtime constructs each retained table exactly once, with no temporary
    spawn-coordinate tuples, list joins, signature maps or runtime interning.
    Point records retain their original identities even if values are equal.
    """
    if namespace not in ("PC.Data", "PC"):
        raise ValueError("Unsupported generated namespace")
    from forever_tables import BUILD, INSTANCE_AREAS_71427
    nodes, by_identity, signatures, visiting = [], {}, {}, set()
    point_metadata, point_metadata_ids = [], {}

    def scalar_key(value):
        if isinstance(value, bool):
            return ("bool", value)
        if isinstance(value, (int, float)):
            return ("number", float(value).hex())
        if isinstance(value, str):
            return ("string", value)
        if value is None:
            return ("nil",)
        raise ValueError(f"Unsupported generated scalar: {type(value).__name__}")

    def entries(value):
        if isinstance(value, dict):
            items = [(key, child) for key, child in value.items() if child is not None]
        elif isinstance(value, (list, tuple)):
            items = [(index, child) for index, child in enumerate(value, 1) if child is not None]
        else:
            raise ValueError("Expected a generated table")
        return sorted(items, key=lambda item: scalar_key(item[0]))

    def intern(value):
        identity = id(value)
        if identity in by_identity:
            return by_identity[identity]
        if identity in visiting:
            raise ValueError("Generated quest tables must be acyclic")
        visiting.add(identity)
        members, signature = [], []
        items=entries(value)
        sequence=all(isinstance(key,(int,float)) and not isinstance(key,bool) and int(key)==key
                     for key,_ in items) and {int(key) for key,_ in items}==set(range(1,len(items)+1))
        if sequence:
            items.sort(key=lambda item:int(item[0]))
        for key, child in items:
            if isinstance(child, (dict, list, tuple)):
                child_id = intern(child)
                token, rendered = ("table", child_id), f"T[{child_id}]"
            else:
                token, rendered = scalar_key(child), lua(child)
            members.append(rendered if sequence else "[" + lua(key) + "]=" + rendered)
            signature.append((scalar_key(key), token))
        visiting.remove(identity)
        # These identities represent actual independently captured/source point
        # records. Share their enclosing equal lists, never merge the points.
        point = isinstance(value, dict) and all(key in value for key in ("mapID", "x", "y"))
        key = ("point", identity) if point else (bool(getattr(value,"_quest_point_list",False)),tuple(signature))
        existing = signatures.get(key)
        if existing is None:
            existing = len(nodes) + 1
            if point and compact_points:
                metadata = [(key, child) for key, child in items if key not in ("x", "y")]
                if any(isinstance(child, (dict, list, tuple)) for _, child in metadata):
                    raise ValueError("Point metadata must consist of scalar facts")
                meta_key = tuple((scalar_key(key), scalar_key(child)) for key, child in metadata)
                meta_id = point_metadata_ids.get(meta_key)
                if meta_id is None:
                    meta_id = len(point_metadata) + 1
                    point_metadata_ids[meta_key] = meta_id
                    point_metadata.append("M[" + str(meta_id) + "]={__index=pointField,__pahnStaticPoint=true," + ",".join(
                        "[" + lua(key) + "]=" + lua(child) for key, child in metadata) + "}")
                nodes.append("T[" + str(existing) + "]=setmetatable({" + lua(value["x"]) + ","
                             + lua(value["y"]) + "},M[" + str(meta_id) + "])")
            else:
                nodes.append("T[" + str(existing) + "]={" + ",".join(members) + "}")
            signatures[key] = existing
        by_identity[identity] = existing
        return existing

    # Append the new instances after the original pool to keep quest table IDs stable.
    areas = data.get("Areas", {})
    added = sorted(INSTANCE_AREAS_71427.intersection(areas))
    if added:
        data = dict(data, Areas={k: v for k, v in areas.items() if k not in INSTANCE_AREAS_71427})
    roots = [(key, intern(value)) for key, value in sorted(data.items())]
    extra = [f"{namespace}.Areas[{key}]=T[{intern(areas[key])}]" for key in added]
    lines = preamble or ["-- Generated by tools/import_quest_data.py; do not hand-edit.",
             f"-- Area hierarchy and zone maps: Blizzard AreaTable, UiMap and UiMapAssignment, build {BUILD}.",
             "-- LibQuestDB © 2026 Pimptasty, MIT; see ThirdParty/Licenses/LibQuestDB-LICENSE.txt.",
             "-- Classic facts: CMaNGOS classic-db (GPL-3.0), re-expressed by LibQuestDB.",
             "-- No Questie data. Reference placements may differ from Forever's live world.",
             "-- Supplemental single-NPC starts: DonData 1.7.0 / AllTheThings, MIT; see ThirdParty/Notices/NOTICE-Quests-Supplement.txt.",
             "-- Read-only tables are shared at generation time; point identities and values are retained.",
             "-- No runtime decompression, interning, database scan or forced collection."]
    lines = list(lines) + ["local _, PC = ..."]
    if namespace == "PC.Data": lines.append("PC.Data = PC.Data or {}")
    lines.append("local T = {}")
    if compact_points:
        lines += ["-- Coordinate pairs retain identity; scalar source metadata is shared read-only.",
                  "local function pointField(point,key)",
                  '    if key=="x" then return rawget(point,1) end',
                  '    if key=="y" then return rawget(point,2) end',
                  "    return getmetatable(point)[key]", "end", "local M = {}"]
        lines += point_metadata
    lines += nodes
    lines += [namespace + "[" + lua(key) + "]=T[" + str(index) + "]" for key, index in roots]
    lines += extra
    return "\n".join(lines) + "\n"


def point_records(places, npc_id=None, object_id=None, label=None, observed=False):
    return [{"mapID": point[0], "x": point[1] / 10000, "y": point[2] / 10000,
             "npcID": npc_id, "objectID": object_id, "label": label,
             "approximate": True if observed else None, "source": "LibQuestDB"}
            for point in places]


def join_records(keys, points):
    result, seen = [], set()
    for key in keys:
        for point in points.get(key, []):
            if id(point) not in seen:
                seen.add(id(point))
                result.append(point)
    return result


def build(source: Path, output: Path, archive_sha: str | None = None, dondata: Path | None = None,
          *, client_tables: Path) -> dict:
    from forever_tables import world_areas
    core = source / "Data/Forever/_core"
    locale = source / "Data/Forever/enUS"
    license_text = (source / "LICENSE").read_text()
    if "MIT License" not in license_text or "Copyright (c) 2026 Pimptasty" not in license_text:
        raise ValueError("This importer requires the licensed official LibQuestDB release")
    for name, expected in SOURCE_SHA256.items():
        actual = hashlib.sha256((source / name).read_bytes()).hexdigest()
        if actual != expected:
            raise ValueError(f"Unreviewed data change in {name}; audit before updating the pinned manifest")
    areas = world_areas(client_tables)
    quest_rows = read_packed_table(core / "Quests.lua", "LoadQuests")
    classic_ids = set(quest_rows)
    harvest_rows = read_packed_table(core / "Harvest.lua", "LoadQuests")
    if classic_ids.intersection(harvest_rows):
        raise ValueError("Harvest must not silently replace a classic quest")
    quest_rows.update(harvest_rows)
    texts = read_packed_table(locale / "Text.lua", "LoadText")
    texts.update(read_packed_table(locale / "HarvestText.lua", "LoadText"))
    npc_names = {key: row.split(SEPARATOR)[0] for key, row in read_packed_table(locale / "NPCText.lua", "LoadNPCText").items()}
    object_names = read_packed_table(locale / "ObjectText.lua", "LoadObjectText")
    npc_spawns = read_packed_table(core / "NPCSpawns.lua", "LoadNPCSpawns")
    npc_spawns.update(read_packed_table(core / "HarvestNPCs.lua", "LoadNPCSpawns"))
    npc_names.update({key: row.split(SEPARATOR)[0] for key, row in read_packed_table(locale / "HarvestNPCText.lua", "LoadNPCText").items()})
    object_spawns = read_packed_table(core / "ObjectSpawns.lua", "LoadObjectSpawns")
    drops = read_packed_table(core / "Drops.lua", "LoadDrops")
    trigger_spawns = read_packed_table(core / "Zones.lua", "LoadAreaTriggers")
    observed = read_packed_table(core / "HarvestPlaces.lua", "LoadObjectivePlaces")
    used_npcs, used_objects, used_items, used_triggers = set(), set(), set(), set()
    quests = {}
    for quest_id, row in sorted(quest_rows.items()):
        f = row.split(SEPARATOR)
        f += [""] * (29 - len(f))
        q = {"name": texts.get(quest_id, "").split(SEPARATOR)[0] or None,
             "minLevel": None if f[0] in ("", "?") else int(f[0]),
             "level": int(f[1]) if f[1] else None,
             "coverage": "reference" if quest_id in classic_ids else "text-only"}
        for name, index in (("zoneOrSort", 2), ("requiredRaces", 3), ("requiredClasses", 4),
                            ("questFlags", 5), ("specialFlags", 6)):
            if f[index]:
                q[name] = int(f[index])
        for name, index in (("preQuestSingle", 18), ("preQuestActive", 19),
                            ("preQuestGroup", 20), ("exclusiveTo", 21)):
            if f[index]:
                q[name] = ids(f[index])
        for name, index in (("nextQuestInChain", 22), ("breadcrumbForQuestId", 23)):
            if f[index]:
                q[name] = int(f[index])
        for name, index, first in (("requiredSkill", 24, "skill"), ("requiredMinRep", 25, "faction"),
                                   ("requiredMaxRep", 26, "faction")):
            if f[index]:
                a, b = map(int, f[index].split(":"))
                q[name] = {first: a, "value": b}
        if f[28]:
            q["hidden"] = {"u": "unobtainable", "r": "retired", "s": "seasonal"}.get(f[28], f[28])
        q["source"] = "LibQuestDB"
        q["_starts"] = [("n", v) for v in ids(f[7])] + [("o", v) for v in ids(f[8])]
        q["_ends"] = [("n", v) for v in ids(f[10])] + [("o", v) for v in ids(f[11])]
        if f[9]:
            q["startItems"] = ids(f[9])
        obj = []
        for kind, index, names, used in (("monster", 12, npc_names, used_npcs), ("object", 13, object_names, used_objects),
                                         ("item", 14, {}, used_items)):
            for entity, count in pairs(f[index]):
                used.add(entity)
                obj.append({"type": kind, "id": entity, "count": count, "label": names.get(entity)})
        for entity in ids(f[17]):
            used_triggers.add(entity)
            obj.append({"type": "event", "id": entity})
        for entity in ids(f[16]):
            obj.append({"type": "spell", "id": entity})
        if f[15]:
            faction, value = map(int, f[15].split(":"))
            obj.append({"type": "reputation", "id": faction, "count": value})
        q["objectives"] = obj
        for kind, entity in q["_starts"] + q["_ends"]:
            (used_npcs if kind == "n" else used_objects).add(entity)
        quests[quest_id] = q
    # Resolve containers recursively, rather than inventing the source's position.
    def item_sources(item_id: int, visiting=None):
        visiting = set() if visiting is None else visiting
        if item_id in visiting:
            return set()
        visiting = visiting | {item_id}
        f = drops.get(item_id, "").split(SEPARATOR)
        f += [""] * (3 - len(f))
        found = {("n", entity) for entity, chance in pairs(f[0]) if chance}
        found.update(("o", entity) for entity, chance in pairs(f[1]) if chance)
        for container, chance in pairs(f[2]):
            if chance:
                found.update(item_sources(container, visiting))
        return found
    item_refs = {item: sorted(item_sources(item)) for item in sorted(used_items)}
    for refs in item_refs.values():
        for kind, entity in refs:
            (used_npcs if kind == "n" else used_objects).add(entity)
    points, skipped = {}, Counter()
    for prefix, used, packed in (("n", used_npcs, npc_spawns), ("o", used_objects, object_spawns),
                                 ("t", used_triggers, trigger_spawns)):
        for entity in sorted(used):
            locations, ignored = parse_spawns(packed[entity], areas) if entity in packed else ([], 0)
            skipped[prefix] += ignored
            points[prefix + str(entity)] = locations
    supplemented_starts = select_att_starts(quests, set(harvest_rows), points, read_att_quest_starts(dondata)) if dondata else {}
    # Record genuine native indices only for the captured Forever objectives.
    observed_rows = {}
    for quest_id, row in sorted(observed.items()):
        if quest_id not in quests:
            raise ValueError(f"Observed places without quest {quest_id}")
        objective_points = {}
        for part in row.split("|"):
            index, spawn = part.split(":", 1)
            locations, ignored = parse_spawns(spawn, areas)
            skipped["observed"] += ignored
            objective_points.setdefault(int(index), []).extend(locations)
        observed_rows[quest_id] = objective_points
        quests[quest_id]["coverage"] = "observed"
    files = [core / n for n in ("Quests.lua", "Harvest.lua", "NPCSpawns.lua", "ObjectSpawns.lua", "Drops.lua", "Zones.lua", "HarvestPlaces.lua", "HarvestNPCs.lua")]
    files += [locale / n for n in ("NPCText.lua", "ObjectText.lua", "Text.lua", "HarvestText.lua", "HarvestNPCText.lua")]
    manifest = {str(p.relative_to(source)): hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    metadata = {"name": "LibQuestDB", "version": RELEASE, "url": RELEASE_URL,
                "archiveSHA256": archive_sha or RELEASE_SHA256, "archiveVerified": archive_sha is not None, "license": "MIT", "clientBuild": "1.60.1.70938",
                "classicQuests": len(classic_ids), "foreverQuests": len(harvest_rows), "observedQuests": len(observed_rows),
                "questCount": len(quests), "instanceOrUnmappedPointsOmitted": sum(skipped.values()),
                "provenance": "Classic world-template reference on Forever map rectangles; new quests from public client API captures.",
                "files": manifest}
    if dondata:
        metadata["supplements"] = {"questStarts": {
            "name": "DonData/AllTheThings", "version": "DonData 1.7.0", "license": "MIT",
            "url": "https://github.com/WoW-Forever-Addons/dondata/tree/" + DONDATA_REVISION,
            "revision": DONDATA_REVISION, "snapshotDate": "2026-11-26", "upstreamRevision": ATT_QUEST_REVISION,
            "files": DONDATA_HASHES, "mapFrame": "Forever; converted upstream, no Era reinterpretation",
            "addedQuests": len(supplemented_starts), "addedPoints": sum(map(len, supplemented_starts.values())),
            "meaning": "Referenced single-NPC starts only; not observed objectives, finishers or live availability"}}
    generated = {"QuestCatalog": metadata,
                 "Areas": {area: {"parentAreaID": row[0], "uiMapID": map_for_area(area, areas), "instanceMapID": row[2]}
                           for area, row in sorted(areas.items())}, "Quests": {}}
    harvested_npcs = set(read_packed_table(core / "HarvestNPCs.lua", "LoadNPCs"))
    source_points = {}
    for key, places in sorted(points.items()):
        prefix, entity = key[0], int(key[1:])
        label = npc_names.get(entity) if prefix == "n" else object_names.get(entity) if prefix == "o" else None
        source_points[key] = point_records(places, entity if prefix == "n" else None,
                                           entity if prefix == "o" else None, label,
                                           prefix == "n" and entity in harvested_npcs)
    item_points = {item: join_records([kind + str(entity) for kind, entity in refs], source_points)
                   for item, refs in item_refs.items()}
    stats = Counter()
    for quest_id, q in quests.items():
        start_refs, end_refs = q.pop("_starts"), q.pop("_ends")
        objectives = q.pop("objectives")
        record = dict(q)
        record["starts"] = supplemented_starts[quest_id] if quest_id in supplemented_starts else join_records([kind + str(entity) for kind, entity in start_refs], source_points)
        record["ends"] = join_records([kind + str(entity) for kind, entity in end_refs], source_points)
        obj_parts = []
        for objective in objectives:
            kind, entity = objective["type"], objective["id"]
            if kind in ("monster", "object", "event"):
                refs = source_points.get({"monster": "n", "object": "o", "event": "t"}[kind] + str(entity))
            elif kind == "item":
                refs = item_points.get(entity)
            else:
                refs = []
            obj_parts.append({**objective, "points": refs})
        if quest_id in observed_rows:
            text_fields = texts.get(quest_id, "").split(SEPARATOR)
            for index, places in sorted(observed_rows[quest_id].items()):
                label = text_fields[index + 5] if len(text_fields) > index + 5 else None
                obj_parts.append({"type": "event", "index": index, "indexVerified": True,
                                  "label": label or None, "observed": True,
                                  "points": point_records(places, observed=True)})
        record["objectives"] = obj_parts
        generated["Quests"][quest_id] = record
        if quest_id in supplemented_starts or any(points[kind + str(entity)] for kind, entity in start_refs):
            stats["questsWithStarts"] += 1
        if any(points[kind + str(entity)] for kind, entity in end_refs):
            stats["questsWithEnds"] += 1
        if any(points.get({"monster": "n", "object": "o", "event": "t"}.get(o["type"], "") + str(o["id"])) or
               (o["type"] == "item" and any(points[kind + str(entity)] for kind, entity in item_refs[o["id"]])) for o in objectives) or quest_id in observed_rows:
            stats["questsWithObjectivePoints"] += 1
    metadata["locationCoverage"] = dict(stats)
    output.parent.mkdir(parents=True, exist_ok=True)
    reference = ROOT / "tools/reference_quests.lua"
    reference.write_text(pooled_catalog(generated), encoding="utf-8")
    # Count shared objective lists exactly as stored in the published reference.
    output.write_text(client_quests(reference, client_tables), encoding="utf-8")
    third_party = output.parent.parent / "ThirdParty" / "Licenses"
    third_party.mkdir(parents=True, exist_ok=True)
    (third_party / "LibQuestDB-LICENSE.txt").write_text(license_text, encoding="utf-8")
    print(json.dumps({**metadata, **stats, "outputBytes": output.stat().st_size}, ensure_ascii=False, indent=2))
    return metadata


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--archive", type=Path)
    group.add_argument("--source", type=Path)
    group.add_argument("--refresh-client", action="store_true", help="Reuse the checked-in quest reference")
    parser.add_argument("--client-tables", type=Path, required=True, help="Forever quest and map exports")
    parser.add_argument("--dondata", type=Path,
                        help="Pinned DonData 1.7.0 source; only the licensed ATT starter table is read")
    parser.add_argument("--output", type=Path, default=ROOT / "PahnsCodex/Data/Quests.lua")
    args = parser.parse_args()
    if args.refresh_client:
        args.output.write_text(client_quests(ROOT / "tools/reference_quests.lua", args.client_tables), encoding="utf-8")
        return
    if not args.dondata:
        parser.error("--dondata is required for a full import")
    if args.archive:
        import tempfile
        digest = hashlib.sha256(args.archive.read_bytes()).hexdigest()
        if digest != RELEASE_SHA256:
            raise SystemExit("Unexpected release SHA256; audit a newer release before updating the pinned digest")
        with tempfile.TemporaryDirectory() as temp:
            with zipfile.ZipFile(args.archive) as archive:
                names = [n for n in archive.namelist() if n.startswith("QuestDB/Data/Forever/") or n == "QuestDB/LICENSE"]
                for name in names:
                    # Selected known-prefix members cannot escape the temp directory.
                    if ".." in Path(name).parts:
                        raise SystemExit("Unsafe archive member")
                    archive.extract(name, temp)
            build(Path(temp) / "QuestDB", args.output, digest, args.dondata, client_tables=args.client_tables)
    else:
        build(args.source, args.output, dondata=args.dondata, client_tables=args.client_tables)


if __name__ == "__main__":
    main()
