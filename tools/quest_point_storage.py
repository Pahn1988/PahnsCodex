"""Lossless, fixed-width quest point storage; no whole-catalog runtime decode."""
from __future__ import annotations

class QuestPointList(dict):
    """Keep point-reference arrays separate from arrays of quest/item IDs."""
    _quest_point_list = True


def expand_points(data: dict) -> dict:
    bank = data.pop("QuestPointBank", None)
    fields = data.pop("QuestPointFields", None)
    data.pop("QuestStarterIndex", None)
    data.pop("QuestOverviewStarterIndex", None)
    data.pop("QuestPointCount", None)
    if bank is None:
        return data
    if not isinstance(bank, str) or len(bank) % 12 or not isinstance(fields, dict):
        raise ValueError("Invalid fixed-width quest point bank")
    points = {}

    def expand_list(rows):
        if not isinstance(rows, dict):
            return
        for key, value in list(rows.items()):
            if type(value) not in (int, float):
                continue
            identifier = int(value)
            if identifier != value or not 1 <= identifier <= len(bank) // 12:
                raise ValueError("Invalid quest point reference")
            if identifier not in points:
                row = bank[(identifier - 1) * 12:identifier * 12]
                metadata = int(row[:4], 16)
                if metadata not in fields:
                    raise ValueError("Unknown quest point metadata")
                point = dict(fields[metadata])
                point.update(x=int(row[4:8], 16) / 10000, y=int(row[8:12], 16) / 10000)
                points[identifier] = point
            rows[key] = points[identifier]

    for quest in data.get("Quests", {}).values():
        for key in ("starts", "ends", "referenceStarts", "referenceEnds"):
            expand_list(quest.get(key))
        for objective in quest.get("objectives", {}).values():
            expand_list(objective.get("points"))
    return data


def pack_points(data: dict) -> tuple[dict, str]:
    """Keep exact source identity, order, fields and floating-point values.

    Only coordinates exactly representable at the source's four decimal places
    use the bank. Higher precision records keep their original table values.
    """
    memo, fields, field_keys, packed = {}, {}, {}, []
    point_lists = set()
    for quest in data.get("Quests", {}).values():
        for key in ("starts", "ends", "referenceStarts", "referenceEnds"):
            if isinstance(quest.get(key), (dict, list, tuple)):
                point_lists.add(id(quest[key]))
        objectives=quest.get("objectives", {})
        for objective in (objectives.values() if isinstance(objectives,dict) else objectives):
            if isinstance(objective.get("points"), (dict, list, tuple)):
                point_lists.add(id(objective["points"]))

    def visit(value):
        if not isinstance(value, (dict, list, tuple)):
            return value
        identity = id(value)
        if identity in memo:
            return memo[identity]
        point = isinstance(value, dict) and all(key in value for key in ("mapID", "x", "y"))
        if point and all(type(value[k]) in (int, float) and 0 <= value[k] <= 1
                         and round(value[k] * 10000) / 10000 == value[k] for k in ("x", "y")):
            metadata = {k: v for k, v in value.items() if k not in ("x", "y")}
            if all(not isinstance(v, (dict, list, tuple)) for v in metadata.values()):
                key = tuple(sorted((k, type(v).__name__, v) for k, v in metadata.items()))
                field_id = field_keys.get(key)
                if field_id is None:
                    field_id = len(fields) + 1
                    if field_id > 65535:
                        raise ValueError("Quest point metadata exceeds fixed-width capacity")
                    fields[field_id] = metadata
                    field_keys[key] = field_id
                packed.append(f"{field_id:04x}{round(value['x']*10000):04x}{round(value['y']*10000):04x}")
                memo[identity] = len(packed)
                return memo[identity]
        result = QuestPointList() if identity in point_lists else {}
        memo[identity] = result
        items = value.items() if isinstance(value, dict) else enumerate(value, 1)
        for key, child in sorted(items, key=lambda pair: (isinstance(pair[0], str), pair[0])):
            result[key] = visit(child)
        return result

    # Generate the starter lookup from original facts, without decoding points
    # or scanning every quest after login.
    index, overview_index = {}, {}
    for identifier, quest in sorted(data.get("Quests", {}).items()):
        if quest.get("hidden"):
            continue
        starts = quest.get("starts", {})
        starts = starts.values() if isinstance(starts, dict) else starts
        for map_id in sorted({p["mapID"] for p in starts if isinstance(p, dict) and "mapID" in p}):
            index.setdefault(map_id, []).append(identifier)
        references=quest.get("referenceStarts", {})
        references=references.values() if isinstance(references,dict) else references
        for map_id in sorted({p["mapID"] for p in references if isinstance(p,dict) and "mapID" in p}):
            overview_index.setdefault(map_id, []).append(identifier)
    result = visit(data)
    result["QuestPointFields"] = fields
    result["QuestStarterIndex"] = index
    result["QuestOverviewStarterIndex"] = {map_id:sorted(set(index.get(map_id,[])+overview_index.get(map_id,[])))
        for map_id in sorted(set(index)|set(overview_index))}
    return result, "".join(packed)


def confirmed_catalog(data: dict) -> dict:
    """Keep confirmed targets and separate opt-in questgiver/finisher references."""
    import copy
    result=copy.deepcopy(data)
    removed=0
    for quest in result.get("Quests",{}).values():
        observed=quest.get("coverage")=="observed"
        def confirmed(rows):
            nonlocal removed
            values=list(rows.values()) if isinstance(rows,dict) else list(rows)
            kept=[p for p in values if p.get("confirmed") is True or observed and p.get("reference") is not True]
            removed+=len(values)-len(kept)
            return {i:p for i,p in enumerate(kept,1)}
        for key,reference_key in (("starts","referenceStarts"),("ends","referenceEnds")):
            rows=quest.get(key,{})
            values=list(rows.values()) if isinstance(rows,dict) else list(rows)
            references=[p for p in values if not (p.get("confirmed") is True or observed and p.get("reference") is not True)]
            if references:
                quest[reference_key]={i:p for i,p in enumerate(references,1)}
            quest[key]=confirmed(rows)
        objectives=quest.get("objectives",{})
        for objective in (objectives.values() if isinstance(objectives,dict) else objectives):
            objective["points"]=confirmed(objective.get("points",{}))
    result.setdefault("QuestCatalog",{})["unconfirmedPointReferencesExcluded"]=removed
    counts={"questsWithStarts":0,"questsWithEnds":0,"questsWithObjectivePoints":0}
    for quest in result.get("Quests",{}).values():
        counts["questsWithStarts"]+=bool(quest.get("starts"))
        counts["questsWithEnds"]+=bool(quest.get("ends"))
        objectives=quest.get("objectives",{})
        counts["questsWithObjectivePoints"]+=any(o.get("points") for o in (objectives.values() if isinstance(objectives,dict) else objectives))
    result["QuestCatalog"]["sourceLocationCoverage"]=result["QuestCatalog"].get("locationCoverage",{})
    result["QuestCatalog"]["locationCoverage"]=counts
    result["QuestCatalog"]["overviewLocationCoverage"]={
        "questsWithReferencedStarts":sum(bool(q.get("referenceStarts")) for q in result.get("Quests",{}).values()),
        "questsWithReferencedEnds":sum(bool(q.get("referenceEnds")) for q in result.get("Quests",{}).values())}
    return result
