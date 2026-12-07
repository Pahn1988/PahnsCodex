local f=assert(io.open("tests/test_integration.lua"))
local s=f:read("*a");f:close()
local setup=assert(loadstring(s:sub(1,s:find("\ndo\n",1,true)-1).."\nreturn setup"))()
local pc,state,event,flush=setup()
local p,ui=pc.Professions,pc.UI
local second,third=143,145
local function spells()
    C_Spell={
        GetSpellInfo=function(id)
            if id==second or id==third then return {name="Fireball",spellID=id} end
        end,
        GetSpellSubtext=function(id) return id==second and "Rank 2" or id==third and "Rank 3" or nil end,
    }
    Enum={SpellBookSpellBank={Player=0,Pet=1},TrainerType={General=0,Tradeskills=2,Pet=3},TooltipDataType={Spell=1}}
    C_SpellBook={IsSpellKnownOrInSpellBook=function() return false end}
end
spells()
local otherSpec=true
C_SpellBook.FindSpellBookSlotForSpell=function(id, hidden, flyouts, future, inactive)
    assert(hidden==true and flyouts==false and future==false and inactive==true)
    if id==second and otherSpec then return 42,Enum.SpellBookSpellBank.Player end
    if id==third then return 43,Enum.SpellBookSpellBank.Pet end
end
pc:Open(); ui:SetTab("trainers"); flush()
assert(#ui.entries==1 and ui.entries[1].id==third)
otherSpec=false; event("ACTIVE_TALENT_GROUP_CHANGED"); flush()
assert(#ui.entries==2)
local npc
for id,teacher in pairs(p.data.classTrainers) do
    if teacher.classID==p.classID and (not teacher.faction or teacher.faction==p.faction) then npc=id; break end
end
state.trainerNPCID=assert(npc)
local service={"available","available"}
C_Trainer={GetTrainerType=function() return Enum.TrainerType.General end}
GetNumTrainerServices=function()return 2 end
GetTrainerServiceInfo=function(index)
    return "Fireball",service[index],1,index==1 and 6 or 12,index==1 and "Rank 2" or "Rank 3"
end
GetTrainerServiceCost=function()return 123 end
GetTrainerServiceSkillLine=function()end
GetTrainerServiceSkillReq=function()end
event("TRAINER_SHOW"); flush()
assert(#pc.Sources:GetLiveTrainerOffers(npc)==2)
assert(p:TrainingServiceSpell(nil,"Fireball")==nil)
assert(p:TrainingServiceSpell(nil,"Fireball","Rank 2")==second)
assert(p:TrainingServiceSpell(nil,"Fireball","Rank 3")==third)
C_TooltipInfo={GetTrainerService=function()return {type=Enum.TooltipDataType.Spell,id=third}end}
assert(p:TrainingServiceSpell(2,"Fireball")==third)
C_TooltipInfo=nil

otherSpec=true
event("ACTIVE_TALENT_GROUP_CHANGED"); flush()
local live=pc.Sources:GetLiveTrainerOffers(npc)
assert(#live==1 and live[1].name=="Fireball (Rank 3)")
for _,row in ipairs(p:ListTraining(true)) do
    if row.id==second then assert(row.known and not row.learnable) end
end
otherSpec=false; service[1]="used"
event("TRAINER_UPDATE"); flush()
assert(p.store.trainedSpells[second] and not p.store.trainedSpells[third])
assert(#ui.entries==1 and ui.entries[1].id==third)
event("LEARNED_SPELL_IN_SKILL_LINE",third,1,false); flush()
assert(p.store.trainedSpells[third] and #ui.entries==0)
event("TRAINER_CLOSED"); event("ACTIVE_TALENT_GROUP_CHANGED"); flush()
assert(#ui.entries==0)
local saved=PahnsCodexDB
local reloaded,again,enter,settle=setup(saved)
spells()
assert(reloaded.Professions:NativeTrainingKnown(second) and reloaded.Professions:NativeTrainingKnown(third))
-- Profiles saved before exact spell IDs used localized trainer names and rank text.
local history=reloaded.Sources.store.records
local record=assert(history[next(history)])
for _,offer in pairs(record.offers) do
    offer.spellID=nil
    offer.serviceType=offer.subText=="Rank 2" and "used" or "available"
end
reloaded.Professions.store.trainedSpells={}
reloaded.Professions:ListTraining()
assert(reloaded.Professions.store.trainedSpells[second] and not reloaded.Professions.store.trainedSpells[third])
local separate,independent=setup()
spells()
assert(separate.Professions:NativeTrainingKnown(second)==false)
assert(#state.errors==0 and #again.errors==0 and #independent.errors==0)
print("Trainer ranks, inactive specialization, purchase events and previous trainer visits passed")
