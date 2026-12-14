#!/usr/bin/env python3
"""Measure the project's static data in a separate development Lua 5.1 VM.

The paused-collector load footprint includes temporary allocations, not a WoW
high-water measurement. Retained values are measured after host-only collection.
Nothing is added to the addon manifest or run in the game client.
"""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import statistics
from time import perf_counter
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]


def data_files() -> list[Path]:
    addon = ROOT / "PahnsCodex"
    manifest = (addon / "PahnsCodex.toc").read_text(encoding="utf-8").splitlines()
    return [addon / line for line in manifest if line.startswith("Data/") and line.endswith(".lua")]


def profile_files(paths: list[Path], runs: int) -> list[dict]:
    """Measure each file's net contribution after loading its prerequisites."""
    requested = {p.resolve(): [] for p in paths}
    manifest = data_files()
    last = max((i for i, p in enumerate(manifest) if p in requested), default=-1)
    ordered = manifest[:last + 1] + [p for p in requested if p not in manifest]
    for _ in range(runs):
        runtime = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
        runtime.execute("pc={Util={}}")
        load = runtime.eval("function(path) assert(loadfile(path))('PahnsCodex',pc) end")
        load(str(ROOT / "PahnsCodex/Core/Localization.lua"))
        load(str(ROOT / "PahnsCodex/Quests/QuestPoints.lua"))
        count = runtime.eval("""function()
            local seen,tables,slots={},0,0
            local function visit(value)
                if type(value)~='table' or seen[value] then return end
                seen[value]=true;tables=tables+1
                for key,child in pairs(value)do slots=slots+1;visit(key);visit(child)end
                visit(getmetatable(value))
            end
            visit(pc);return tables,slots
        end""")
        measure = runtime.eval("function() collectgarbage('collect');return collectgarbage('count') end")
        for path in ordered:
            if path not in requested:
                load(str(path))
                continue
            initial_tables, initial_slots = count()
            before = measure()
            runtime.execute("collectgarbage('stop')")
            start = perf_counter()
            load(str(path))
            seconds = perf_counter() - start
            cold = runtime.eval("collectgarbage('count')") - before
            runtime.execute("collectgarbage('restart')")
            retained = measure() - before
            tables, slots = count()
            requested[path].append((cold / 1024, retained / 1024, seconds,
                                    tables - initial_tables, slots - initial_slots))
    result = []
    for path in paths:
        samples = requested[path.resolve()]
        result.append({"file": str(path), "file_bytes": path.stat().st_size,
                       "load_footprint_mib_gc_paused": round(statistics.median(v[0] for v in samples), 4),
                       "retained_mib_after_host_gc": round(statistics.median(v[1] for v in samples), 4),
                       "load_seconds_median": round(statistics.median(v[2] for v in samples), 4),
                       "unique_tables": samples[-1][3], "table_slots": samples[-1][4], "runs": runs})
    return result


def profile_file(path: Path, runs: int = 3) -> dict:
    return profile_files([path], runs)[0]


def profile_workflows() -> dict:
    """Use the existing public-API fixtures with all actual runtime modules."""
    source = (ROOT / "tests/test_integration.lua").read_text()
    end = source.index("\ndo\n", source.index("return PC,state,event,flush"))
    runtime = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    source = source[:end] + '''
local PC,state,event,flush=setup()
local report={}
local function record(name)
    collectgarbage('collect') -- Separate development VM only.
    report[name]=collectgarbage('count')/1024
end
record('startup')
PC:Open();flush();record('quests')
PC.UI:SetTab('recipes');flush();record('recipes')
if PC.UI.ShowProfessionRanks then PC.UI:ShowProfessionRanks();flush();record('profession_ranks');PC.UI:SetRecipeMode(PC.db.recipeDisplayMode);flush()end
PC.UI:SetTab('trainers');flush();record('trainers')
PC.UI:SetTab('dungeons');flush();record('dungeons')
PC.UI:ShowMain();PC.UI:SetTab('factions');flush();record('factions')
PC.UI:SetTab('biomes');flush();record('biomes')
PC.UI:SetTab('settings');flush();record('settings')
PC.UI:ShowMain();flush();record('return')
return report
'''
    old_cwd = Path.cwd()
    try:
        import os
        os.chdir(ROOT)
        result = runtime.execute(source)
        return {"unit": "MiB retained after host-only collection",
                "runtime": "separate Lua 5.1 VM with public API/widget stubs; not a WoW maximum",
                "phases": {key: round(value, 4) for key, value in result.items()}}
    finally:
        os.chdir(old_cwd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("paths", type=Path, nargs="*")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--workflows", action="store_true", help="Measure real modules through existing UI workflow fixtures")
    args = parser.parse_args()
    if args.runs < 1 or args.runs > 10:
        raise SystemExit("--runs must be between 1 and 10")
    if args.workflows:
        print(json.dumps(profile_workflows(), indent=2))
        return
    paths = args.paths or data_files()
    print(json.dumps(profile_files(paths, args.runs), indent=2))


if __name__ == "__main__":
    main()
