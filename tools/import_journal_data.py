#!/usr/bin/env python3
"""Import attributed boss/NPC/item reference facts, without executing source Lua.

Only reviewed ATT numeric encounter/NPC calls and direct boss item calls count.
Quest rewards, nested container contents and ambiguous identities are excluded.
"""
from __future__ import annotations

import argparse
from collections import Counter
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import re
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
REVISION = "428f0e0551f468263abb7ec5a00f9fd71b3ff6f6"
REPOSITORY = "https://github.com/ATTWoWAddon/AllTheThings"
PREFIX = ".contrib/.db/forever/dungeons & raids/"
LICENSE_HASH = "955281b9174e0f66b08c8e83d31e0f38b2fcaa247ca3af92d1723d81a13cddfb"
QUESTDB_HASHES = {
    "LICENSE": "85ac4e98543aef923f6c92c1ffcf83a28d8c2140b73c007bd36ea59b211289a5",
    "Data/Forever/_core/NPCSpawns.lua": "f4a5a1641c9ae950704daafb1b90c252d9e619e3e1bba822e0b7d9604b9240a2",
    "Data/Forever/enUS/NPCText.lua": "8b9ce8d0a44e5528ab33d4d3cfcc54b045e755a21ce8b5924dc9e90068f5cf89",
}
# Exact reviewed files at REVISION. Filled after primary-source byte verification.
SOURCE_HASHES = {
    "1.0 - barrow deeps.lua": "26d517608f6fd171328773d4a7d5c5c0f8971caffcc0fd63e442fa6d6226af2e",
    "1.0 - hyjal summit.lua": "09feb3dc8bb14e6ed69f0c699546143df028a876016c6ff648bf437eeeb9d7e2",
    "1.0 - molten core.lua": "fcfa7ed151f5ce94d2034a58df02960c237925c9ee825e822e4e4ea4d0cfeca1",
    "1.0 - onyxia's lair.lua": "1108aa901fa10c9b4aa68c1f908072fa38f2ed3eb8601cb706577c60570cbe0b",
    "alcaz prison.lua": "d893f3dd2a3da7ffa7bd7aec74b84aa5d0e61c39dae7d3f64451ecc41013a107",
    "blackfathom deeps.lua": "9f58841ffc6fb899182fa81a2bc9506fce74f5a8f9a88dc6657ea3c1d639bdce",
    "blackmaw hold.lua": "586114c75498850bf2bc04face7a4f8ce68fc0e4259f24d4482c34fbe7f81c52",
    "blackrock depths.lua": "676acce731d12376ffe3fb0491486e271c4ba27f5f27247c3dda67f84f0ff228",
    "blackrock spire.lua": "ca5327c645506d7d06719090b8a8bce214b6a84d59e93af14a0e1f4c5b9576cb",
    "blackwing lair.lua": "21e84447e5208cd845189a9b3a4608e08a40f9c73d089707b6557308d0e7872a",
    "city of dalaran.lua": "cbbba9d38b021504e6a632182658fa52cf4613a63414ba42f9723f5c405a72d5",
    "dire maul.lua": "ca7881d1e92c986063d8f84e1a457b2cfd2851589404fc455f1922a895cdde01",
    "excavation site - wetlands.lua": "a97b18dda59e8de25fce21863727b36f8beefb08dce3dfd76872ae01e9affea2",
    "gnomeregan.lua": "375cebadd853544e40f20f9bb559df9314e7be00f8ef9d000bbc5c918601746a",
    "hall of thanes.lua": "783430b3f8a2657536ca7df5daa05c3765868df92bf80ac46bf5c3f32ad79be6",
    "krol'dok stronghold.lua": "73e911bb5b54b59ffa531960f16821d8190023ced48f6bf52efb0d30eb6d1964",
    "manor mistmantle.lua": "94c825ca43605dfb88af91d01237d79d76a39c50b9d56a69dec942b77f533e75",
    "maraudon.lua": "9f3a08270d5235502f142a28cee1a922eb4b463c74d6ea6893991d5b96a35bb7",
    "naxxramas.lua": "5e31fa4686596167a54b9e50b6bba02bbf217af2e64e2426b40d9884a6fd497e",
    "ragefire chasm.lua": "e799b4a2fb7c96b28e309925b976827599f43e627f2a98283486658cc3cac328",
    "razorfen downs.lua": "ef57febdf177ad48081c1f0b509b25afde02c35c6b9a6572c6518018afb548b4",
    "razorfen kraul.lua": "e3ce12ca43c62429c1facb56421bfb967e4691c30666c3bd0f7615d68d42ed4d",
    "ruins of ahn'qiraj.lua": "cd4edbda5ceb1c418eceb05c2b37f8fb4884756f27f16e955390c0990c85a365",
    "ruins of lordaeron.lua": "033cb3713c500efc41f72a9f720e4f0725d14b3d4549f0142abb3747f5cbf7d1",
    "scarlet monastery.lua": "768f9168a845bb801da449c0522167d82f58db8b2eecf0aaccbf9983b42d2dbb",
    "scholomance.lua": "bd5a4531f8ad7aeafd571e67a7449e6a35b789d3a3f523293894f98e91c636a2",
    "shadowfang keep.lua": "b0702b761b0b97104a0f383362327d4f2f1e418dfd55ee5842f4a0d4df2e7fa3",
    "stratholme.lua": "77a2c59d7d48388cac62f2cc7faf816f1502c5f6ed7b3de2082e8bc7ef769c53",
    "temple of ahn'qiraj.lua": "d665c28a6c5dde2994fe092f671e12013c15f2564e6b2539f32f11778a2ed0da",
    "the deadmines.lua": "619e635b42ec3938d840308695a8ac4c10cd74ee4541d181ebc6358ce76bd222",
    "the drowned city.lua": "2dec30bc78f7b82ee170db5aec8da47e51915b7ac4e5e21e5fc28c39f0c11fa4",
    "the shaper's terrace.lua": "edeb033d830b92eaa787cd6f6cb575f3b155f8dc594fdc613969041da55b21ac",
    "the stockade.lua": "27f4a11b1ad6f575725b139fe1c0267593de031900a3493fd3a998f553b3fc5c",
    "the temple of atal'hakkar.lua": "ef53c50f35134d3e8dc55fb3b79d86ff23211ab66e449bd5d9ac906c70bcb4c6",
    "uldaman.lua": "7473f3b658d9fd015a72ff6c5441c6be36c4faa782562f852737d866030ee949",
    "wailing caverns.lua": "edc31d0824f94cadd4c3bc614dd5309d3eea217de70f74cbc390088ce933a87b",
    "zul'farrak.lua": "2f2a47783bc121a75facd28b17d5c203a03f5784c63070b4582b680d87032cd2",
    "zul'gurub.lua": "9c897bbecc93734c8f9b877f9ff7052828d08cc5c46e5afb81295d984a578a51"
}


# These source roots name the whole game instance while PahnsCodex deliberately
# separates its wings. The game-instance identities are already established
# by Data/Dungeons.lua; the exact pinned source file AND root name must agree.
# ATT instanceroot()/inst() numbers are NOT generally game-instance IDs.
SOURCE_GAME_MAPS = {
    "blackrock spire.lua": ("Blackrock Spire", 229),
    "dire maul.lua": ("Dire Maul", 429),
    "the temple of atal'hakkar.lua": ("The Temple of Atal'hakkar", 109),
}


@dataclass
class Token:
    value: str
    start: int
    end: int


def tokens(text: str, stop_after_table=False) -> list[Token]:
    """Lexical scan only. Strings/comments remain inert and cannot run code."""
    result, i, depth = [], 0, 0
    long_pattern = re.compile(r"\[(=*)\[")
    word_pattern = re.compile(r"[A-Za-z_][A-Za-z_0-9]*|(?:\d+(?:\.\d*)?(?:[eE][+-]?\d+)?)")
    while i < len(text):
        if text[i].isspace():
            i += 1
            continue
        start = i
        comment = text.startswith("--", i)
        if comment:
            i += 2
        long = long_pattern.match(text, i)
        if long:
            close = "]" + long.group(1) + "]"
            end = text.find(close, i + len(long.group(0)))
            if end < 0:
                raise ValueError("Unterminated Lua long string/comment")
            i = end + len(close)
            if not comment:
                result.append(Token("<long-string>", start, i))
            continue
        if comment:
            end = text.find("\n", i)
            i = len(text) if end < 0 else end + 1
            continue
        if text[i] in "\"'":
            quote = text[i]
            i += 1
            while i < len(text):
                if text[i] == "\\":
                    i += 2
                elif text[i] == quote:
                    i += 1
                    break
                else:
                    i += 1
            else:
                raise ValueError("Unterminated Lua string")
            result.append(Token(text[start:i], start, i))
            continue
        match = word_pattern.match(text, i)
        if match:
            i += len(match.group(0))
        else:
            i += 1
        result.append(Token(text[start:i], start, i))
        if stop_after_table:
            if text[start:i] == "{":
                depth += 1
            elif text[start:i] == "}":
                depth -= 1
                if depth == 0:
                    return result
    return result


def pairs(stream: list[Token]) -> dict[int, int]:
    stack, result = [], {}
    closing = {")": "(", "}": "{", "]": "["}
    for i, token in enumerate(stream):
        if token.value in ("(", "{", "["):
            stack.append(i)
        elif token.value in closing:
            if not stack or stream[stack[-1]].value != closing[token.value]:
                raise ValueError("Unbalanced source punctuation")
            start = stack.pop()
            result[start] = i
    if stack:
        raise ValueError("Unclosed source punctuation")
    return result


class LiteralReader:
    """Read our generated constant table; reject calls or executable expressions."""
    def __init__(self, text: str, pool: dict | None = None, point_metadata: dict | None = None):
        self.stream = tokens(text, stop_after_table=point_metadata is None)
        self.i = 0
        self.pool = pool
        self.point_metadata = point_metadata

    def value(self):
        token = self.stream[self.i].value
        self.i += 1
        if token == "{":
            result, index = {}, 1
            while self.stream[self.i].value != "}":
                if self.stream[self.i].value == "[":
                    self.i += 1
                    key = self.value()
                    self.expect("]")
                    self.expect("=")
                    result[key] = self.value()
                elif self.i + 1 < len(self.stream) and self.stream[self.i + 1].value == "=":
                    key = self.stream[self.i].value
                    self.i += 2
                    result[key] = self.value()
                else:
                    result[index] = self.value()
                    index += 1
                if self.stream[self.i].value in (",", ";"):
                    self.i += 1
                elif self.stream[self.i].value != "}":
                    raise ValueError("Expected constant-table separator")
            self.i += 1
            return result
        if token == "-":
            return -self.value()
        if token == "true":
            return True
        if token == "false":
            return False
        if token == "nil":
            return None
        if token == "setmetatable" and self.point_metadata is not None:
            # Parse our exact generated coordinate constructor as inert facts;
            # no function, metatable callback or source Lua is ever executed.
            self.expect("(")
            pair = self.value()
            self.expect(",")
            self.expect("M"); self.expect("[")
            key = self.value()
            self.expect("]"); self.expect(")")
            if type(key) is not int or key not in self.point_metadata or not isinstance(pair, dict) or set(pair)!={1,2}:
                raise ValueError("Invalid generated coordinate pair")
            if any(type(v) not in (int,float) or not 0<=v<=1 for v in pair.values()):
                raise ValueError("Invalid generated coordinate value")
            result = dict(self.point_metadata[key])
            result.update(x=pair[1],y=pair[2])
            return result
        if token == "T" and self.pool is not None:
            self.expect("[")
            key=self.value()
            self.expect("]")
            if type(key) is not int or key not in self.pool:
                raise ValueError("Unknown or forward generated-table reference")
            return self.pool[key]
        if token.startswith('"'):
            return json.loads(token)
        if re.fullmatch(r"\d+(?:\.\d*)?(?:[eE][+-]?\d+)?", token):
            return float(token) if any(c in token for c in ".eE") else int(token)
        raise ValueError(f"Nonliteral value: {token}")

    def expect(self, value: str):
        if self.stream[self.i].value != value:
            raise ValueError(f"Expected {value}")
        self.i += 1


def own_table(path: Path, assignment: str) -> dict:
    text = path.read_text(encoding="utf-8")
    parts=assignment.split('.')
    pattern=re.escape(parts[0])+''.join(r'(?:\.'+re.escape(part)+r'|\["'+re.escape(part)+r'"\])' for part in parts[1:])
    match = re.search(pattern + r"\s*=\s*", text)
    if not match:
        raise ValueError(f"Missing generated assignment {assignment}")
    reference=re.match(r'T\[(\d+)\]',text[match.end():])
    if reference:
        wanted=int(reference[1]);pool={}
        metadata = {}
        for entry in re.finditer(r'^M\[(\d+)\]=',text,re.M):
            key=int(entry[1]);end=text.find('\n',entry.end())
            literal=text[entry.end():end if end>=0 else len(text)]
            prefix='{__index=pointField,__pahnStaticPoint=true,'
            if key in metadata or not literal.startswith(prefix):
                raise ValueError('Invalid generated point metadata')
            metadata[key]=LiteralReader('{'+literal[len(prefix):]).value()
        for entry in re.finditer(r'^T\[(\d+)\]=',text,re.M):
            key=int(entry[1])
            if key in pool:raise ValueError('Duplicate generated-table reference')
            end=text.find('\n',entry.end())
            pool[key]=LiteralReader(text[entry.end():end if end>=0 else len(text)],pool,metadata or None).value()
            if key==wanted:
                result=pool[key]
                bank=re.search(r'^PC\.Data\.QuestPointBank=("[0-9a-f]*")$',text,re.M)
                if assignment=="PC.Data.Quests" and bank:
                    from quest_point_storage import expand_points
                    return expand_points({"Quests":result,"QuestPointBank":json.loads(bank[1]),
                        "QuestPointFields":own_table(path,"PC.Data.QuestPointFields")})["Quests"]
                return result
        raise ValueError('Missing generated-table reference')
    return LiteralReader(text[match.end():]).value()


def normal_name(value: str) -> str:
    value = re.sub(r"\|c[0-9a-fA-F]{8}|\|r", "", value)
    return " ".join(unicodedata.normalize("NFKC", value).split()).casefold()


def comment_name(text: str, brace: Token) -> str:
    line = text[brace.end:text.find("\n", brace.end) if "\n" in text[brace.end:] else len(text)]
    match = re.match(r"\s*--\s*(.*?)\s*$", line)
    return match.group(1) if match else ""


def calls(text: str) -> list[dict]:
    stream = tokens(text)
    ends = pairs(stream)
    result = []
    for i in range(len(stream) - 4):
        if (re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", stream[i].value)
                and stream[i + 1].value == "(" and i + 1 in ends):
            end = ends[i + 1]
            # Numeric/symbol first argument followed by a table. Other calls
            # still serve as ancestor boundaries for excluding reward content.
            table = i + 4 if stream[i + 3].value == "," and stream[i + 4].value == "{" else None
            node = {"kind": stream[i].value, "arg": stream[i + 2].value,
                    "start": i, "end": end, "table": table}
            if table is not None:
                node["tableEnd"] = ends[table]
                node["name"] = comment_name(text, stream[table])
                fields, list_fields, j = {}, {}, table + 1
                while j < ends[table]:
                    if stream[j].value in ("{", "(", "["):
                        j = ends[j] + 1
                        continue
                    if j + 2 < ends[table] and stream[j + 1].value == "=":
                        if stream[j + 2].value.isdigit():
                            fields[stream[j].value] = int(stream[j + 2].value)
                        elif stream[j].value == "crs" and stream[j + 2].value == "{":
                            values = [token.value for token in stream[j + 3:ends[j + 2]]]
                            if all(value.isdigit() or value in (",", ";") for value in values):
                                list_fields["crs"] = [int(value) for value in values if value.isdigit() and int(value) > 0]
                    j += 1
                node["fields"] = fields
                node["listFields"] = list_fields
            result.append(node)
    return result


def source_bosses(text: str, areas: dict, source_file: str = "") -> list[dict]:
    nodes = calls(text)
    result = []
    for boss in nodes:
        shared = boss["kind"] == "n" and boss["arg"] == "COMMON_BOSS_DROPS"
        if boss["kind"] not in ("n", "e") or (not shared and (not boss["arg"].isdigit() or int(boss["arg"]) <= 0)) or boss["table"] is None:
            continue
        ancestors = [n for n in nodes if n["start"] < boss["start"] < n["end"]]
        roots = [n for n in ancestors if n["kind"] in ("instanceroot", "inst") and n["table"] is not None]
        if len(roots) != 1 or any(n["kind"] in ("q", "ach", "objective", "i", "recipe")
            or n["kind"]=="o" and boss["kind"]!="e" for n in ancestors):
            continue
        root = roots[0]
        area = areas.get(root["fields"].get("zoneTextAreaID"), {})
        game_map = area.get("instanceMapID")
        whole_instance = SOURCE_GAME_MAPS.get(source_file)
        if (not game_map or game_map <= 1) and whole_instance and normal_name(root["name"]) == normal_name(whole_instance[0]):
            game_map = whole_instance[1]
        creature_ids = (boss.get("listFields", {}).get("crs", []) if shared else
                        [int(boss["arg"])] if boss["kind"] == "n" else
                        [boss["fields"]["creatureID"]] if boss["fields"].get("creatureID") else
                        boss.get("listFields", {}).get("crs", []))
        drops = []
        for item in nodes:
            if item["kind"] != "i" or not item["arg"].isdigit() or int(item["arg"]) <= 0 or not boss["start"] < item["start"] < boss["end"]:
                continue
            between = [n for n in nodes if boss["start"] < n["start"] < item["start"] < n["end"]]
            if not between:
                drops.append(int(item["arg"]))
        result.append({"kind": boss["kind"], "sourceID": boss["arg"] if shared else int(boss["arg"]), "name": boss["name"],
                       "sharedLoot": shared,
                       "rootName": root["name"], "instanceID": game_map if game_map and game_map > 1 else None,
                       "creatureID": creature_ids[0] if len(set(creature_ids)) == 1 else None,
                       "creatureIDs": sorted(set(creature_ids)),
                       "itemIDs": sorted(set(drops))})
    return result


def build_records(dungeons: dict, sources: dict[str, str], areas: dict, npc_records: dict | None = None,
                  npc_names: dict | None = None) -> tuple[dict, dict]:
    imported = []
    for filename, text in sorted(sources.items()):
        for boss in source_bosses(text, areas, filename):
            boss["sourceFile"] = filename
            imported.append(boss)
    records, stats = {}, Counter()
    for dungeon in dungeons.values():
        stops = {}
        for route in dungeon["routes"].values():
            for stop in route["stops"].values():
                if stop.get("kind") in ("boss", "rare", "optional"):
                    stops[stop["id"]] = stop
        for stop in stops.values():
            stats["routeBossRecords"] += 1
            context_all = [boss for boss in imported if (boss["instanceID"] == dungeon["instanceID"]
                           or boss["instanceID"] is None and normal_name(boss["rootName"]) == normal_name(dungeon["name"]))]
            context = [boss for boss in context_all if not boss["sharedLoot"]]
            known_npc = (npc_records or {}).get(dungeon["id"], {}).get(stop["id"], {}).get("creatureID")
            # A pinned NPC name can establish identity even when that database
            # has no spawn row: the active ATT root supplies the same-instance
            # evidence and its creature list supplies the exact numeric ID.
            if not known_npc and npc_names:
                candidates = {npc for boss in context_all for npc in boss["creatureIDs"]
                              if normal_name(npc_names.get(npc, "")) == normal_name(stop["name"])}
                if len(candidates) == 1:
                    known_npc = next(iter(candidates))
            shared = [boss for boss in context_all if boss["sharedLoot"] and known_npc in boss["creatureIDs"]]
            encounter_ids = set(stop.get("encounterIDs", {}).values())
            matches = [boss for boss in context if boss["kind"] == "e" and boss["sourceID"] in encounter_ids
                       and normal_name(boss["name"]) == normal_name(stop["name"])]
            method = "encounterID"
            if not matches and known_npc:
                by_npc = [boss for boss in context if known_npc in boss["creatureIDs"]]
                if by_npc:
                    matches, method = by_npc, "npcID"
            if not matches:
                by_name = [boss for boss in context if normal_name(boss["name"]) == normal_name(stop["name"])]
                # The exact name must identify a single source boss in this
                # explicit instance. No fuzzy aliases or cross-instance join.
                if len(by_name) == 1:
                    matches, method = by_name, "instance-name"
            if not matches and shared:
                matches, method = shared[:1], "shared-npcID"
            if not matches:
                stats["unmatchedRouteBossRecords"] += 1
                continue
            if len(matches) > 1:
                facts = {(normal_name(b["name"]), tuple(b["creatureIDs"]), tuple(b["itemIDs"])) for b in matches}
                if len(facts) != 1:
                    stats["ambiguousRouteBossRecords"] += 1
                    stats["unmatchedRouteBossRecords"] += 1
                    continue
                matches = matches[:1]
            creatures = ({known_npc} if method in ("npcID", "shared-npcID") else
                         {boss["creatureID"] for boss in matches if boss["creatureID"]})
            items = sorted({item for boss in matches + shared for item in boss["itemIDs"]})
            if not items and len(creatures) != 1:
                stats["unmatchedRouteBossRecords"] += 1
                continue
            first = matches[0]
            record = {"name": stop["name"], "itemIDs": items, "reference": True,
                      "unfilteredReference": True, "matchedBy": method,
                      "sourceKey": f"ATT:{first['sourceFile']}:{first['kind']}:{first['sourceID']}",
                      "sourceFile": first["sourceFile"]}
            if len(creatures) == 1:
                record["creatureID"] = next(iter(creatures))
            if method in ("npcID", "shared-npcID"):
                record["identitySourceKey"] = f"LibQuestDB:npc:{known_npc}"
                if len(first["creatureIDs"]) > 1:
                    record["sourceCreatureIDs"] = first["creatureIDs"]
                    record["sharedEncounterLoot"] = True
            if shared:
                record["sharedSourceKeys"] = sorted({f"ATT:{boss['sourceFile']}:shared:{boss['sourceID']}" for boss in shared})
            if len(matches) == 1 and first["kind"] == "e":
                record["sourceBossID"] = first["sourceID"]
                record["sourceIDType"] = "ATT-e"
            records.setdefault(dungeon["id"], {})[stop["id"]] = record
            stats["matchedRouteBossRecords"] += 1
            stats[method + "Matches"] += 1
            stats["withLoot"] += bool(items)
            stats["withCreature"] += "creatureID" in record
    stats["dungeonsWithReferences"] = len(records)
    stats["dungeonCount"] = len(dungeons)
    stats["uniqueItems"] = len({item for bosses in records.values() for r in bosses.values() for item in r["itemIDs"]})
    return records, dict(stats)


def add_npc_references(records: dict, dungeons: dict, areas: dict, names: dict, spawns: dict) -> dict:
    """Add model-only Classic template identities; never invent a loot list."""
    lookup = {}
    for npc, row in spawns.items():
        if npc <= 0 or not names.get(npc):
            continue
        for location in row.split(chr(31)):
            match = re.fullmatch(r"(\d+):[-\d,;]+", location)
            if not match:
                continue
            area = areas.get(int(match.group(1)), {})
            instance = area.get("instanceMapID")
            if instance and instance > 1:
                lookup.setdefault((instance, normal_name(names[npc])), set()).add(npc)
    for dungeon in dungeons.values():
        for route in dungeon["routes"].values():
            for stop in route["stops"].values():
                if stop.get("kind") not in ("boss", "rare", "optional"):
                    continue
                old = records.get(dungeon["id"], {}).get(stop["id"])
                if old and old.get("creatureID"):
                    continue
                candidates = lookup.get((dungeon["instanceID"], normal_name(stop["name"])), set())
                if len(candidates) != 1:
                    continue
                npc = next(iter(candidates))
                if old is None:
                    old = {"name": stop["name"], "itemIDs": [], "lootUnavailable": True,
                           "reference": True, "unfilteredReference": True, "matchedBy": "instance-name",
                           "sourceKey": f"LibQuestDB:npc:{npc}", "sourceFile": "Data/Forever/_core/NPCSpawns.lua"}
                    records.setdefault(dungeon["id"], {})[stop["id"]] = old
                old["creatureID"] = npc
                old["creatureSourceKey"] = f"LibQuestDB:npc:{npc}"
                old["creatureReferenceFlavor"] = "Classic world-template identity on Forever instance areas"
    return records


def final_stats(records: dict, dungeons: dict, att_stats: dict) -> dict:
    result = {"routeBossRecords": att_stats["routeBossRecords"], "dungeonCount": len(dungeons),
              "dungeonsWithReferences": len(records), "attMatchedRouteBossRecords": att_stats["matchedRouteBossRecords"],
              "attNumericAndNameMatches": att_stats.get("encounterIDMatches", 0),
              "attUniqueNameMatches": att_stats.get("instance-nameMatches", 0),
              "attNPCMatches": att_stats.get("npcIDMatches", 0),
              "attSharedNPCMatches": att_stats.get("shared-npcIDMatches", 0)}
    rows = [r for bosses in records.values() for r in bosses.values()]
    result["matchedRouteBossRecords"] = len(rows)
    result["unmatchedRouteBossRecords"] = result["routeBossRecords"] - len(rows)
    result["withLoot"] = sum(bool(r["itemIDs"]) for r in rows)
    result["withCreature"] = sum("creatureID" in r for r in rows)
    result["questDBCreatureMatches"] = sum("creatureSourceKey" in r for r in rows)
    result["modelOnlyRecords"] = sum(r.get("lootUnavailable") is True for r in rows)
    result["uniqueItems"] = len({i for r in rows for i in r["itemIDs"]})
    return result


def render(records: dict, stats: dict) -> str:
    from import_dungeon_data import lua_value
    catalog = {"source": "AllTheThings", "revision": REVISION, "sourceURL": REPOSITORY,
               "sourcePathPrefix": PREFIX, "license": "MIT", "licenseSHA256": LICENSE_HASH,
               "files": SOURCE_HASHES, "wholeInstanceContexts": {name: {"sourceRoot": row[0], "instanceID": row[1]} for name, row in SOURCE_GAME_MAPS.items()},
               "reference": True, "verifiedInClient": False,
               "completeLootCatalog": False, "stats": stats,
               "npcIdentitySupplement": {"name": "LibQuestDB", "version": "QuestDB-v0.2.0", "license": "MIT",
                   "url": "https://mediafilez.forgecdn.net/files/9768/606/QuestDB-QuestDB-v0.2.0.zip",
                   "archiveSHA256": "f61039d23b5cee0e25c5fda9cc104528c313e91106cb1d36d2e364ad11681622",
                   "files": QUESTDB_HASHES, "scope": "NPC identities only; no loot/probability import",
                   "referenceFlavor": "Classic world-template identities on Forever instance areas"}}
    return ("-- Generated by tools/import_journal_data.py. Static boss/NPC/item references only.\n"
            "-- AllTheThings Copyright (c) 2026 AllTheThings WoW Addon, MIT.\n"
            "-- Additional NPC identities: LibQuestDB Copyright (c) 2026 Pimptasty, MIT.\n"
            "-- See ThirdParty/Notices/NOTICE-Journal.md and AllTheThings-LICENSE.txt.\n"
            "-- References are partial/unfiltered; an absent item is not evidence of no drop.\n"
            "local _, PC = ...\nPC.Data = PC.Data or {}\n"
            "PC.Data.JournalCatalog = " + lua_value(catalog) + "\n"
            "PC.Data.JournalBosses = " + lua_value(records) + "\n")


def read_sources(source: Path) -> dict[str, str]:
    folder = source / PREFIX if (source / PREFIX).is_dir() else source
    license_raw = (source / "LICENSE").read_bytes()
    if hashlib.sha256(license_raw).hexdigest() != LICENSE_HASH:
        raise ValueError("Unreviewed ATT license")
    if not SOURCE_HASHES:
        raise ValueError("No reviewed source hashes pinned")
    sources = {}
    for filename, expected in SOURCE_HASHES.items():
        raw = (folder / filename).read_bytes()
        if hashlib.sha256(raw).hexdigest() != expected:
            raise ValueError(f"Unreviewed source bytes: {filename}")
        sources[filename] = raw.decode("utf-8-sig")
    return sources


def read_questdb(source: Path) -> tuple[dict, dict]:
    from import_quest_data import read_packed_table
    for filename, expected in QUESTDB_HASHES.items():
        if hashlib.sha256((source / filename).read_bytes()).hexdigest() != expected:
            raise ValueError(f"Unreviewed NPC identity source: {filename}")
    names = {key: row.split(chr(31))[0] for key, row in read_packed_table(source / "Data/Forever/enUS/NPCText.lua", "LoadNPCText").items()}
    spawns = read_packed_table(source / "Data/Forever/_core/NPCSpawns.lua", "LoadNPCSpawns")
    return names, spawns


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True, help="Pinned ATT checkout or reviewed flat source-file folder")
    parser.add_argument("--quest-db", type=Path, required=True, help="Exact LibQuestDB QuestDB-v0.2.0 extracted release")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    sources = read_sources(args.source)
    own = own_table(ROOT / "PahnsCodex/Data/Dungeons.lua", "PC.DungeonData")
    areas = own_table(ROOT / "PahnsCodex/Data/Quests.lua", "PC.Data.Areas")
    names, spawns = read_questdb(args.quest_db)
    identities = add_npc_references({}, own["dungeons"], areas, names, spawns)
    records, stats = build_records(own["dungeons"], sources, areas, identities, names)
    add_npc_references(records, own["dungeons"], areas, names, spawns)
    stats = final_stats(records, own["dungeons"], stats)
    generated = render(records, stats)
    target = ROOT / "PahnsCodex/Data/DungeonGuide.lua"
    if args.check:
        if target.read_text(encoding="utf-8") != generated:
            raise SystemExit("Generated journal references are stale")
    else:
        target.write_text(generated, encoding="utf-8")
    print(json.dumps(stats, sort_keys=True))


if __name__ == "__main__":
    main()
