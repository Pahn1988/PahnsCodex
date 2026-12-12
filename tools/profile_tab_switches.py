"""Compare tab switches with a trusted PahnsCodex release in separate Lua VMs."""
import argparse
import json
import os
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--baseline", type=Path, required=True, help="Local install or source ZIP")
parser.add_argument("--locale", default="enUS")
parser.add_argument("--output", type=Path)
args = parser.parse_args()
LUA = '''
local PC,state,event,flush=setup(nil,nil,CLIENT_LOCALE)
local P=PC.Professions
P.own[197]=300;P.store.professions[197]={rank=300,name='Tailoring',maxRank=300}
local sourceRows=0
local expanded=P.SourceRows
P.SourceRows=function(...)sourceRows=sourceRows+1;return expanded(...)end
local function cycle()
 for _,tab in ipairs({'quests','recipes','trainers','settings','dungeons'})do PC.UI:ShowMain();PC.UI:SetTab(tab);flush()end
 PC.UI:ShowMain();flush()
end
cycle()
local samples={}
local function snapshot(cycles)
 collectgarbage('collect')
 samples[#samples+1]={cycles=cycles,mib=collectgarbage('count')/1024,uiRows=#PC.UI.rows,guideCards=#PC.DungeonGuide.catalogRows}
end
snapshot(1)
for i=2,61 do cycle();if i==11 or i==31 or i==61 then snapshot(i)end end
PC.UI:SetTab('quests');flush();collectgarbage('collect');collectgarbage('stop')
local before=collectgarbage('count');local calls=sourceRows
PC.UI:SetTab('recipes');flush()
local allocated=collectgarbage('count')-before
collectgarbage('restart');collectgarbage('collect')
return {samples=samples,recipeTabAllocatedKiB=allocated,recipeTabSourceExpansions=sourceRows-calls,navigationWrites=state.calls,runtimeErrors=#state.errors}
'''


def plain(value):
    if not hasattr(value, "items"):
        return value
    data = dict(value.items())
    if data and set(data) == set(range(1, len(data) + 1)):
        return [plain(data[i]) for i in range(1, len(data) + 1)]
    return {str(k): plain(v) for k, v in data.items()}


def measure(root):
    runtime = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
    runtime.globals().CLIENT_LOCALE = args.locale
    fixture = (ROOT / "tests/test_integration.lua").read_text(encoding="utf-8")
    setup = fixture[:fixture.index("\ndo\n", fixture.index("return PC,state,event,flush"))]
    previous = Path.cwd()
    try:
        os.chdir(root)
        return plain(runtime.execute(setup + LUA))
    finally:
        os.chdir(previous)


with TemporaryDirectory() as tmp, ZipFile(args.baseline) as archive:
    prefix = "PahnsCodex-project/" if "PahnsCodex-project/PahnsCodex/PahnsCodex.toc" in archive.namelist() else ""
    if prefix + "PahnsCodex/PahnsCodex.toc" not in archive.namelist():
        parser.error("Missing PahnsCodex/PahnsCodex.toc in baseline ZIP")
    for name in archive.namelist():
        if name.startswith(prefix + "PahnsCodex/") and name.endswith((".lua", ".toc")):
            archive.extract(name, tmp)
    before = measure(Path(tmp) / prefix)

report = {"baselineArchive": args.baseline.name, "clientLocale": args.locale,
          "baseline": before, "current": measure(ROOT)}
result = json.dumps(report, indent=2)
if args.output:
    args.output.write_text(result + "\n", encoding="utf-8")
print(result)
