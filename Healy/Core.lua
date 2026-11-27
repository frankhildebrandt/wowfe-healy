local addonName, ns = ...
local events = CreateFrame("Frame")
local defaults = {
    enabled = true, health = true, buffs = true, hotPrediction = true, thorns = "tank",
    paladinBlessing = "auto",
    expiring = true, expireWarningSeconds = 60, groupWidth = 200, groupHeight = 64,
}
ns.defaults = defaults
-- Saved keys of removed features. Heal thresholds relied on combat-log access
-- that Forever no longer grants to addons, so their samples are meaningless.
local obsoleteKeys = {"healMarkers", "healSamples"}
local initialized = false
local healthElapsed, buffElapsed = 0, 0

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cff8de2b1Healy|r: " .. message)
end

local function UpdateActive()
    ns.active = ns.db.enabled and ns.IsSupportedClass(ns.GetPlayerClass())
end

local function Refresh()
    UpdateActive()
    if not ns.active or ns.db.hotPrediction == false then ns.ClearHealPredictions() end
    ns.ApplyFrameSize()
    ns.ClearBuffs()
    ns.RefreshAuraSettings()
    ns.RefreshFrames(true)
end

local function IsValidOption(key, value)
    if key == "thorns" then
        return value == "tank" or value == "all" or value == "off"
    elseif key == "paladinBlessing" then
        return value == "off" or value == "auto" or value == "might"
            or value == "wisdom" or value == "kings"
    elseif key == "enabled" or key == "health" or key == "buffs" or key == "expiring"
        or key == "hotPrediction" then
        return type(value) == "boolean"
    elseif key == "expireWarningSeconds" or key == "groupWidth" or key == "groupHeight" then
        if type(value) ~= "number" or value ~= value then return false end
        local minimum = key == "groupWidth" and 140 or (key == "groupHeight" and 60 or 10)
        local maximum = key == "groupWidth" and 320 or (key == "groupHeight" and 100 or 300)
        local step = key == "groupHeight" and 4 or 10
        return value >= minimum and value <= maximum and value % step == 0
    end
    return false
end

function ns.SetOption(key, value)
    if not IsValidOption(key, value) then return false end
    if ns.db[key] ~= value then
        ns.db[key] = value
        Refresh()
        ns.NotifySettingsChanged(key)
    end
    return true
end

local function Status()
    local version, _, _, interface = GetBuildInfo()
    Print(string.format("%s · Client %s / Interface %s · %d Fenster angebunden.",
        ns.active and "aktiv" or "inaktiv", version, interface, ns.CountFrames()))
    local profile = ns.GetClassSpells()
    local detail = profile and "; Klasse: " .. profile.label or ""
    if ns.GetPlayerClass() == "DRUID" then
        detail = detail .. "; Dornen: " .. ({tank = "nur Tanks", all = "alle", off = "aus"})[ns.db.thorns]
    end
    Print("Buffprüfung: " .. (ns.CanCheckBuffs() and "verfügbar" or "pausiert / nicht zugänglich") .. detail .. ".")
    if not profile then Print("Healy unterstützt Druiden, Paladine, Priester und Schamanen.") end
end

local function Command(input)
    input = input:lower():match("^%s*(.-)%s*$")
    local command, value = input:match("^(%S+)%s*(.-)$")
    if command == "an" or command == "aus" then
        ns.SetOption("enabled", command == "an")
        Print(ns.db.enabled and "eingeschaltet." or "ausgeschaltet.")
    elseif command == "leben" or command == "buffs" then
        if value ~= "an" and value ~= "aus" then
            Print("Verwendung: /healy " .. command .. " an|aus")
            return
        end
        ns.SetOption(command == "leben" and "health" or "buffs", value == "an")
        Print((command == "leben" and "Lebensanzeige: " or "Buffhinweise: ") .. value)
    elseif command == "dornen" then
        local modes = {tank = "tank", alle = "all", aus = "off"}
        if not modes[value] then
            Print("Verwendung: /healy dornen tank|alle|aus")
            return
        end
        ns.SetOption("thorns", modes[value])
        Print("Dornenhinweise: " .. value)
    elseif command == "status" then
        Status()
    else
        if not ns.OpenSettings() then
            Print("Die Einstellungen sind nach dem Laden der WoW-Optionen unter AddOns > Healy erreichbar.")
        end
    end
end

-- Deletes saved data of removed features so it does not linger in HealyDB.
local function RemoveObsoleteData(db)
    for _, key in ipairs(obsoleteKeys) do db[key] = nil end
end

local function Initialize()
    HealyDB = type(HealyDB) == "table" and HealyDB or {}
    RemoveObsoleteData(HealyDB)
    for key, default in pairs(defaults) do
        if not IsValidOption(key, HealyDB[key]) then HealyDB[key] = default end
    end
    ns.db = HealyDB
    ns.RegisterSettings()
    ns.UpdateKnownBuffs()
    UpdateActive()
    initialized = true
    SLASH_HEALY1 = "/healy"
    SlashCmdList.HEALY = Command
    ns.ApplyFrameSize()
end

events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_ROLES_ASSIGNED")
events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
local predictionEvents = {
    UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_AURA = true, PLAYER_EQUIPMENT_CHANGED = true, PLAYER_TALENT_UPDATE = true,
    SPELL_TEXT_UPDATE = true,
}
for event in pairs(predictionEvents) do events:RegisterEvent(event) end

events:SetScript("OnEvent", function(_, event, ...)
    local arg1 = ...
    if event == "ADDON_LOADED" and arg1 == addonName and not initialized then
        Initialize()
        return
    end
    if not initialized then return end
    ns.HandleHealPredictionEvent(event, ...)
    if predictionEvents[event] then return end
    if event == "ADDON_LOADED" then ns.RegisterSettings() end
    if event == "PLAYER_REGEN_DISABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        -- Restriction-change events may precede the active restriction state.
        -- Clear now, query again only on the next scheduled refresh.
        ns.ClearBuffs()
        buffElapsed = 0
        return
    end
    if event == "SPELLS_CHANGED" or event == "PLAYER_LOGIN" then
        ns.UpdateKnownBuffs()
        UpdateActive()
    end
    ns.discoveryPending = true
    ns.sizePending = true
    ns.ClearBuffs()
    buffElapsed = 1
end)

events:SetScript("OnUpdate", function(_, elapsed)
    if not initialized then return end
    healthElapsed = healthElapsed + elapsed
    buffElapsed = buffElapsed + elapsed
    if healthElapsed < 0.2 then return end
    healthElapsed = 0
    if ns.discoveryPending then ns.DiscoverFrames() end
    if ns.sizePending then ns.ApplyFrameSize() end
    if ns.nativeVisibilityPending then ns.RefreshNativeVisibility() end
    local refreshBuffs = buffElapsed >= 1
    if refreshBuffs then buffElapsed = 0 end
    if refreshBuffs and ns.auraConfigPending and not InCombatLockdown() then ns.RefreshAuraSettings() end
    ns.RefreshFrames(refreshBuffs)
end)
