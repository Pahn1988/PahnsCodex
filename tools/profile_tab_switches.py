"""Compare repeated real UI workflows in isolated development Lua VMs."""
import argparse,pathlib,json,zipfile,tempfile,os
from lupa.lua51 import LuaRuntime
ROOT=pathlib.Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline',type=pathlib.Path,default=ROOT.parent/'checkpoints/PahnMaps_Source_0.1.0-beta.34_Pruefstand.zip')
parser.add_argument('--locale',default='enUS')
parser.add_argument('--output',type=pathlib.Path,default=ROOT/'tools/performance_beta37.json')
args=parser.parse_args()
CHECKPOINT=args.baseline
LUA='''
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
 samples[#samples+1]={cycles=cycles,mib=collectgarbage('count')/1024,uiRows=#PC.UI.rows,guideCards=#(PC.DungeonGuide or PC.DungeonJournal).catalogRows}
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
def plain(t):
 if not hasattr(t,'items'):return t
 d=dict(t.items())
 if d and set(d)==set(range(1,len(d)+1)):return [plain(d[i])for i in range(1,len(d)+1)]
 return {str(k):plain(v)for k,v in d.items()}
def measure(root,fixture):
 old=pathlib.Path.cwd()
 try:
  os.chdir(root)
  s=fixture[:fixture.index('\ndo\n')]
  return plain(LuaRuntime(unpack_returned_tuples=True).execute(s+LUA.replace('CLIENT_LOCALE',json.dumps(args.locale))))
 finally:os.chdir(old)
with tempfile.TemporaryDirectory()as tmp:
 root=pathlib.Path(tmp)
 with zipfile.ZipFile(CHECKPOINT)as z:
  for n in z.namelist():
   if n.startswith('PahnMaps-project/PahnMaps/'):
    p=root/n.removeprefix('PahnMaps-project/');p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(z.read(n))
  fixture=z.read('PahnMaps-project/tests/test_integration.lua').decode()
  before=measure(root,fixture)
after=measure(ROOT,(ROOT/'tests/test_integration.lua').read_text())
report={'method':'Separate Lua5.1 VM using real modules and public API/widget fixtures; collection is host-only, never added to addon. Not an actual WoW memory measurement.','baselineArchive':CHECKPOINT.name,'clientLocale':args.locale,'baseline':before,'current':after}
p=args.output;p.write_text(json.dumps(report,indent=2)+'\n')
print(json.dumps(report,indent=2))
