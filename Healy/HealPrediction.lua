local _, ns = ...

-- Native incoming heals remain Blizzard's responsibility. This separate strip
-- is an estimate of our own remaining HoT ticks, learned from readable buffs.
-- Nothing is learned from combat auras, hidden cast targets or health values.
-- The shared client-verified catalog contains periodic heals only. Shields,
-- reactive charges and direct heals remain entirely in Blizzard's native UI.
local families = ns.periodicSpells or {}

local learned, running, pending = {}, {}, {}
local owners, names, scanned = {}, {}, {}
local widgets, nextRosterRead, nextSpellRead = {}, 0, 0
local filter = "HELPFUL|PLAYER"

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function Number(value)
    return not Secret(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

local function ReadableTable(value)
    if Secret(value) or type(value) ~= "table" then return false end
    if canaccesstable then
        local ok, accessible = pcall(canaccesstable, value)
        if not ok or Secret(accessible) or accessible ~= true then return false end
    end
    return true
end

local function Field(value, key)
    if not ReadableTable(value) then return nil end
    local ok, result = pcall(function() return value[key] end)
    if ok and not Secret(result) then return result end
end

local function BooleanQuery(query, unit)
    if not query then return nil end
    local ok, value = pcall(query, unit)
    if ok and not Secret(value) and type(value) == "boolean" then return value end
end

local function Enabled()
    if not ns.active or not ns.db or ns.db.hotPrediction == false then return false end
    local profile = ns.GetClassSpells and ns.GetClassSpells()
    return profile ~= nil and profile.hasPeriodicHealing == true
end

local function AddName(name, owner)
    if Secret(name) or type(name) ~= "string" or name == "" then return end
    if names[name] == nil or names[name] == owner then names[name] = owner
    else names[name] = false end -- A same-name player must never get another's HoT.
end

-- Maps group unit tokens to GUIDs and cast-target names to GUIDs. Party and
-- raid identities stay readable in combat (SecretWhenUnitIdentityRestricted
-- only hides non-group units), so this also runs during combat. Secret
-- identities, e.g. player names in PvP, are skipped and never attributed.
-- Cast targets name cross-realm members as "Name-Realm" or, in Forever's
-- UNIT_SPELLCAST_SENT payload, "Name Realm". Character names cannot contain
-- spaces, so neither form can collide with another member's bare name.
local function AddRealmNames(name, realm, owner)
    AddName(name .. "-" .. realm, owner)
    AddName(name .. " " .. realm, owner)
end

local function ReadRoster(now)
    if now < nextRosterRead then return end
    nextRosterRead = now + 1
    owners, names = {}, {}
    local units = {"player"}
    for index = 1, 4 do units[#units + 1] = "party" .. index end
    for index = 1, 40 do units[#units + 1] = "raid" .. index end
    for _, unit in ipairs(units) do
        if BooleanQuery(UnitExists, unit) then
            local ok, guid = pcall(UnitGUID, unit)
            if ok and not Secret(guid) and type(guid) == "string" and guid ~= "" then
                owners[unit] = guid
                local nameOK, name, realm = pcall(UnitName, unit)
                if nameOK and not Secret(name) and type(name) == "string" then
                    AddName(name, guid)
                    if not Secret(realm) and type(realm) == "string" and realm ~= "" then
                        AddRealmNames(name, realm, guid)
                    end
                end
            end
        end
    end
end

-- Deliberately narrow EN/DE aura wording. Unknown locales or descriptions do
-- not produce guessed numbers. Both the tick amount and interval come from
-- the actual applied aura, including the caster's current healing bonuses.
local function ReadableHealingText(text)
    if Secret(text) or type(text) ~= "string" then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
    if text:find("%d[,.]%d") or text:find("%d%s+%d") then return nil end
    return text:gsub("sekunden?", "sek.")
end

local function TickFromText(text)
    text = ReadableHealingText(text)
    if not text then return nil end
    local amount, interval = text:match("heals%s+(%d+)%s+damage%s+every%s+(%d+)%s+sec")
    if not amount then amount, interval = text:match("heals%s+(%d+)%s+health%s+every%s+(%d+)%s+sec") end
    if not amount then amount, interval = text:match("restores%s+(%d+)%s+health%s+every%s+(%d+)%s+sec") end
    if not amount then
        interval, amount = text:match("heilt%s+alle%s+(%d+)%s+sek[%.,]*%s+um%s+(%d+)")
    end
    if not amount then
        interval, amount = text:match("heilt%s+alle%s+(%d+)%s+sek[%.,]*%s+(%d+)")
    end
    if not amount then
        interval, amount = text:match("alle%s+(%d+)%s+sek[%.,]*%s+um%s+(%d+)")
    end
    amount, interval = tonumber(amount), tonumber(interval)
    if Number(amount) and amount > 0 and Number(interval) and interval > 0 then
        return amount, interval
    end
end

local function DescriptionValues(text)
    text = ReadableHealingText(text)
    if not text then return nil end
    local total, duration
    if text:find("heals", 1, true) or text:find("restores", 1, true) then
        -- Match the amount directly attached to the periodic clause. In mixed
        -- spells such as Regrowth/Riptide the preceding direct heal is excluded.
        total, duration = text:match("(%d+)%s+over%s+(%d+)%s+sec")
        if not total then total, duration = text:match("(%d+)%s+damage%s+over%s+(%d+)%s+sec") end
        if not total then total, duration = text:match("(%d+)%s+health%s+over%s+(%d+)%s+sec") end
    elseif text:find("heilt", 1, true) then
        duration, total = text:match("im%s+verlauf%s+von%s+(%d+)%s+sek[%.,]*%s+um%s+weitere%s+(%d+)")
        if not total then duration, total = text:match("im%s+verlauf%s+von%s+(%d+)%s+sek[%.,]*%s+um%s+(%d+)") end
        if not total then total, duration = text:match("(%d+)%s+gesundheit%s+im%s+verlauf%s+von%s+(%d+)%s+sek") end
        -- Forever 1.60: "Heilt beim Ziel 12 Sek. lang 49 Punkt(e) Schaden."
        if not total then duration, total = text:match("(%d+)%s+sek[%.,]*%s+lang%s+(%d+)") end
    end
    total, duration = tonumber(total), tonumber(duration)
    if Number(total) and total > 0 and Number(duration) and duration > 0 then
        return {total = total, duration = duration}
    end
end

local function LearnDescriptions(now)
    if InCombatLockdown() or now < nextSpellRead then return end
    nextSpellRead = now + 30
    if not C_Spell or not C_Spell.GetSpellDescription or not IsPlayerSpell then
        nextSpellRead = now + 1
        return
    end
    for spellID in pairs(families) do
        local ok, known = pcall(IsPlayerSpell, spellID)
        if ok and not Secret(known) and known == true
            and not (learned[spellID] and learned[spellID].fromAura) then
            local textOK, text = pcall(C_Spell.GetSpellDescription, spellID)
            if textOK then
                local info = DescriptionValues(text)
                if info then learned[spellID] = info
                elseif not Secret(text) and (text == nil or text == "") then nextSpellRead = now + 1 end
            end
        end
    end
end

local function LearnAura(unit, aura, spellID, duration)
    local instanceID = Field(aura, "auraInstanceID")
    if not Number(instanceID) or not C_TooltipInfo or not C_TooltipInfo.GetUnitBuffByAuraInstanceID then
        return learned[spellID]
    end
    local ok, tooltip = pcall(C_TooltipInfo.GetUnitBuffByAuraInstanceID, unit, instanceID, filter)
    if not ok then return learned[spellID] end
    local lines = Field(tooltip, "lines")
    if not ReadableTable(lines) then return learned[spellID] end
    for index = 1, 64 do
        local line = Field(lines, index)
        if line == nil then break end
        local amount, interval = TickFromText(Field(line, "leftText"))
        if amount and interval then
            local ticks = duration / interval
            if ticks >= 1 and ticks <= 128 and math.abs(ticks - math.floor(ticks + 0.5)) < 0.001 then
                learned[spellID] = {amount = amount, interval = interval, duration = duration, fromAura = true}
                return learned[spellID]
            end
        end
    end
    return learned[spellID]
end

local function ScanUnit(unit, now)
    local owner = owners[unit]
    if not owner then return end
    scanned[unit] = now + 1
    local records = {}
    if not ns.CanCheckBuffs or not ns.CanCheckBuffs()
        or not C_Secrets or not C_Secrets.ShouldUnitAuraIndexBeSecret
        or not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex
        or BooleanQuery(UnitExists, unit) ~= true or BooleanQuery(UnitIsVisible, unit) ~= true
        or BooleanQuery(UnitIsConnected, unit) ~= true or BooleanQuery(UnitIsDeadOrGhost, unit) ~= false then
        running[owner] = nil
        return
    end
    for index = 1, 256 do
        local ok, secret = pcall(C_Secrets.ShouldUnitAuraIndexBeSecret, unit, index, filter)
        if not ok or Secret(secret) or secret ~= false then running[owner] = nil; return end
        local auraOK, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
        if not auraOK or Secret(aura) then running[owner] = nil; return end
        if aura == nil then running[owner] = records; return end
        if not ReadableTable(aura) then running[owner] = nil; return end
        local spellID = Field(aura, "spellId")
        if not Number(spellID) then running[owner] = nil; return end
        local family = families[spellID]
        if family then
            local duration, expiration = Field(aura, "duration"), Field(aura, "expirationTime")
            if Number(duration) and duration > 0 and Number(expiration)
                and expiration > now and expiration <= now + duration + 1 then
                local info = LearnAura(unit, aura, spellID, duration)
                if info then
                    local previous = records[family]
                    if not previous or expiration > previous.expiration then
                        records[family] = {amount = info.amount, interval = info.interval,
                            total = info.total, duration = duration, expiration = expiration}
                    end
                end
            end
        end
    end
    running[owner] = nil -- Truncated lists must never preserve a stale estimate.
end

local function Remaining(unit, now)
    local owner = owners[unit]
    local records = owner and running[owner]
    if not records then return 0 end
    if BooleanQuery(UnitIsDeadOrGhost, unit) ~= false
        or BooleanQuery(UnitIsConnected, unit) ~= true then
        running[owner] = nil
        return 0
    end
    local total = 0
    for family, record in pairs(records) do
        local left = record.expiration - now
        if left <= 0 then records[family] = nil
        elseif record.amount then
            total = total + record.amount * math.ceil(left / record.interval - 0.000001)
        else
            total = total + record.total * math.min(1, left / record.duration)
        end
    end
    return total
end

function ns.CreateHealPrediction(card)
    if card.healyPrediction then return card.healyPrediction end
    if InCombatLockdown() or not card.healthBar or not CreateFrame then return nil end
    for _, key in ipairs({"myHealPrediction", "otherHealPrediction"}) do
        if card[key] then card[key]:SetVertexColor(0.25, 1, 0.4, 0.7) end
    end
    local clip = CreateFrame("Frame", nil, card.healthBar)
    clip:EnableMouse(false)
    clip:SetClipsChildren(true)
    local bar = CreateFrame("StatusBar", nil, clip)
    bar:EnableMouse(false)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(0.1, 0.85, 0.9, 0.85)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    clip:Hide()
    card.healyPrediction = {clip = clip, bar = bar}
    widgets[#widgets + 1] = card.healyPrediction
    return card.healyPrediction
end

function ns.LayoutHealPrediction(card)
    local widget = card.healyPrediction
    if not widget or InCombatLockdown() then return end
    local health = card.healthBar
    widget.clip:ClearAllPoints()
    widget.clip:SetAllPoints(health)
    widget.bar:ClearAllPoints()
    widget.bar:SetPoint("BOTTOMLEFT", health:GetStatusBarTexture(), "BOTTOMRIGHT", 0, 0)
    widget.bar:SetSize(health:GetWidth(), 4)
end

function ns.RefreshHealPrediction(card)
    local widget = card.healyPrediction
    if not widget then return end
    if not Enabled() then widget.clip:Hide(); return end
    local unit = card.healyUnit
    if Secret(unit) or type(unit) ~= "string" then widget.clip:Hide(); return end
    local displayed = card.displayedUnit
    if Secret(displayed) or (displayed and displayed ~= unit) then widget.clip:Hide(); return end
    local now = GetTime()
    ReadRoster(now)
    if not InCombatLockdown() then
        LearnDescriptions(now)
        if now >= (scanned[unit] or 0) then ScanUnit(unit, now) end
    end
    local amount = Remaining(unit, now)
    if amount <= 0 or not UnitHealthMax then widget.clip:Hide(); return end
    local ok, maximum = pcall(UnitHealthMax, unit)
    if not ok then widget.clip:Hide(); return end
    -- The maximum may be secret: forward it to the native bar without Lua
    -- arithmetic. Anchoring to the native health fill plus engine clipping
    -- bounds the strip at full health, even during combat.
    if not Secret(maximum) and (not Number(maximum) or maximum <= 0) then widget.clip:Hide(); return end
    local rangeOK = pcall(widget.bar.SetMinMaxValues, widget.bar, 0, maximum)
    if not rangeOK then widget.clip:Hide(); return end
    widget.bar:SetValue(amount)
    widget.clip:Show()
end

function ns.ClearHealPredictions()
    running, pending, scanned = {}, {}, {}
    for _, widget in ipairs(widgets) do widget.clip:Hide() end
end

function ns.HandleHealPredictionEvent(event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        ns.ClearHealPredictions()
        owners, names, nextRosterRead = {}, {}, 0
    elseif event == "GROUP_ROSTER_UPDATE" then
        -- Running HoTs are keyed by GUID and survive slot reuse; only the
        -- unit and name mappings must be re-read before the next lookup.
        owners, names, scanned, nextRosterRead = {}, {}, {}, 0
    elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "SPELLS_CHANGED" then
        ns.ClearHealPredictions()
        learned, nextSpellRead = {}, 0
    elseif event == "SPELL_TEXT_UPDATE" then
        nextSpellRead = 0
    elseif event == "PLAYER_REGEN_ENABLED" then
        scanned, nextRosterRead = {}, 0
    elseif event == "UNIT_AURA" then
        local unit = ...
        if not Secret(unit) and type(unit) == "string" then scanned[unit] = nil end
    elseif event == "UNIT_SPELLCAST_SENT" and Enabled() then
        local unit, target, castGUID, spellID = ...
        if Secret(unit) or Secret(target) or Secret(castGUID) or Secret(spellID) then return end
        if unit ~= "player" or type(target) ~= "string" or type(castGUID) ~= "string"
            or not Number(spellID) or not families[spellID] then return end
        local now = GetTime()
        ReadRoster(now)
        LearnDescriptions(now)
        for guid, cast in pairs(pending) do
            if now - cast.sent > 10 then pending[guid] = nil end
        end
        local owner = names[target]
        if owner and learned[spellID] then
            pending[castGUID] = {owner = owner, spellID = spellID, sent = now}
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and Enabled() then
        local unit, castGUID, spellID = ...
        if Secret(unit) or Secret(castGUID) or Secret(spellID) then return end
        if unit ~= "player" or type(castGUID) ~= "string" or not Number(spellID) then return end
        local cast = pending[castGUID]
        pending[castGUID] = nil
        local info = learned[spellID]
        local now = GetTime()
        if cast and cast.spellID == spellID and info and now - cast.sent <= 10 then
            running[cast.owner] = running[cast.owner] or {}
            running[cast.owner][families[spellID]] = {amount = info.amount,
                interval = info.interval, total = info.total, duration = info.duration,
                expiration = now + info.duration}
        end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
        local unit, castGUID = ...
        if not Secret(unit) and not Secret(castGUID) and unit == "player" and type(castGUID) == "string" then
            pending[castGUID] = nil
        end
    end
end
