local f=assert(io.open("tests/test_integration.lua"))
local s=f:read("*a");f:close()
local setup=assert(loadstring(s:sub(1,s:find("\ndo\n",1,true)-1).."\nreturn setup"))()
local now = 100000
GetServerTime = function() return now end
local account = {settings={infotextDisplay="quests"}}
local pc, state, event, flush = setup(account, nil, "deDE")
local ui, window = pc.UI, pc.CooldownWindow
local message
DEFAULT_CHAT_FRAME.AddMessage = function(_, value) state.chat=state.chat+1; message=value end
state.combat = true
event("PLAYER_ENTERING_WORLD"); flush()
assert(not ui.commandHint and state.chat == 0)
state.combat = false
event("PLAYER_REGEN_ENABLED"); flush()
assert(ui.commandHint:IsShown() and ui.commandHint.TitleText:GetText() == "PahnsCodex " .. pc.version)
assert(state.chat == 1 and message:find(pc.Translate("Type /pcodex in chat to open PahnsCodex."), 1, true))
local scene = ui.commandHint.scene
assert(not ui.frame and scene:IsShown() and scene.pahnArtPath == pc.Backgrounds:WindowFile("quests"))
assert(scene:GetAlpha() == pc.db.backgroundOpacity)
pc:SetSetting("backgroundOpacity", .55); flush()
assert(scene:GetAlpha() == .55)
pc:SetSetting("windowBackgrounds", false); flush()
assert(ui.commandHint:IsShown() and not scene:IsShown() and scene.texture == nil)
pc:SetSetting("windowBackgrounds", true); flush()
assert(scene:IsShown() and scene.pahnArtPath == pc.Backgrounds:WindowFile("quests"))
ui.commandHint:Hide()
assert(not scene:IsShown() and scene.texture == nil)
event("PLAYER_ENTERING_WORLD"); event("PLAYER_REGEN_ENABLED"); flush()
assert(not ui.commandHint:IsShown() and state.chat == 1)

assert(not window.frame and not pc.db.showCooldownWindow)
pc:Open()
assert(ui.frame.TitleText:GetText() == "PahnsCodex " .. pc.version)
ui:SetTab("recipes"); flush()
assert(not ui.cooldownWindowCheck:IsShown())
assert(ui:ShowProfessionCooldowns()); flush()
local toggle = ui.cooldownWindowCheck
assert(toggle:IsShown() and toggle:IsEnabled() and not toggle:GetChecked())
toggle:SetChecked(true); toggle:GetScript("OnClick")(toggle); flush()
assert(window.frame:IsShown() and window.lines[1].name:GetText() == pc.Translate("No cooldowns recorded."))
assert(not window.next:IsShown() and not window.frame:GetScript("OnUpdate"))
ui:SetTab("quests"); ui.frame:Hide(); flush()
assert(not toggle:IsShown() and window.frame:IsShown() and pc.db.infotextDisplay == "quests")
for i=1,5 do
    account.characters["Other"..i]={professionCooldowns={name="Crafter"..i, realm="Realm", recipes={
        [18560]={name="Mooncloth", spellID=18560, professionID=197, readyAt=i==1 and now+5 or 0}}}}
end
pc:Fire("PROFESSION_COOLDOWNS_CHANGED"); flush()
assert(#window.rows==5 and window.frame:GetWidth() < 260 and window.frame:GetHeight() < 160)
assert(window.lines[1].owner:GetText()=="Crafter1-Realm" and window.lines[4].name:GetText()=="Mooncloth")
assert(window.lines[1].time:GetText()==pc.ProfessionCooldowns:Status(window.rows[1]))
local tick=assert(window.frame:GetScript("OnUpdate"))
now=now+6; tick(window.frame,1)
assert(window.lines[1].time:GetText()==pc.Translate("Ready") and not window.frame:GetScript("OnUpdate"))
window.next:GetScript("OnClick")()
assert(window.lines[1].owner:GetText()=="Crafter5-Realm" and not window.lines[2].time:IsShown())
window.previous:GetScript("OnClick")()
window.header:GetScript("OnDragStart")()
window.frame:SetPoint("TOPLEFT",UIParent,"TOPLEFT",72,-205)
window.header:GetScript("OnDragStop")()
assert(pc.db.cooldownWindowPosition.x==72 and pc.db.cooldownWindowPosition.y==-205)
pc.UI:ShowMain(); ui:SetTab("recipes"); ui:ShowProfessionCooldowns(); flush()
toggle:SetChecked(false); toggle:GetScript("OnClick")(toggle); flush()
assert(not window.frame:IsShown() and not window.frame:GetScript("OnUpdate"))
toggle:SetChecked(true); toggle:GetScript("OnClick")(toggle); flush()

local reload, again, enter, settle = setup(account,nil,"deDE","Player-1-Alt")
enter("PLAYER_ENTERING_WORLD"); settle()
assert(not reload.UI.commandHint and again.chat==0)
assert(reload.CooldownWindow.frame:IsShown())
local _,_,_,x,y = reload.CooldownWindow.frame:GetPoint()
assert(x==72 and y==-205)
reload:SetSetting("showMinimapButton",false)
for _,feature in ipairs({"enableMapTools","enableWaypoints","enableQuests","enableDungeons","enableProfessions"}) do
    reload:SetSetting(feature,false)
end
settle()
assert(not reload.CooldownWindow.frame:IsShown() and reload.Launcher.button:IsShown())
assert(reload.Launcher:Click("RightButton") and reload.UI.tab=="settings")
reload.UI.frame:Hide()
SlashCmdList.PAHNSCODEX(""); assert(reload.UI.frame:IsShown())
assert(reload:SetSetting("enableProfessions",true)); settle()
assert(reload.CooldownWindow.frame:IsShown() and not reload.Launcher.button:IsShown())
assert(reload:SetSetting("enableProfessions",false)); settle()
assert(reload.Launcher.button:IsShown() and not reload.CooldownWindow.frame:IsShown())

local previousVersion="1.0.2-beta.2"
account.commandHintVersion=previousVersion
account.commandHintPrinted=true
local newer, newState, newEvent, finish=setup(account,nil,"deDE")
newEvent("UPDATE_CHAT_WINDOWS"); finish()
assert(account.commandHintVersion==previousVersion and newState.chat==0)
DEFAULT_CHAT_FRAME.IsVisible=function() return false end
newEvent("PLAYER_ENTERING_WORLD"); newEvent("PLAYER_ENTERING_WORLD"); finish()
assert(newer.UI.commandHint:IsShown() and account.commandHintVersion==newer.version)
assert(newState.chat==0 and not account.commandHintPrinted[newer.version])
local selectedLines={}
local ready=false
SELECTED_CHAT_FRAME={
    IsVisible=function() return true end,
    AddMessage=function(_,line)
        if not ready then ready=true; return false end
        selectedLines[#selectedLines+1]=line
    end,
}
newEvent("UPDATE_CHAT_WINDOWS"); newEvent("UPDATE_CHAT_WINDOWS"); finish()
local notice=newer.Translate("Type /pcodex in chat to open PahnsCodex.")
assert(#selectedLines==1 and selectedLines[1]:find(notice,1,true) and newState.chat==0)
assert(account.commandHintPrinted[newer.version]==true)
newer.UI.commandHint:Hide(); newEvent("PLAYER_ENTERING_WORLD"); newEvent("UPDATE_CHAT_WINDOWS"); finish()
assert(#selectedLines==1)

local future, futureState, login, drain=setup(account,nil,"enUS","Player-1-Alt")
future.version=newer.version.."-next"
SELECTED_CHAT_FRAME={IsVisible=function() return false end,AddMessage=function() error("hidden tab") end}
login("PLAYER_ENTERING_WORLD"); drain()
assert(futureState.chat==1 and account.commandHintPrinted[future.version] and account.commandHintPrinted[newer.version])
local rollback, rollbackState, reenter, clear=setup(account,nil,"enUS","Player-1-Test")
reenter("PLAYER_ENTERING_WORLD"); clear()
assert(rollbackState.chat==0 and account.commandHintPrinted[rollback.version])
assert(#futureState.errors==0 and #rollbackState.errors==0)
assert(#state.errors==0 and #again.errors==0 and #newState.errors==0)
print("Command reminder, minimap recovery, version and standalone profession cooldown window passed")
