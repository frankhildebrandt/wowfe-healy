local _, ns = ...
local events = CreateFrame("Frame")
local toolbar, casts = {}, {}
local playerGUID, samples, nextScan, elapsed = nil, nil, 0, 0
ns.toolbarHeals = toolbar

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function Number(value)
    return not Secret(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

local function Text(value)
    return not Secret(value) and type(value) == "string" and value ~= ""
end

local function Enabled()
    return ns.active and ns.db and ns.db.healMarkers ~= false
end

local function EventReader()
    if C_CombatLog and C_CombatLog.GetCurrentEventInfo then return C_CombatLog.GetCurrentEventInfo end
    if CombatLogGetCurrentEventInfo then return CombatLogGetCurrentEventInfo end
    if C_CombatLogInternal then return C_CombatLogInternal.GetCurrentEventInfo end
end

local function CanLearn()
    if not Enabled() or not samples or not EventReader() then return false end
    if C_CombatLog and C_CombatLog.IsCombatLogRestricted then
        local ok, restricted = pcall(C_CombatLog.IsCombatLogRestricted)
        return ok and not Secret(restricted) and restricted == false
    end
    return true
end

local function Initialize()
    if samples or not ns.db or InCombatLockdown() or not UnitGUID then return end
    local ok, guid = pcall(UnitGUID, "player")
    if not ok or not Text(guid) then return end
    playerGUID = guid
    if type(ns.db.healSamples) ~= "table" then ns.db.healSamples = {} end
    local saved = ns.db.healSamples[guid]
    if type(saved) ~= "table" or saved.version ~= 1 or type(saved.spells) ~= "table" then
        saved = {version = 1, spells = {}}
        ns.db.healSamples[guid] = saved
    end
    samples = saved.spells
end

function ns.GetAverageHeal(spellID)
    if not Number(spellID) or not samples then return nil end
    local sample = samples[spellID]
    if type(sample) ~= "table" or not Number(sample.mean) or sample.mean <= 0
        or not Number(sample.count) or sample.count < 1 or sample.count % 1 ~= 0 then return nil end
    return sample.mean, sample.count
end

local function Finish(spellID, key)
    local cast = casts[spellID] and casts[spellID][key]
    if not cast then return end
    for _, amount in pairs(cast.targets) do
        if Number(amount) and amount > 0 then
            local mean, count = ns.GetAverageHeal(spellID)
            count = (count or 0) + 1
            samples[spellID] = {mean = (mean or 0) + (amount - (mean or 0)) / count, count = count}
        end
    end
    casts[spellID][key] = nil
    if not next(casts[spellID]) then casts[spellID] = nil end
end

-- Read action slots outside combat; exact spell IDs preserve downranked heals.
-- Macro resolution uses the client's selected spell, never parses macro text.
local function ScanToolbar(now)
    if InCombatLockdown() or now < nextScan or not GetActionInfo then return end
    nextScan = now + 1
    local found, seen = {}, {}
    for slot = 1, MAX_ACTION_BUTTONS or 180 do
        local ok, kind, spellID = pcall(GetActionInfo, slot)
        if ok and not Secret(kind) and Number(spellID) then
            if kind == "macro" and C_ActionBar and C_ActionBar.GetSpell then
                ok, spellID = pcall(C_ActionBar.GetSpell, slot)
            elseif kind == "macro" and GetMacroSpell then
                ok, spellID = pcall(GetMacroSpell, spellID)
            elseif kind ~= "spell" then
                ok = false
            end
            if ok and Number(spellID) and spellID > 0 and not seen[spellID] then
                seen[spellID] = true
                local icon
                if C_Spell and C_Spell.GetSpellTexture then
                    local iconOK, texture = pcall(C_Spell.GetSpellTexture, spellID)
                    if iconOK and not Secret(texture) then icon = texture end
                end
                found[#found + 1] = {spellID = spellID, slot = slot, icon = icon}
            end
        end
    end
    for index = #toolbar, 1, -1 do toolbar[index] = nil end
    for index, spell in ipairs(found) do toolbar[index] = spell end
    return true
end

local function OnToolbar(spellID)
    for _, spell in ipairs(toolbar) do
        if spell.spellID == spellID then return true end
    end
    return false
end

-- Combat-log amount already includes overhealing. Sum it once per cast and
-- recipient, including critical heals and all ticks, rather than per event.
local function ReadEvent(_, event, _, source, _, _, _, target, _, _, _, spellID, _, _, amount)
    if Secret(event) or Secret(source) or Secret(target) or Secret(spellID) then casts = {}; return end
    if source ~= playerGUID or not Number(spellID) or not OnToolbar(spellID) then return end
    local periodic = ns.periodicSpells and ns.periodicSpells[spellID] ~= nil
    local key = periodic and target or "*"
    local now = GetTime()
    if event == "SPELL_CAST_SUCCESS" then
        if periodic and not Text(target) then return end
        Finish(spellID, key)
        casts[spellID] = casts[spellID] or {}
        casts[spellID][key] = {started = now, last = now, targets = {}, periodic = periodic}
    elseif event == "SPELL_HEAL" or event == "SPELL_PERIODIC_HEAL" then
        local cast = casts[spellID] and casts[spellID][key]
        if not cast then return end
        if not Text(target) or not Number(amount) or amount < 0 then
            casts[spellID][key] = nil
            return
        end
        cast.targets[target] = (cast.targets[target] or 0) + amount
        cast.last = now
    elseif event == "SPELL_AURA_REMOVED" and periodic and Text(target) then
        Finish(spellID, key)
    end
end

function ns.UpdateHealStats()
    Initialize()
    if not Enabled() then casts = {}; return end
    local now = GetTime()
    if ScanToolbar(now) and ns.PrepareHealMarkers then ns.PrepareHealMarkers() end
    if not CanLearn() then casts = {}; return end
    for spellID, records in pairs(casts) do
        for key, cast in pairs(records) do
            if now - cast.started > 120 then
                records[key] = nil -- Missing aura removal must not become a partial HoT sample.
            elseif not cast.periodic and now - cast.last >= 5 then
                Finish(spellID, key)
            end
        end
    end
end

function ns.HandleHealStatsEvent(event)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" or event == "COMBAT_LOG_EVENT_INTERNAL_UNFILTERED" then
        if not CanLearn() then casts = {}; return end
        local ok = pcall(function() ReadEvent(EventReader()()) end)
        if not ok then casts = {} end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_TALENT_UPDATE" then
        casts = {}
        if samples then
            for spellID in pairs(samples) do samples[spellID] = nil end
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ADDON_RESTRICTION_STATE_CHANGED" then
        casts, nextScan = {}, 0
    else
        nextScan = 0
    end
end

for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "UPDATE_MACROS",
    "SPELLS_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_TALENT_UPDATE",
    "ADDON_RESTRICTION_STATE_CHANGED"}) do events:RegisterEvent(event) end
-- Forever may expose only its public internal callback. Never use SecureOnly APIs.
local logEvent = (C_CombatLog and C_CombatLog.GetCurrentEventInfo or CombatLogGetCurrentEventInfo)
    and "COMBAT_LOG_EVENT_UNFILTERED" or "COMBAT_LOG_EVENT_INTERNAL_UNFILTERED"
pcall(events.RegisterEvent, events, logEvent)
events:SetScript("OnEvent", function(_, event) ns.HandleHealStatsEvent(event) end)
events:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.25 then return end
    elapsed = 0
    ns.UpdateHealStats()
end)
