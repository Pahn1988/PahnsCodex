-- Run from the project root with Lua 5.1 or a compatible Lua runtime.
local SECRET = {}
local assertions, scenarios = 0, 0
local function check(value, message)
    assertions = assertions + 1
    if not value then error(message or "assertion failed", 2) end
end
local function equal(actual, expected, message)
    check(actual == expected, (message or "mismatch") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end

local function setup(saved,settings)
    local state = { combat = false, inside = false, known = false, profession = true,
        guid = "Creature-0-1-0-1-42-000001", requests = 0, sourceEvents = 0,
        trainerType = 0, sourceName = "Mia", merchantCalls = 0,trainerCalls=0,skillReads=0,callbacks={} }
    local goods = {
        { id = 1001, name = "Recipe: Healing", sub = 6, profession = "Alchemy" },
        { id = 1002, name = "Pattern: Shirt", sub = 2, profession = "Tailoring" },
        { id = 1003, name = "Water", sub = 0, class = 0 },
        { id = 1004, name = "Recipe: Uncached", sub = 6, profession = "Alchemy", pending = true },
    }
    local training = {
        { name = "A skill", status = "available", level = 10 },
        { name = "Later skill", status = "unavailable", level = 20 },
        { name = "Known skill", status = "used", level = 1 },
    }
    local events, timers = {}, {}
    GetLocale = function() return "enUS" end
    IsInInstance = function() return state.inside, "none" end
    UnitGUID = function() return state.guid end
    UnitName = function() return state.sourceName end
    time = function() return 1000 end
    C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
    C_SkillInfo = { GetSkillLineInfoByID = function(id)
        state.skillReads=state.skillReads+1
        if id == 171 and state.profession then return { rank = 50, name = "Alchemy" } end
    end }
    GetProfessions, GetProfessionInfo, C_TradeSkillUI = nil, nil, nil
    Enum = { ItemClass = { Recipe = 9 }, TrainerType = { Tradeskills = 2 } }
    C_Trainer = { GetTrainerType = function() return state.trainerType end }
    local function itemByID(id)
        for _, item in ipairs(goods) do if item.id == id then return item end end
    end
    C_Item = {
        GetItemInfo = function(id)
            local item = itemByID(id)
            if not item or item.pending then return nil end
            return item.name, "item:" .. id, 1, 1, 1, "Recipe", item.profession, 1, "", 1, 0, item.class or 9, item.sub
        end,
        RequestLoadItemDataByID = function() state.requests = state.requests + 1 end,
    }
    GetItemInfo = nil
    GetMerchantNumItems = function() state.merchantCalls = state.merchantCalls + 1; return #goods end
    GetMerchantItemID = function(index) return goods[index].id end
    GetMerchantItemLink = function(index) return "item:" .. goods[index].id end
    C_MerchantFrame = { GetItemInfo = function(index) return { price = 100, numAvailable = 1 } end }
    GetMerchantItemInfo = nil
    ITEM_SPELL_KNOWN = "Already known"
    C_TooltipInfo = { GetMerchantItem = function(index)
        return { lines = { { leftText = state.known and goods[index].id == 1001 and ITEM_SPELL_KNOWN or "Learn a recipe" } } }
    end }
    GetNumTrainerServices = function() state.trainerCalls=state.trainerCalls+1;return #training end
    GetTrainerServiceInfo = function(index)
        local entry = training[index]
        return entry.name, entry.status, 1, entry.level, entry.subText
    end
    GetTrainerServiceSkillReq = function(index) return training[index].skill, training[index].rank end
    GetTrainerServiceSkillLine = function(index) return training[index].skill end
    GetTrainerServiceCost = function() return 100 end
    SetTrainerServiceTypeFilter = function() error("must never change trainer filters") end
    BuyTrainerService = function() error("must never train automatically") end
    BuyMerchantItem = function() error("must never buy automatically") end
    GameTooltip, TooltipDataProcessor = nil, nil
    local PC = { db = settings or { showSourceTooltips = true,recipeDisplayMode="all" }, char = saved or {}, Util = {} }
    assert(loadfile("tests/core_fixture.lua"))(PC)
    PC.Util.IsPublic = function(value) return value ~= SECRET end
    PC.Util.IsNumber = function(value) return value ~= SECRET and type(value) == "number"
        and value == value and value ~= math.huge and value ~= -math.huge end
    function PC:RegisterModule(_, module) self.module = module end
    function PC:RegisterEvent(event, callback) events[event] = callback end
    function PC:RegisterCallback(topic,callback) state.callbacks[topic]=callback end
    function PC:Fire(topic) if topic == "SOURCES_CHANGED" then state.sourceEvents = state.sourceEvents + 1 end end
    function PC:IsCombat() return state.combat end
    function PC:GetPlayerPosition() return 37, 0.2, 0.3 end
    assert(loadfile("PahnsCodex/Professions/Sources.lua"))("PahnsCodex", PC)
    equal(state.merchantCalls, 0, "no vendor query at module load")
    PC.module:Initialize()
    local function flush()
        while #timers > 0 do table.remove(timers, 1)() end
    end
    return PC, state, goods, training, events, timers, flush
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    events.MERCHANT_SHOW(); flush()
    local entries = PC.Sources:GetEntries(37)
    equal(#entries, 1, "one relevant recipe source")
    equal(entries[1].npcID, 42, "actual merchant GUID used")
    equal(entries[1].x, 0.2, "observed nearby player position used")
    check(entries[1].details[1]:find("not current stock", 1, true), "historical stock explicitly labelled")
    check(entries[1].details[2]:find("near", 1, true), "approximate NPC position explicitly labelled")
    equal(#entries[1].details, 3, "other profession and non-recipe excluded")
    equal(#PC.Sources:GetEntries(99), 0, "zone filter")
    equal(#PC.Sources:GetEntries(nil), 1, "all-source list supported")
    equal(state.requests, 1, "uncached item requested once")
    events.MERCHANT_UPDATE(); events.MERCHANT_UPDATE()
    equal(#timers, 1, "merchant event burst coalesced")
    flush()
    equal(state.requests, 1, "uncached item request is bounded")
    equal(state.sourceEvents, 1, "identical snapshot does not emit again")
    goods[4].pending = false
    events.ITEM_DATA_LOAD_RESULT(); flush()
    equal(#PC.Sources:GetEntries(37)[1].details, 4, "async item is added after cache loads")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    events.MERCHANT_SHOW(); flush()
    state.known = true
    events.MERCHANT_UPDATE(); flush()
    equal(#PC.Sources:GetEntries(37), 1, "all mode retains a positively known recipe source")
    PC.db.recipeDisplayMode="missing"
    equal(#PC.Sources:GetEntries(37),0,"missing mode does not relabel unknown observed offers as missing")
    equal(PC.char.sources.knownRecipes[1001], true, "known evidence retained")
    equal(state.sourceEvents, 2, "known-state change emits even if offers unchanged")
    state.profession = false
    events.SKILL_LINES_CHANGED()
    equal(next(PC.char.sources.knownRecipes), nil, "dropping profession clears old recipe evidence")
    equal(#PC.Sources:GetEntries(nil), 0, "no current profession means no recipe pins")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    state.combat = true
    events.MERCHANT_SHOW(); flush(); events.TRAINER_SHOW()
    equal(next(PC.char.sources.records), nil, "no source capture in combat")
    equal(state.merchantCalls, 0, "merchant API not queried in combat")
    state.combat = false; state.inside = true
    events.MERCHANT_UPDATE(); flush(); events.TRAINER_UPDATE()
    equal(next(PC.char.sources.records), nil, "no source capture in instances")
    equal(state.merchantCalls, 0, "merchant API not queried in instances")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    state.guid = SECRET
    events.MERCHANT_SHOW(); flush()
    equal(next(PC.char.sources.records), nil, "secret NPC identity rejected")
    state.guid = "Player-123-456"
    events.MERCHANT_UPDATE(); flush()
    equal(next(PC.char.sources.records), nil, "player identity is never treated as a vendor")
    state.guid = "Creature-0-1-0-1-42-000001"
    state.sourceName = SECRET
    events.MERCHANT_UPDATE(); flush()
    equal(next(PC.char.sources.records), nil, "secret NPC name rejected")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    events.TRAINER_SHOW()
    local entries = PC.Sources:GetEntries(nil)
    equal(#entries, 1, "visited relevant trainer listed")
    equal(entries[1].kind, "trainer", "source type")
    equal(#entries[1].details, 4, "used skill excluded")
    check(entries[1].details[3]:find("Learnable when visited", 1, true), "availability is historical")
    check(#PC.Sources:GetNPCLines(42) > 0, "visited trainer offers in NPC tooltip lines")
    training[1].status = "used"; training[2].status = "used"
    events.TRAINER_UPDATE()
    equal(#PC.Sources:GetEntries(nil), 0, "learned trainer offers disappear")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    training[1].status = "unavailable"; training[3].status = "unavailable"
    events.TRAINER_SHOW()
    equal(#PC.Sources:GetEntries(nil), 0, "unconfirmed wrong-class trainer not shown")
    state.trainerType = 2
    training[1].status = "available"; training[1].skill = "Tailoring"; training[1].rank = 0
    events.TRAINER_UPDATE()
    equal(#PC.Sources:GetEntries(nil), 0, "unowned profession trainer not shown")
    training[1].skill = "Alchemy"; training[1].rank = 25
    events.TRAINER_UPDATE()
    equal(#PC.Sources:GetEntries(nil), 1, "owned profession trainer shown")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    events.MERCHANT_SHOW(); events.MERCHANT_CLOSED(); flush()
    equal(next(PC.char.sources.records), nil, "queued merchant scan cancelled on close")
    events.MERCHANT_SHOW(); flush()
    local tooltip = { lines = {}, GetUnit = function() return "Mia", "mouseover" end,
        AddLine = function(self, line) self.lines[#self.lines + 1] = line end }
    PC.Sources:OnUnitTooltip(tooltip)
    check(#tooltip.lines > 0, "recorded source tooltip added")
    local previous = #tooltip.lines
    PC.Sources:OnUnitTooltip(tooltip)
    equal(#tooltip.lines, previous, "same tooltip not duplicated")
    PC.db.showSourceTooltips = false
    local disabled = { lines = {}, GetUnit = tooltip.GetUnit, AddLine = tooltip.AddLine }
    PC.Sources:OnUnitTooltip(disabled)
    equal(#disabled.lines, 0, "tooltip option respected")
    PC.db.showSourceTooltips = true; state.inside = true
    PC.Sources:OnUnitTooltip(disabled)
    equal(#disabled.lines, 0, "no tooltip mutation in instances")
    scenarios = scenarios + 1
end

do
    local saved = { sources = { version = 1, records = {
        bad = "malformed", secretKind = { kind = SECRET },
        other = { kind = "vendor", npcID = 42, mapID = 37, x = SECRET, y = 0.5, label = "Secret point" },
        good = { kind = "vendor", npcID = 43, mapID = 37, x = 0.4, y = 0.5, label = "Good vendor", offers = {
            bad = false, recipe = { name = "A recipe", itemID = 123, professionID = 171 },
            wrong = { name = "Wrong profession recipe", itemID = 124, professionID = 197 },
        } },
    }, knownRecipes = { [SECRET] = true, [999] = SECRET, [12345] = true } } }
    local PC = setup(saved)
    local entries = PC.Sources:GetEntries(nil)
    equal(#entries, 1, "valid saved source survives malformed neighbors")
    equal(entries[1].npcID, 43, "saved source identity retained")
    equal(#entries[1].details, 3, "wrong profession and malformed offers excluded")
    equal(PC.char.sources.knownRecipes[12345], true, "valid known evidence retained")
    equal(PC.char.sources.knownRecipes[999], nil, "secret known evidence discarded")
    equal(PC.char.sources.records.bad, nil, "malformed saved source discarded")
    equal(#PC.Sources:GetEntries(SECRET), 0, "secret map ID rejected before comparisons")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events, timers, flush = setup()
    C_MerchantFrame = nil
    GetMerchantItemInfo = function(index)
        return goods[index].name, nil, 200, 1, 2, true, true, false
    end
    events.MERCHANT_SHOW(); flush()
    local record = PC.char.sources.records["vendor:42:37"]
    equal(record.offers["item:1001"].price, 200, "legacy merchant API supported")
    equal(record.offers["item:1001"].seenStock, 2, "legacy stock stored as historical only")
    GetMerchantItemInfo = function(index)
        return goods[index].name, nil, SECRET, 1, SECRET, true, true, false
    end
    events.MERCHANT_UPDATE(); flush()
    equal(PC.char.sources.records["vendor:42:37"].offers["item:1001"].price, nil, "secret price never persisted")
    equal(PC.char.sources.records["vendor:42:37"].offers["item:1001"].seenStock, nil, "secret stock never persisted")
    scenarios = scenarios + 1
end

do
    local PC, state, goods, training, events = setup()
    state.combat = true
    events.SKILL_LINES_CHANGED()
    check(PC.Sources.refreshPending, "skill refresh deferred in combat")
    state.combat = false
    events.PLAYER_REGEN_ENABLED()
    check(not PC.Sources.refreshPending, "skill refresh resumes when restrictions end")
    scenarios = scenarios + 1
end

do
    local PC,state,goods,training,events=setup()
    events.TRAINER_SHOW()
    equal(#PC.Sources:GetLiveTrainerOffers(42),2,"currently open trainer offers only")
    equal(PC.Sources:GetLiveTrainerOffers(42)[1].known,false,"native unused service is unlearned")
    local gotAvailable=false
    for _,offer in ipairs(PC.Sources:GetLiveTrainerOffers(42)) do if offer.learnable then gotAvailable=true end end
    check(gotAvailable,"native available service proves learnable now")
    events.TRAINER_CLOSED()
    equal(#PC.Sources:GetLiveTrainerOffers(42),0,"old snapshot never treated as live")
    events.TRAINER_SHOW();training[1].status="used";events.TRAINER_UPDATE()
    equal(#PC.Sources:GetLiveTrainerOffers(42),1,"learned native service disappears")
    state.inside=true
    equal(#PC.Sources:GetLiveTrainerOffers(42),0,"live trainer data blocked in instances")
    scenarios=scenarios+1
end

do
    local PC,state,goods,training,events,timers,flush=setup(nil,{enableProfessions=false,showSourceTooltips=true})
    events.MERCHANT_SHOW();events.TRAINER_SHOW();flush()
    equal(state.merchantCalls,0,"disabled professions block merchant scans")
    equal(next(PC.char.sources.records),nil,"disabled professions do not capture")
    equal(#PC.Sources:GetEntries(),0,"disabled sources hidden")
    equal(#PC.Sources:GetLiveTrainerOffers(42),0,"disabled live trainer offers")
    PC.db.enableProfessions=true;PC.db.observeSources=false
    events.MERCHANT_UPDATE();events.TRAINER_UPDATE();flush()
    equal(state.merchantCalls,0,"observation switch blocks merchant scans")
    equal(next(PC.char.sources.records),nil,"observation switch blocks trainer captures")
    PC.db.observeSources=true;PC.Sources:RefreshProfessions();events.TRAINER_UPDATE()
    check(next(PC.char.sources.records),"reenabling observation permits native capture")
    table.remove(training,1);events.TRAINER_UPDATE()
    equal(#PC.Sources:GetLiveTrainerOffers(42),1,"hidden historical offers excluded from live trainer data")
    equal(PC.Sources:GetLiveTrainerOffers(42)[1].name,"Later skill","only current visible service remains live")
    PC.db.enableProfessions=false
    equal(#PC.Sources:GetEntries(),0,"profession setting hides source overlays")
    scenarios=scenarios+1
end

do
    local PC,state,goods,training,events,timers,flush=setup()
    events.MERCHANT_SHOW();flush();events.MERCHANT_CLOSED()
    state.guid="Creature-0-1-0-1-43-000001";events.TRAINER_SHOW()
    equal(#PC.Sources:GetEntries(),2,"observed vendors and trainers visible")
    PC.db.showVendorSources=false
    equal(#PC.Sources:GetEntries(),1,"vendor type hidden from visited source pins")
    equal(#PC.Sources:GetNPCLines(42),0,"visited vendor tooltip follows source type")
    equal(#PC.Sources:GetLiveTrainerOffers(43),2,"independent trainer type remains visible")
    PC.db.showTrainerSources=false
    equal(#PC.Sources:GetEntries(),0,"trainer type hidden from visited source pins")
    equal(#PC.Sources:GetNPCLines(43),0,"visited trainer tooltip follows source type")
    equal(#PC.Sources:GetLiveTrainerOffers(43),0,"live trainer badge offers follow source type")
    local calls=state.merchantCalls
    state.guid="Creature-0-1-0-1-42-000001";events.MERCHANT_SHOW();flush();events.MERCHANT_CLOSED()
    state.guid="Creature-0-1-0-1-43-000001";events.TRAINER_UPDATE()
    check(state.merchantCalls>calls,"display filters permit observation scans")
    check(PC.char.sources.records["vendor:42:37"],"display filter keeps visited vendor history")
    check(PC.char.sources.records["trainer:43:37"],"display filter keeps visited trainer history")
    PC.IsSourceEnabled=function(_,kind) return kind=="vendor" end
    equal(#PC.Sources:GetEntries(),1,"shared core source filter overrides fallback flags")
    scenarios=scenarios+1
end

do
    local PC,state=setup()
    local s=PC.Sources
    local linked,guild=true,false
    C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionID=197,skillLevel=300,professionName="Tailoring"} end,
        IsTradeSkillLinked=function() return linked end,IsTradeSkillGuild=function() return guild end}
    s.tradeOpen=true;s:RefreshProfessions()
    equal(s.professions[197],nil,"linked foreign profession window is not ownership")
    linked=false;guild=true;s:RefreshProfessions()
    equal(s.professions[197],nil,"guild profession window is not ownership")
    linked=SECRET;guild=false;s:RefreshProfessions()
    equal(s.professions[197],nil,"secret profession-window ownership rejected")
    linked=false;s.tradeOpen=false;s:RefreshProfessions()
    equal(s.professions[197],nil,"closed stale profession window supplies no ownership")
    scenarios=scenarios+1
end

do
    local PC,state,goods,training,events,timers,flush=setup()
    state.combat=true
    events.MERCHANT_SHOW();events.TRAINER_SHOW();flush()
    equal(state.merchantCalls+state.trainerCalls,0,"restricted open visits are deferred without offer queries")
    equal(#timers,0,"restricted merchant event creates no polling timer")
    state.combat=false;events.PLAYER_REGEN_ENABLED();flush()
    equal(state.merchantCalls,1,"still-open merchant capture resumes once")
    equal(state.trainerCalls,1,"still-open trainer capture resumes once")
    local calls,skills=state.merchantCalls+state.trainerCalls,state.skillReads
    events.PLAYER_REGEN_ENABLED();flush()
    equal(state.merchantCalls+state.trainerCalls,calls,"clean combat end does not repeat source capture")
    equal(state.skillReads,skills,"visit-only resume does not rescan character professions")
    state.combat=true;events.MERCHANT_SHOW();events.TRAINER_SHOW()
    events.MERCHANT_CLOSED();events.TRAINER_CLOSED();state.combat=false
    events.PLAYER_REGEN_ENABLED();flush()
    equal(state.merchantCalls+state.trainerCalls,calls,"closed pending visits are not replayed")
    PC.db.enableProfessions=false;state.callbacks.SETTINGS_CHANGED("enableProfessions")
    local signals=state.sourceEvents
    skills=state.skillReads
    events.MERCHANT_SHOW();events.TRAINER_SHOW();events.SKILL_LINES_CHANGED();events.TRADE_SKILL_SHOW()
    events.MERCHANT_CLOSED();events.TRAINER_CLOSED();events.PLAYER_REGEN_ENABLED();flush()
    equal(state.skillReads,skills,"disabled source module performs no character metadata reads")
    equal(state.merchantCalls+state.trainerCalls,calls,"disabled source module performs no offer reads")
    equal(state.sourceEvents,signals,"disabled visits do not emit pointless source refreshes")
    scenarios=scenarios+1
end

do
    local PC,state,goods,training,events,timers,flush=setup()
    PC.Professions={professionNames={[171]="Alchemy",[197]="Tailoring"},professionIcons={[171]=136240},
        data={classTrainers={[42]={classID=11}}}}
    CLASS_ICON_TCOORDS={DRUID={.7421875,.98828125,0,.25}}
    LOCALIZED_CLASS_NAMES_MALE={DRUID="Druid"}
    local reads=state.trainerCalls+state.merchantCalls+state.skillReads
    local class=PC.Sources:GetMapPresentation({kind="trainer",classID=11,serviceType="class-training"})
    equal(class.texture,"Interface\\TargetingFrame\\UI-Classes-Circles","native druid symbol replaces book")
    equal(class.label,"Class trainer: Druid","class teacher meaning is explicit")
    equal(class.texCoord[1],.7421875,"native druid atlas coordinate")
    class.texCoord[1]=0
    equal(CLASS_ICON_TCOORDS.DRUID[1],.7421875,"presentation does not expose mutable native coordinates")
    local vendor=PC.Sources:GetMapPresentation({kind="vendor",professionID=171})
    equal(vendor.texture,136240,"recipe source uses own native profession icon")
    equal(vendor.label,"Recipes: Alchemy","recipe purchase is labelled independently of NPC name")
    local teacher=PC.Sources:GetMapPresentation({kind="trainer",professionID=171,serviceType="profession-training"})
    equal(teacher.label,"Profession trainer: Alchemy","learning differs from recipe purchase")
    local mixed=PC.Sources:GetMapPresentation({kind="vendor",professionIDs={197,171,171}})
    equal(mixed.label,"Recipes: Alchemy, Tailoring","mixed vendor retains each profession once")
    equal(mixed.texture,"Interface\\Icons\\INV_Misc_Gear_01","mixed vendor does not claim one profession")
    local unknown=PC.Sources:GetMapPresentation({kind="trainer",classID=SECRET,professionID=SECRET,professionIDs=SECRET})
    equal(unknown.label,"Trainer","secret role is not invented")
    check(not unknown.texture:find("Book",1,true),"unknown teacher fallback is not a book")
    equal(PC.Sources:GetMapPresentation({kind="quest"}),nil,"unrelated map icons are untouched")
    equal(state.trainerCalls+state.merchantCalls+state.skillReads,reads,"presentation performs no trainer or profession scans")
    events.TRAINER_SHOW()
    local entry=PC.Sources:GetEntries()[1]
    equal(entry.classID,11,"observed class teacher enriched by exact NPC catalogue identity")
    equal(entry.serviceType,"class-training","observed class teacher retains service identity")
    equal(entry.serviceLabel,"Class trainer: Druid","observed marker carries accessible service description")
    CLASS_ICON_TCOORDS,LOCALIZED_CLASS_NAMES_MALE=nil,nil
    scenarios=scenarios+1
end

do
    local PC,state,goods,training,events,timers,flush=setup()
    events.MERCHANT_SHOW();flush()
    check(#PC.Sources:GetEntries()>0,"a captured ordinary vendor has a marker")
    PC.Availability={IsAvailable=function()return false end}
    equal(#PC.Sources:GetEntries(),0,"old recorded visits cannot resurrect an inactive seasonal NPC")
    scenarios=scenarios+1
end
print(string.format("sources: %d scenarios, %d assertions passed", scenarios, assertions))
