local _, PC = ...

-- Source points are fixed-width facts. Read only the point currently requested;
-- login never constructs the complete spawn catalogue as individual tables.
-- Weak values preserve a live point's identity without retaining past zones.
local cache = setmetatable({}, {__mode="v"})
local fields = {__index=function(point,key)
    if key=="x" then return rawget(point,2) end
    if key=="y" then return rawget(point,3) end
    local metadata=PC.Data and PC.Data.QuestPointFields
    local row=metadata and metadata[rawget(point,1)]
    return row and row[key]
end}

function PC:GetQuestPoint(value)
    if type(value)=="table" then return value end
    if type(value)~="number" or value%1~=0 then return end
    if value<1 then return end
    local data=self.Data
    local bank=data and data.QuestPointBank
    if type(bank)~="string" or value> #bank/12 then return end
    if cache[value] then return cache[value] end
    local offset=(value-1)*12
    local metadata=tonumber(bank:sub(offset+1,offset+4),16)
    local x=tonumber(bank:sub(offset+5,offset+8),16)
    local y=tonumber(bank:sub(offset+9,offset+12),16)
    if not metadata or not x or not y or x>10000 or y>10000
        or not data.QuestPointFields or not data.QuestPointFields[metadata] then return end
    local point=setmetatable({metadata,x/10000,y/10000},fields)
    cache[value]=point
    return point
end
