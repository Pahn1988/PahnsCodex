local f=assert(io.open("tests/test_integration.lua"))
local s=f:read("*a");f:close()
local setup=assert(loadstring(s:sub(1,assert(s:find("\ndo\n",1,true))-1).."\nreturn setup"))()
-- This represents the old assignment in the account file copied under the
-- new filename. Test a separate already migrated profile as well.
PahnMapsDB={settings={infotextDisplay="cooldowns",mapScale=.84},characters={other={readyAt=123}}}
local pc=setup(nil)
assert(PahnsCodexDB==PahnMapsDB and pc.db==PahnsCodexDB.settings)
assert(pc.db.mapScale==.84 and pc.db.infotextDisplay=="cooldowns")
assert(PahnsCodexDB.characters.other.readyAt==123 and pc.db.dungeonMarkerPosition==false)
local fresh={settings={infotextDisplay="quests"},characters={new={readyAt=321}}}
pc=setup(fresh)
assert(PahnsCodexDB==fresh and pc.db.infotextDisplay=="quests")
assert(PahnMapsDB.characters.other.readyAt==123 and fresh.characters.other==nil)
assert(SLASH_PAHNSCODEX1=="/pahnscodex" and SLASH_PAHNSCODEX2=="/pcodex")
print("Profile migration and existing profile protection passed")
