local assertions=0
local function eq(a,b,message) assertions=assertions+1;assert(a==b,(message or "mismatch")..": "..tostring(a).." / "..tostring(b)) end
local SECRET={}
local function setup()
    local state={time=0,combat=false,reads=0,fires=0,events={},offsets={},now={year=2026,month=12,monthDay=16,hour=10,minute=0}}
    local callbacks={}
    GetLocale=function() return "deDE" end
    GetTime=function() return state.time end
    C_DateAndTime={GetCurrentCalendarTime=function() return state.now end}
    C_Calendar={GetMonthInfo=function() return {year=2027,month=2} end,
        GetNumDayEvents=function(offset,day) state.reads=state.reads+1;state.offsets[#state.offsets+1]={offset,day};return #state.events end,
        GetDayEvent=function(_,_,index) return state.events[index] end,
        GetHolidayInfo=function(_,_,index) return state.events[index] end,
        SetMonth=function() error("must not change the calendar") end,OpenCalendar=function() error("must not open the calendar") end}
    local PC={Util={IsPublic=function(v)return v~=SECRET end,IsNumber=function(v)return type(v)=="number" end,
        IsInteger=function(v)return type(v)=="number" and v==math.floor(v) end,Text=function(v)return type(v)=="string" and v or "" end}}
    function PC:RegisterModule(name,value) self[name]=value end
    function PC:RegisterEvent(name,fn) callbacks[name]=fn end
    function PC:Fire() state.fires=state.fires+1 end
    function PC:IsCombat() return state.combat end
    assert(loadfile("PahnsCodex/Quests/Availability.lua"))("PahnsCodex",PC)
    PC.Availability:Initialize()
    return PC.Availability,state,callbacks
end
local function holiday()
    return {calendarType="HOLIDAY",name="Winterhauchfest",title="Feast of Winter Veil",
        startTime={year=2026,month=12,monthDay=15,hour=10,minute=0},
        endTime={year=2027,month=1,monthDay=2,hour=10,minute=0}}
end
do
    local a,s,events=setup()
    eq(a:IsAvailable(100),true,"ordinary vendor is unaffected")
    eq(s.reads,0,"ordinary vendors never query the calendar")
    eq(a:IsAvailable(13432),false,"no current event means no Seersa marker")
    eq(s.offsets[1][1],-2,"read offset follows browsed month without changing it")
    eq(s.offsets[1][2],16,"query uses current native calendar day")
    eq(a:Reason(13432):find("not currently active",1,true)~=nil,true,"inactive status explains seasonal source")
    for i=1,2000 do eq(a:IsAvailable(13432),false) end
    eq(s.reads,1,"all recipe rows share one cached holiday read")
    s.events={holiday()};events.CALENDAR_UPDATE_EVENT_LIST()
    for _,id in ipairs({13420,13429,13432,13433,13435}) do eq(a:IsAvailable(id),true,"actual active holiday enables its vendors") end
    eq(s.reads,2,"native event invalidation triggers just one fresh read")
    eq(s.fires,2,"holiday changes invalidate source and recipe views")
    s.now={year=2027,month=1,monthDay=2,hour=10,minute=0};s.time=60
    eq(a:IsAvailable(13432),false,"event end is exclusive, no hardcoded yearly dates")
    s.events[1].startTime=SECRET;s.events[1].endTime=SECRET;events.PLAYER_ENTERING_WORLD()
    eq(a:IsAvailable(13432),false,"unreadable event interval does not invent availability")
    eq(a:Reason(13432):find("not confirmed",1,true)~=nil,true,"unknown calendar status is distinct from inactive")
end
do
    local a,s=setup()
    C_Calendar=nil
    eq(a:IsAvailable(13432),false,"missing native calendar does not create a live vendor")
    eq(a:IsAvailable(42),true,"missing calendar never disables ordinary sources")
    eq(a:IsAvailable(SECRET),true,"unknown unrelated identity is not inspected")
    s.combat=true
    eq(a:ReadWinterVeil(),nil,"combat does not query calendar data")
end
do
    for _,name in ipairs({"Feast of Winter Veil","Winterhauchfest","Voile d'hiver",
        "El festín del Festival de Invierno","Festa do Véu de Inverno","Зимний Покров",
        "겨울맞이 축제","冬幕节","冬幕節"})do
        local a,s=setup()
        local event=holiday();event.name,event.title=name,name;s.events={event}
        eq(a:IsAvailable(13432),true,"native localized holiday name enables the seasonal vendor: "..name)
    end
end
do
    local a,s=setup();s.events={holiday()}
    eq(a:IsAvailable(13432),true,"active event establishes the calendar cache")
    s.time,s.combat=61,true
    eq(a:IsAvailable(13432),false,"combat temporarily withholds seasonal map availability")
    eq(s.reads,1,"combat does not query or overwrite the calendar cache")
    s.combat=false
    eq(a:IsAvailable(13432),true,"the calendar is refreshed immediately after combat")
    eq(s.reads,2,"combat did not postpone the next readable calendar update")
end
print("availability: "..assertions.." assertions passed")
