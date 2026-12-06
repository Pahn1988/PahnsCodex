-- Synthetic, noiseless projection samples. Only compare views with four or more visible points.
local p={}
for _,file in ipairs({"Data/Dungeons","Data/NavigationAnchors","Dungeons/MarkerPosition"})do
 assert(loadfile("PahnsCodex/"..file..".lua"))("PahnsCodex",p)
end
local src=assert(io.open('PahnsCodex/Dungeons/DungeonLocator.lua')):read('*a')
local set=assert(loadstring(src:match('(local function VisibleSet.-)local function Synchronized')..'return VisibleSet'))()
local all,seen,fit,out=0,0,0,0
for _,d in ipairs(p.DungeonData.dungeons)do
 local w=p.DungeonData.floors[d.floorIDs[1]].world
 local n=(w[1]+w[3])*.5;local z=(w[2]+w[4])*.5
 local seed={north=n,west=z}
 local rn,rw,rz=n+.13*(w[3]-w[1]),z-.22*(w[4]-w[2]),63
 for _,f in ipairs({"Horde","Alliance"})do
  for i=1,36 do
   all=all+1
   local yaw,pitch=i*math.pi/18,-.23
   local cy,sy,cp,sp=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch)
   local pool={}
   for _,a in ipairs(p.Data.NavigationAnchors)do if not a.faction or a.faction==f then
     local n,w,z=a.north-rn,a.west-rw,a.z-rz
     local depth=cy*cp*n+sy*cp*w+sp*z+11
     local x,y=1.76*(n*sy-w*cy)/depth,1.76*(z*cp-sp*(n*cy+w*sy))/depth
     if depth>0 and math.abs(x)<1.7 and math.abs(y)<.96 then pool[#pool+1]={x=x,y=y,anchor=a,index=#pool+1} end
   end end
   if #pool>=4 then
     seen=seen+1
     local s={}
     for _,k in ipairs(set(pool,seed)) do s[#s+1]=pool[k] end
     local r=p.MarkerPosition:Solve(s,seed,1.77778,11)
     if r then
      fit=fit+1
      if math.abs(r.north-rn)>.1 or math.abs(r.west-rw)>.1 then out=out+1;print('wrong result',d.id)end
     end
   end
  end
 end
end
assert(seen>0 and fit>=.92*seen and out==0,"unreliable projection on a catalogued map")
print(string.format("Marker geometry: %d static views, %d with enough markers, %d solved, %d wrong",all,seen,fit,out))

-- Sweep camera angles, vertical tilt, dungeon extents and both anchor
-- types. The camera alone knows the height of a public 2-D map point.
local mixed,tries,bad=0,0,0
for _,d in ipairs(p.DungeonData.dungeons) do
    local w=p.DungeonData.floors[d.floorIDs[1]].world
    local seed={north=(w[1]+w[3])/2,west=(w[2]+w[4])/2}
    local n0,w0,z0=seed.north+(w[3]-w[1])*.11,seed.west-(w[4]-w[2])*.14,80
    for i=1,12 do
        local yaw,pitch=i*math.pi/6,(i%3-1)*.20
        local cy,sy,cp,sp=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch)
        for h=0,3 do
            local pool={}
            for j=1,10 do
                local forward=980+j*809%4600
                local right=(j-5.5)*.16*forward
                local height=j*229%450-180
                local depth=cp*forward+sp*height+14
                local a={north=n0+forward*cy+right*sy,west=w0+forward*sy-right*cy}
                if j<=h then a.z=z0+height end
                pool[j]={x=1.76*right/depth,y=1.76*(height*cp-forward*sp)/depth,anchor=a,index=j}
            end
            local shots={}
            for _,k in ipairs(set(pool,seed)) do shots[#shots+1]=pool[k] end
            local fit=p.MarkerPosition:Solve(shots,seed,1.77778,14)
            tries=tries+1
            if fit then
                mixed=mixed+1
                if math.abs(fit.north-n0)>.1 or math.abs(fit.west-w0)>.1 then bad=bad+1 end
                if h==0 then assert(fit.z==nil) end
                shots[3].x=shots[3].x+.09
                assert(not p.MarkerPosition:Solve(shots,seed,1.77778,14),"reject a bad map projection")
            end
        end
    end
end
assert(mixed>.94*tries and bad==0,"unreliable mixed map/taxi measurements")
print(("Supplemental map references: %d/%d synthetic poses, %d wrong"):format(mixed,tries,bad))
