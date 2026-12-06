-- The reported failure happens later, when the native map clears quest focus
-- in combat. Addon clicks must never enter the Lua helpers that write it.
local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local function eq(a,b,m)check(a==b,(m or'mismatch')..': '..tostring(a)..' / '..tostring(b))end
local file=assert(io.open('tests/test_integration.lua'));local source=file:read('*a');file:close()
local finish=assert(source:find('\ndo\n',1,true))
-- Export the real fixture quest identities separately.
local make,FIRST,SECOND=assert(loadstring(source:sub(1,finish-1)..'\nreturn setup,FIRST,SECOND'))()
local PC,state,event,flush=make()
local writes=0
local function unsafe()
    writes=writes+1
    error('native Lua quest focus or callback entered from addon context')
end
QuestMapFrame_OpenToQuestDetails=unsafe
OpenQuestLog=unsafe
EventRegistry={TriggerEvent=unsafe}
C_QuestLog.SetSelectedQuest=unsafe
local native=CreateFrame('Frame',nil,UIParent)
local focused=92914
native.SetFocusedQuestID=unsafe
local clear=function()focused=nil end
native.ClearFocusedQuestID=clear
WorldMapFrame=native
local calls=state.calls
local function point(id)
    return {kind='quest',mapID=37,x=.5,y=.5,questID=id,label='Quest '..id}
end
local function click(record)
    PahnsCodexMapPinMixin.OnMouseClickAction({record=record},'LeftButton')
    flush()
end
check(not PC.UI.frame,'login does not build the routing UI')
for _,mode in ipairs({'active','selected'})do
    PC.db.questDisplayMode=mode
    click(point(FIRST))
    check(not PC.UI.frame,'map pin never creates the main window')
    eq(PC.Quests.explicitQuestID,FIRST,'exact clicked quest is selected locally')
    eq(focused,92914,'native focused quest is unchanged')
end
PC.Quests:OnNativeQuestClick('modern',{questID=SECOND},'LeftButton')
flush()
eq(PC.Quests.explicitQuestID,SECOND,'native log selection is still observed')
check(not PC.UI.frame,'native title click does not create a window')
local group={kind='quest',members={point(FIRST),point(SECOND)}}
native:Show()
click(group)
check(PC.UI.mapChooser:IsShown()and not PC.UI.frame,'only a compact map chooser for grouped quests')
local row=PC.UI.mapChoiceRows[1]
row.scripts.OnClick(row,'LeftButton');flush()
eq(PC.Quests.explicitQuestID,FIRST,'group row selects its own quest')
check(not PC.UI.mapChooser:IsShown() and not PC.UI.frame,'selection closes chooser without building the main window')
native:Hide()
check(not PC.UI:ChooseQuest('group',group.members,native) and not PC.UI.frame,'no fallback window if map closes')
check(PC.UI:ChooseQuest('stale',{point(SECOND),point(SECOND)},native),'single remaining group choice is selectable')
eq(PC.Quests.explicitQuestID,SECOND,'duplicate pins select exactly one quest')
local available=PC.Quests.GetAvailable
PC.Quests.GetAvailable=function(self,id)if id==123456 then return {id=id}end return available(self,id)end
local offer=point(123456);offer.stage='available'
click(offer)
eq(PC.Quests.explicitQuestID,123456,'available quest selects locally')
check(not PC.UI.frame,'offer does not create the main window either')
PC.Quests.GetAvailable=available
PC.UI:ShowMain();PC.UI:SetTab('settings')
click(point(SECOND))
check(PC.UI.frame:IsShown() and PC.UI.tab=='settings','a visible window keeps its current tab')
PC.UI.frame:Hide()
click(point(FIRST))
check(not PC.UI.frame:IsShown(),'an existing hidden window stays hidden')
PC.Quests.GetDestinations=function()return{}end
check(PC.Quests:ShowOnMap(SECOND),'unpositioned quest still opens the existing view')
flush()
eq(PC.UI.selection,SECOND,'missing map coordinates never cause native quest-detail fallback')
eq(writes,0,'all native focus and callback traps remain untouched')
eq(state.calls,calls,'detail clicks never create a waypoint or change tracking')
state.combat=true
local old=PC.Quests.explicitQuestID
click(point(FIRST))
eq(PC.Quests.explicitQuestID,old,'combat rejects a new addon pin selection')
native:ClearFocusedQuestID() -- Native close/Escape action, with no addon focus mutation.
eq(focused,nil,'native map can clear its own quest focus')
eq(native.ClearFocusedQuestID,clear,'addon does not replace the native close handler')
eq(writes,0,'closing the map has no tainted helper history from addon quest clicks')
eq(#state.errors,0,'callback error reporting contains no suppressed native failure')
print('Quest focus safety: '..checks..' assertions passed')
