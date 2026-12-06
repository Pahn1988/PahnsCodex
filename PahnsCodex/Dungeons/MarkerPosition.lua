local _, PC = ...
-- Copyright 2026 Pahn. SPDX-License-Identifier: MIT
-- Perspective fit for public, unclamped screen markers. This module has no
-- access to tracking, UI or game APIs. Coordinates use north/west/up.
local Fit = {}
PC.MarkerPosition = Fit
local abs, sin, cos, sqrt = math.abs, math.sin, math.cos, math.sqrt
local function atan2(y,x)
    if math.atan2 then return math.atan2(y,x) end
    if x==0 then return y>=0 and math.pi/2 or -math.pi/2 end
    return math.atan(y/x)+(x<0 and (y>=0 and math.pi or -math.pi) or 0)
end
Fit.Angle=atan2

-- Six unknowns: camera coordinates in thousands of yards, yaw, pitch,
-- focal length in half-viewport heights. Fit focal length instead of
-- assuming a screen ratio or changing camera settings.
local function equations(samples,p,normal)
    local cy,sy,cp,sp,f=cos(p[4]),sin(p[4]),cos(p[5]),sin(p[5]),p[6]
    if not (f>.35 and f<8 and cp>.05) then return end
    local cost,peak=0,0
    local j,k={},{}
    for _,s in ipairs(samples) do
        local t=s.anchor
        local n,w=t.north*.001-p[1],t.west*.001-p[2]
        local a,b=n*cy+w*sy,n*sy-w*cy
        local ex,ey
        if t.z then
            local z=t.z*.001-p[3]
            local depth=a*cp+z*sp
            if depth<.005 then return end
            local x,y=b/depth,(z*cp-a*sp)/depth
            ex,ey=s.x-f*x,s.y-f*y
            if normal then
                local h=f/depth
                j[1],j[2],j[3]=h*(x*cp*cy-sy),h*(x*cp*sy+cy),h*x*sp
                k[1],k[2],k[3]=h*(sp+y*cp)*cy,h*(sp+y*cp)*sy,h*(y*sp-cp)
                j[4],j[5],j[6]=h*(a+x*cp*b),-f*x*y,x
                k[4],k[5],k[6]=h*b*(sp+y*cp),-f*(1+y*y),y
            end
        else
            -- The public map API gives no elevation. Eliminate it from
            -- the two perspective equations to get one horizontal bearing.
            if a<.005 then return end
            local u,g=b/a,f*cp-s.y*sp
            ex,ey=s.x-g*u,0
            if normal then
                j[1],j[2],j[3]=g/a*(u*cy-sy),g/a*(u*sy+cy),0
                j[4],j[5],j[6]=g*(1+u*u),(-f*sp-s.y*cp)*u,cp*u
                for c=1,6 do k[c]=0 end
            end
        end
        local error=ex*ex+ey*ey
        cost,peak=cost+error,math.max(peak,error)
        if normal then
            for r=1,6 do
                local row=normal[r]
                for c=1,6 do row[c]=row[c]+j[r]*j[c]+k[r]*k[c] end
                row[7]=row[7]+j[r]*ex+k[r]*ey
            end
        end
    end
    return cost,peak
end

-- Solve the least-squares step and recover two inverse diagonal entries
-- to detect markers that constrain direction but hardly constrain range.
local function reduce(m)
    for c=1,6 do
        local pick=c
        for r=c+1,6 do if abs(m[r][c])>abs(m[pick][c]) then pick=r end end
        local row=m[pick]
        m[c],m[pick]=row,m[c]
        local pivot=row[c]
        if abs(pivot)<1e-12 then return end
        for i=c,9 do row[i]=row[i]/pivot end
        for r=1,6 do
            if r~=c then
                local target,factor=m[r],m[r][c]
                for i=c,9 do target[i]=target[i]-row[i]*factor end
            end
        end
    end
    return m[1][8]+m[2][9]
end

function Fit:Solve(samples,seed,aspect,zoom,prior)
    local count=#samples
    if count<4 or count>7 then return end
    local heights=0
    for _,s in ipairs(samples) do if s.anchor.z then heights=heights+1 end end
    local dof=count+heights-(heights>0 and 6 or 5)
    if dof<2 then return end
    local p={}
    if prior then
        for i=1,6 do p[i]=prior[i] end
    else
        -- Dungeon bounds are only an initial guess for the optimization.
        -- Use a distant marker for the first orientation estimate.
        local ref,span
        for _,s in ipairs(samples) do
            local d=(s.anchor.north-seed.north)^2+(s.anchor.west-seed.west)^2
            if not span or d>span then ref,span=s,d end
        end
        local a=ref.anchor
        local f=math.min(2,math.max(1.25,aspect))
        local pitch=atan2(a.z or 0,sqrt(span))-math.atan(ref.y/f)
        local yaw=atan2(a.west-seed.west,a.north-seed.north)+atan2(ref.x,f*cos(pitch)-ref.y*sin(pitch))
        p={seed.north*.001,seed.west*.001,0,yaw,pitch,f}
    end
    local m={{},{},{},{},{},{}}
    local trial={}
    for iter=1,12 do
        for i=1,6 do
            for j=1,9 do m[i][j]=0 end
        end
        m[1][8],m[2][9]=1,1
        local cost,peak=equations(samples,p,m)
        if not cost then return end
        if heights==0 then m[3][3]=1 end -- no vertical coordinate to fit
        local sensitivity=reduce(m)
        if not sensitivity or sensitivity<=0 then return end
        local magnitude=0
        for i=1,6 do magnitude=math.max(magnitude,abs(m[i][7])) end
        if magnitude<1e-6 then
            local residual=sqrt(cost/dof)
            local error=1000*math.max(.000005,residual)*sqrt(sensitivity)
            if not (peak<.000004 and error<8) then return end
            -- Project from the camera towards its look-at point. Camera
            -- collision and offsets can shift the player relative to it.
            local range=zoom*cos(p[5])
            return {north=p[1]*1000+range*cos(p[4]),west=p[2]*1000+range*sin(p[4]),
                z=heights>0 and p[3]*1000+zoom*sin(p[5]) or nil,error=error,pose=p}
        end
        local scale=math.min(1,1/magnitude)
        local improved=false
        for attempt=1,7 do
            for i=1,6 do trial[i]=p[i]+scale*m[i][7] end
            local nextCost=equations(samples,trial)
            if nextCost and nextCost<cost then
                p,trial=trial,p
                improved=true
                break
            end
            scale=scale*.5
        end
        if not improved then return end
    end
end
