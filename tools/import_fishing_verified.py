#!/usr/bin/env python3
"""Emit reviewed numeric ranges from the current Forever fishing guide."""
import argparse
import hashlib
import json
from pathlib import Path
from import_dungeon_data import lua_value
from forever_tables import BUILD, HASHES, rows

ROOT=Path(__file__).resolve().parents[1]


def reviewed_facts():
    raw=(ROOT/'tools/fishing_verified_facts.json').read_bytes()
    manifest=json.loads((ROOT/'tools/fishing_verified_manifest.json').read_text())
    if hashlib.sha256(raw).hexdigest()!=manifest['factsSHA256']:
        raise ValueError('Unreviewed fishing facts')
    facts=json.loads(raw)
    if facts['kind']!='reviewed-forever-fishing-guide':raise ValueError('Unexpected fishing facts')
    zones={int(k):v for k,v in facts['zones'].items()}
    additional=facts.get('additionalSources',{})
    for area,row in zones.items():
        if area<=0 or type(row['min'])is not int or type(row['full'])is not int or not 0<row['min']<=row['full']<=500:
            raise ValueError('Invalid fishing range')
        if row.get('sourceVerified')is not True:raise ValueError('Unreviewed fishing range')
        if row.get('sourceURL'):
            source=additional.get(row.get('sourceName'))
            if not source or source['sourceURL']!=row['sourceURL'] or source['sourceSHA256']!=row.get('sourceSHA256'):
                raise ValueError('Undocumented supplemental fishing source')
            if str(area)not in source['explicitZones'] or source['explicitZones'][str(area)]!={'min':row['min'],'full':row['full']}:
                raise ValueError('Supplemental range is not an explicit published zone row')
    return facts, zones


def build():
    facts, zones = reviewed_facts()
    catalog={k:facts[k]for k in ('date','sourceURL','sourceSHA256','sourceDateModified')}
    catalog['sourceVerified']=True
    return ('-- Generated from reviewed numeric Forever guide facts. No guide text or HTML.\n'
            '-- See ThirdParty/Notices/NOTICE-Fishing-Verified.md.\nlocal _,PC=...\nPC.Data=PC.Data or {}\n'
            'PC.Data.FishingGuideCatalog='+lua_value(catalog)+'\n'
            'PC.Data.FishingGuideZones='+lua_value(zones)+'\n')


def build_reference(tables, existing):
    """Keep OneCast samples separate from published fishing ranges."""
    _, zones = reviewed_facts()
    # Riverglades and Zephras Isle already use their own observed map records.
    wanted = zones.keys() - {16591, 16593}
    areas = {int(r["ID"]): r for r in rows(tables, "AreaTable") if int(r["ID"]) in wanted}
    groups = {"zones": [], "subzones": []}
    for area in sorted(wanted):
        parent = int(areas[area]["ParentAreaID"])
        name = areas[area]["AreaName_lang"]
        if not name or (parent and parent not in wanted):
            raise ValueError(f"Unmapped fishing area {area}")
        suffix = f",parentAreaID={parent}" if parent else ""
        low, high = zones[area]["min"], zones[area]["full"]
        groups["subzones" if parent else "zones"].append(
            f"        [{area}]={{name={json.dumps(name, ensure_ascii=False)},min={low},full={high}{suffix}}},")
    if len(groups["zones"]) != 53 or len(groups["subzones"]) != 5:
        raise ValueError("Unexpected fishing area coverage")
    lines = [
        "-- Areas from Blizzard AreaTable and ranges from the reviewed Forever guides.",
        "-- tools/import_fishing_verified.py generates the area index and preserves the observations below.",
        "-- OneCast samples and historical credits are in ThirdParty/Notices/NOTICE-Fishing.txt.",
        "local _, PC = ...", "PC.Data = PC.Data or {}", "PC.Data.Fishing = {",
        '    source="Blizzard AreaTable",',
        f'    sourceURL="https://wago.tools/db2/AreaTable/csv?build={BUILD}",',
        f'    sourceRevision="{BUILD}",',
        f'    sourceSHA256="{HASHES["AreaTable"]}",',
        "    isReference=true, verifiedForever=false,",
    ]
    for key, entries in groups.items():
        lines.extend(["    " + key + "={", *entries, "    },"])
    marker = "    observations={"
    if existing.count(marker) != 1:
        raise ValueError("Missing or ambiguous OneCast observations")
    return "\n".join(lines) + "\n" + existing[existing.index(marker):]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--client-tables", type=Path, help="Forever CSV directory for the area index")
    args = parser.parse_args()
    folder = ROOT / "PahnsCodex/Data"
    outputs = {folder / "FishingVerified.lua": build()}
    if args.client_tables:
        target = folder / "Fishing.lua"
        outputs[target] = build_reference(args.client_tables, target.read_text(encoding="utf-8"))
    elif not args.check:
        parser.error("--client-tables is required to regenerate both fishing tables")
    for target, result in outputs.items():
        if args.check:
            if target.read_text(encoding="utf-8") != result:
                raise SystemExit(f"{target.name} is stale")
        else:
            target.write_text(result, encoding="utf-8")
    print("Reviewed Forever fishing ranges verified.")
