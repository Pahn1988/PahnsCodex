local _, PC = ...
local T = PC.Translate or function(text) return text end

-- Holiday vendors are reference locations, not proof that the NPC is present.
-- Winter Veil identities: ClassicDB event 2 / holiday 141, verified against
-- the current Forever Seersa entry. See ThirdParty/Notices/NOTICE-Availability.md.
local Availability = {}
PC:RegisterModule("Availability", Availability)
local U = PC.Util
local winterVendors = {[13420]=true,[13429]=true,[13432]=true,[13433]=true,[13435]=true}

-- HolidayNames 14, Forever client 1.60.1.71346. Italian uses the English name.
local eventNames={enUS="Feast of Winter Veil",deDE="Winterhauchfest",frFR="Voile d'hiver",
    esES="El festín del Festival de Invierno",ptBR="Festa do Véu de Inverno",ruRU="Зимний Покров",
    koKR="겨울맞이 축제",zhCN="冬幕节",zhTW="冬幕節"}
local eventName=eventNames[PC.locale=="esMX" and "esES" or PC.locale] or eventNames.enUS
local names={}
for _,name in pairs(eventNames)do names[name]=true end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and U.IsPublic(value) then return value end
end
local function publicTable(value)
    return U.IsPublic(value) and type(value)=="table" and value or nil
end
local function stamp(value)
    value=publicTable(value)
    if not value then return nil end
    for _,key in ipairs({"year","month","monthDay","hour","minute"}) do
        if not U.IsInteger(value[key]) then return nil end
    end
    return ((((value.year*12+value.month)*32+value.monthDay)*24+value.hour)*60+value.minute)
end

function Availability:ReadWinterVeil()
    if PC:IsCombat() then return nil end
    local api=C_Calendar
    local now=publicTable(call(C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime))
    local current=stamp(now)
    local month=publicTable(call(api and api.GetMonthInfo,0))
    if not current or not month or not U.IsInteger(month.year) or not U.IsInteger(month.month) then return nil end
    -- Calendar offsets are relative to the month currently browsed by the user.
    -- Never change that month, calendar filters or open the calendar for this.
    local offset=(now.year-month.year)*12+now.month-month.month
    local count=call(api.GetNumDayEvents,offset,now.monthDay)
    if not U.IsInteger(count) or count<0 or count>100 then return nil end
    local uncertain=false
    for index=1,count do
        local event=publicTable(call(api.GetDayEvent,offset,now.monthDay,index))
        if not event then uncertain=true
        elseif U.IsPublic(event.calendarType) and event.calendarType=="HOLIDAY" then
            local holiday=publicTable(call(api.GetHolidayInfo,offset,now.monthDay,index))
            local title=holiday and U.Text(holiday.name) or U.Text(event.title)
            if names[title] then
                local starts=stamp(holiday and holiday.startTime or event.startTime)
                local ends=stamp(holiday and holiday.endTime or event.endTime)
                if starts and ends then
                    if starts<=current and current<ends then return true end
                else uncertain=true end
            end
        end
    end
    if uncertain then return nil end
    return false
end

function Availability:IsAvailable(npcID)
    if not U.IsInteger(npcID) or not winterVendors[npcID] then return true end
    if PC:IsCombat() then return false end
    local now=call(GetTime)
    if not self.checked or U.IsNumber(now) and (not self.checkedAt or now-self.checkedAt>=60) then
        self.winterActive=self:ReadWinterVeil()
        self.checked=true;self.checkedAt=U.IsNumber(now) and now or nil
    end
    return self.winterActive==true
end

function Availability:Reason(npcID,available)
    if not U.IsInteger(npcID) or not winterVendors[npcID] then return nil end
    if available==nil then available=self:IsAvailable(npcID) end
    if available then return (T("Seasonal vendor: ")..eventName) end
    if self.winterActive==false then
        return (T("Seasonal vendor: ")..eventName..T(" is not currently active."))
    end
    return (T("Seasonal vendor: ")..eventName.."; event availability is not confirmed by the calendar.")
end

function Availability:Invalidate()
    self.checked=nil;self.checkedAt=nil
    PC:Fire("SOURCES_CHANGED")
    PC:Fire("PROFESSION_CATALOG_CHANGED")
end

function Availability:Initialize()
    for _,event in ipairs({"CALENDAR_UPDATE_EVENT_LIST","CALENDAR_UPDATE_EVENT","PLAYER_ENTERING_WORLD"}) do
        PC:RegisterEvent(event,function() self:Invalidate() end)
    end
end
