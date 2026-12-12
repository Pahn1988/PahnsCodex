-- Load the shared helpers for isolated module tests without replacing their event handlers.
local PC = ...
local core = {}
local env = setmetatable({
    CreateFrame = function() return {SetScript=function() end, RegisterEvent=function() return true end} end,
    SlashCmdList = {},
}, {__index = _G})
setfenv(assert(loadfile("PahnsCodex/Core/Core.lua")), env)("PahnsCodex", core)
PC.Util.Read = core.Util.Read
PC.Util.NPCID = core.Util.NPCID
PC.professionIDs = core.professionIDs
PC.IsFeatureEnabled = PC.IsFeatureEnabled or core.IsFeatureEnabled
PC.IsSourceEnabled = core.IsSourceEnabled
PC.IsSourceSetting = core.IsSourceSetting
