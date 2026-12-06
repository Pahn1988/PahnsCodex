local _, PC = ...

-- English keys are also the fallback. Only the matching static catalog is
-- retained; looking up missing keys never adds entries or changes game text.
local supported = {enUS=true,enGB=true,deDE=true,frFR=true,esES=true,esMX=true,
    itIT=true,ptBR=true,ruRU=true,koKR=true,zhCN=true,zhTW=true}
local locale = "enUS"
if type(GetLocale) == "function" then
    local ok, value = pcall(GetLocale)
    local public = type(issecretvalue) ~= "function" or not issecretvalue(value)
    if ok and public and type(value) == "string" and supported[value] then locale = value end
end
PC.locale = locale
PC.LocaleStrings = {}

function PC.Translate(text)
    return PC.LocaleStrings[text] or text
end
