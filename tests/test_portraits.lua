local checks=0
local function check(v,m)checks=checks+1;assert(v,m)end
local SECRET={}
local s={calls=0,clears=0,timers={},combat=false,enabled=true,visible=true}
local PC={Util={}}
function PC:RegisterModule(name,module)self[name]=module end
function PC:IsCombat()return s.combat end
function PC:IsFeatureEnabled()return s.enabled end
assert(loadfile("tests/core_fixture.lua"))(PC)
function PC.Util.IsPublic(v)return v~=SECRET end
function PC.Util.IsNumber(v)return v~=SECRET and type(v)=="number" and v==v end
C_Timer={After=function(delay,fn)s.timers[#s.timers+1]=fn end}
SetPortraitTextureFromCreatureDisplayID=function(t,id)s.calls=s.calls+1;t.display=id end
assert(loadfile("PahnsCodex/Core/Portraits.lua"))("PahnsCodex",PC)
local t={}
function t:SetTexture(v)self.texture=v;self.display=nil;if v==nil then s.clears=s.clears+1 end end
function t:SetTexCoord(...)self.crop={...}end
function t:Show()self.shown=true end
function t:SetShown(v)self.shown=v end
local owner={IsVisible=function()return s.visible end}
check(PC.Portraits:Apply(t,owner,100,nil),"actual display request is accepted")
for i=1,10 do PC.Portraits:Apply(t,owner,100,nil) end
check(s.calls==1 and s.clears==1,"ordinary refresh never restarts or clears an in-flight portrait")
while #s.timers>0 do table.remove(s.timers,1)() end
check(s.calls==3,"native portrait receives at most two delayed retries")
check(s.clears==1,"delayed draws retain the native loading surface")
PC.Portraits:Apply(t,owner,200,nil)
check(t.display==200,"recycled row binds the new boss")
PC.Portraits:Apply(t,owner,nil,"ExactIllustration",{.25,.75,0,1})
local before=s.calls
while #s.timers>0 do table.remove(s.timers,1)() end
check(s.calls==before and t.texture=="ExactIllustration","stale callbacks cannot paint the previous boss")
check(t.crop[1]==.25 and t.crop[2]==.75,"actual illustration retains its centre crop")
SetPortraitTextureFromCreatureDisplayID=function()return false end
check(PC.Portraits:Apply(t,owner,300,"NativeFallback",{.25,.75,0,1}),"rejected display can use its own verified illustration")
check(t.texture=="NativeFallback" and t.shown,"actual fallback illustration is visible")
PC.Portraits:Apply(t,owner,nil,nil)
check(t.texture==nil and not t.shown,"unknown boss has no invented picture")
PC.Portraits:Apply(t,owner,SECRET,SECRET,SECRET,SECRET)
check(t.texture==nil and not t.shown,"restricted identities and artwork are not recovered")
SetPortraitTextureFromCreatureDisplayID=function(t,id)s.calls=s.calls+1;t.display=id end
PC.Portraits:Apply(t,owner,400,nil)
s.visible=false;before=s.calls
while #s.timers>0 do table.remove(s.timers,1)() end
check(s.calls==before,"hidden owners consume no delayed native portrait work")
s.visible=true;s.combat=true
check(not PC.Portraits:Apply(t,owner,500,nil),"combat skips portrait mutations")
s.combat=false;s.enabled=false
check(not PC.Portraits:Apply(t,owner,500,nil),"disabled dungeon module does no portrait work")
print(string.format("portraits: %d assertions passed",checks))
