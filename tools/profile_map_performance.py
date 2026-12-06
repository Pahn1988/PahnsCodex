#!/usr/bin/env python3
"""Reproduce map/doorway work in a separate Lua 5.1 development VM.

Reuses the public-API fixtures with the real runtime/data. The pin-dirty
simulation follows native MarkCanvasDirty -> OnCanvasScaleChanged semantics.
All timings/collection are host-only; these are not WoW FPS measurements.
"""
from pathlib import Path
import argparse
import json
import os
from lupa.lua51 import LuaRuntime


def fixture(path, marker):
    source = path.read_text()
    end = source.index("\ndo\n", source.index(marker))
    lua = LuaRuntime(unpack_returned_tuples=True)
    return lua, lua.execute(source[:end] + "\nreturn setup\n")


def plain(value):
    if hasattr(value, "items"):
        return {str(key): plain(child) for key, child in value.items()}
    return value


def profile(root):
    old_cwd = Path.cwd()
    os.chdir(root)
    try:
        lua, setup = fixture(root / "tests/test_integration.lua", "return PC,state,event,flush")
        pc, state, event, flush = setup(None, lua.table_from({"token": "DRUID", "id": 11}))
        workflows = lua.eval('''function(pc,state,event,flush)
            local out={}
            local function timed(label,fn)
                collectgarbage('collect');collectgarbage('stop')
                local before=collectgarbage('count');local start=os.clock();local value=fn()
                out[label]={seconds=os.clock()-start,temporaryKiB=collectgarbage('count')-before,
                    count=type(value)=='table' and #value or nil}
                collectgarbage('restart');return value
            end
            state.mapID=1434;state.playerLevel=45;pc.Professions.faction='Horde';pc.db.showSources=true
            timed('source_first',function()return pc.Sources:GetEntries(1434)end)
            timed('source_repeat',function()return pc.Sources:GetEntries(1434)end)
            OpenWorldMap(1434);pc.Map.frame=state.mapCanvas;pc.Map.frame.IsShown=function()return true end
            pc.Map.UpdateInfo=function()end;pc.Minimap:Refresh()
            local calls={}
            for name,module in pairs({sources=pc.Sources,professions=pc.Professions,quests=pc.Quests})do
                for _,method in ipairs({'GetEntries','Refresh','BuildCatalogDestinations','SourceRows'})do
                    if type(module[method])=='function' then
                        local old=module[method];local label=name..'.'..method
                        module[method]=function(self,...)
                            calls[label]=(calls[label]or 0)+1;return old(self,...)
                        end
                    end
                end
            end
            timed('map_refresh',function()pc.Map:RefreshPins();return state.mapCanvas.acquisitions end)
            calls={}
            timed('doorway',function()event('ZONE_CHANGED_INDOORS');flush();return state.mapCanvas.acquisitions end)
            out.doorwayCalls=calls
            return out
        end''')(pc, state, event, flush)
        loops, setup_map = fixture(root / "tests/test_map.lua", "return PC, state, entries, canvas, events, callbacks")
        pc, state, entries, canvas, events, callbacks = setup_map()
        loop = loops.eval('''function(pc,state,canvas)
            local timers,dirty={},false
            C_Timer={After=function(_,fn)timers[#timers+1]=fn end}
            function canvas:GetCanvasScale()return 1 end
            local acquire,remove=canvas.AcquirePin,canvas.RemoveAllPinsByTemplate
            function canvas:AcquirePin(...)acquire(self,...);dirty=true end
            function canvas:RemoveAllPinsByTemplate(...)remove(self,...);dirty=true end
            pc.Map:RefreshPins()
            for tick=1,30 do
                if dirty then dirty=false;pc.Map.provider:OnCanvasScaleChanged()end
                local batch=timers;timers={};for _,fn in ipairs(batch)do fn()end
            end
            return {nativeCycles=30,rebuilds=canvas.removals,sourceReads=state.sourceReads,
                visiblePins=#canvas.acquisitions,pendingTimers=#timers,nativeCanvasDirty=dirty}
        end''')(pc, state, canvas)
        return {"method": "separate Lua 5.1 VM; public API/widget fixtures; no live WoW or FPS claim",
                "fixture": "actual static data, Alchemy, level-45 Horde Druid, map 1434; three fixture quests",
                "workflows": plain(workflows), "stationaryNativeDirtyCycle": plain(loop)}
    finally:
        os.chdir(old_cwd)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path(__file__).resolve().parents[1])
    print(json.dumps(profile(parser.parse_args().project.resolve()), indent=2))
