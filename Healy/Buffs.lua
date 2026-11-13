local _, ns = ...

local familyBySpell = {}
for key, family in pairs(ns.buffFamilies) do
    for _, spellID in ipairs(family.spellIDs) do
        familyBySpell[spellID] = key
    end
end

function ns.IsSecret(value)
    return issecretvalue and issecretvalue(value) or false
end

function ns.CanCheckBuffs()
    if InCombatLockdown() then return false end
    if not C_Secrets or not C_Secrets.ShouldAurasBeSecret
        or not C_Secrets.ShouldUnitAuraIndexBeSecret
        or not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then
        return false
    end
    local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
    return ok and not ns.IsSecret(secret) and secret == false
end

local function GetBuffKeys()
    local classSpells = ns.GetClassSpells()
    return classSpells and classSpells.buffKeys or {}
end

function ns.UpdateKnownBuffs()
    ns.knownBuffs = {}
    for _, key in ipairs(GetBuffKeys()) do
        local family = ns.buffFamilies[key]
        for _, spellID in ipairs(family.spellIDs) do
            local ok, known = false, nil
            if IsPlayerSpell then ok, known = pcall(IsPlayerSpell, spellID) end
            if ok and not ns.IsSecret(known) and known == true then
                ns.knownBuffs[key] = true
                break
            end
        end
    end
end

local function IsReadableFiniteNumber(value)
    return not ns.IsSecret(value) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end

local function UnitBooleanMatches(api, unit, expected)
    if type(api) ~= "function" then return false end
    local ok, value = pcall(api, unit)
    return ok and not ns.IsSecret(value) and value == expected
end

local function CanReadUnit(unit)
    return not ns.IsSecret(unit) and type(unit) == "string"
        and UnitBooleanMatches(UnitExists, unit, true)
        and UnitBooleanMatches(UnitIsVisible, unit, true)
        and UnitBooleanMatches(UnitIsConnected, unit, true)
        and UnitBooleanMatches(UnitIsDeadOrGhost, unit, false)
end

local function ReadExpiration(aura)
    local ok, duration, expiration = pcall(function()
        return aura.duration, aura.expirationTime
    end)
    if not ok or not IsReadableFiniteNumber(duration) or not IsReadableFiniteNumber(expiration) then
        return nil
    end
    -- Zero denotes a permanent aura. Invalid timing cannot establish expiry.
    if duration <= 0 or expiration <= 0 then return nil end
    return expiration
end

-- Each result is present, missing or unknown. Never infer absence from a
-- failed query, an invisible unit or a partially readable aura list.
-- The second result contains only known, finite expiration timestamps.
function ns.ReadBuffs(unit)
    local result = {}
    for _, key in ipairs(GetBuffKeys()) do result[key] = "unknown" end
    if next(result) == nil or not ns.CanCheckBuffs() or not CanReadUnit(unit) then
        return result, {}
    end

    local present = {}
    local expirations, uncertainExpiration = {}, {}
    for index = 1, 256 do
        local ok, secret = pcall(C_Secrets.ShouldUnitAuraIndexBeSecret, unit, index, "HELPFUL")
        if not ok or ns.IsSecret(secret) or secret ~= false then return result, {} end

        local readable, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, "HELPFUL")
        if not readable or ns.IsSecret(aura) then return result, {} end
        if aura == nil then
            for key in pairs(result) do
                result[key] = present[key] and "present" or "missing"
            end
            return result, expirations
        end
        if type(aura) ~= "table" or (canaccesstable and not canaccesstable(aura)) then
            return result, {}
        end
        local spellReadable, spellID = pcall(function() return aura.spellId end)
        if not spellReadable or not IsReadableFiniteNumber(spellID) then return result, {} end
        local family = familyBySpell[spellID]
        if family and result[family] then
            present[family] = true
            local expiration = ReadExpiration(aura)
            if not expiration then
                -- An unknown or permanent duplicate may outlast every timed one.
                uncertainExpiration[family] = true
                expirations[family] = nil
            elseif not uncertainExpiration[family] then
                expirations[family] = math.max(expirations[family] or expiration, expiration)
            end
        end
    end
    return result, {} -- Safety cap reached: the list may be incomplete.
end

local blessingFamilies = {
    might = "blessingMight",
    wisdom = "blessingWisdom",
    kings = "blessingKings",
}

local function GetWarningKeys(unit, settings)
    if ns.GetPlayerClass() ~= "PALADIN" then return GetBuffKeys() end
    local selection = settings.paladinBlessing
    if selection == nil then selection = "auto" end
    if ns.IsSecret(selection) or type(selection) ~= "string" then return {} end
    local key = blessingFamilies[selection]
    if selection == "auto" then
        if type(UnitPowerType) ~= "function" then return {} end
        local ok, powerType = pcall(UnitPowerType, unit)
        if not ok or not IsReadableFiniteNumber(powerType)
            or powerType < 0 or powerType % 1 ~= 0 then return {} end
        local mana = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
        key = powerType == mana and blessingFamilies.wisdom or blessingFamilies.might
        if not ns.knownBuffs[key] then key = blessingFamilies.kings end
    end
    if key and ns.knownBuffs[key] then return {key} end
    return {}
end

local function ShouldWarnForFamily(unit, key, settings)
    if not ns.knownBuffs[key] then return false end
    if key == "thorns" then
        if settings.thorns == "off" then return false end
        if settings.thorns == "all" then return true end
        if type(UnitGroupRolesAssigned) ~= "function" then return false end
        local ok, role = pcall(UnitGroupRolesAssigned, unit)
        return ok and not ns.IsSecret(role) and role == "TANK"
    end
    return true
end

function ns.GetBuffWarnings(unit, states, expirations, settings, now)
    local warnings = {}
    if settings.buffs == false or not ns.CanCheckBuffs() or not CanReadUnit(unit) then
        return warnings
    end
    local threshold = settings.expireWarningSeconds
    if not IsReadableFiniteNumber(threshold) then threshold = 60 end
    for _, key in ipairs(GetWarningKeys(unit, settings)) do
        if ShouldWarnForFamily(unit, key, settings) then
            if states[key] == "missing" then
                warnings[#warnings + 1] = {key = key, kind = "missing"}
            elseif states[key] == "present" and settings.expiring ~= false then
                local expiration = expirations and expirations[key]
                if IsReadableFiniteNumber(expiration) and IsReadableFiniteNumber(now) then
                    local remaining = expiration - now
                    if remaining > 0 and remaining <= threshold then
                        warnings[#warnings + 1] = {key = key, kind = "expiring", remaining = remaining}
                    end
                end
            end
        end
    end
    return warnings
end

function ns.GetMissingBuffs(unit, states, settings)
    local missing = {}
    if settings.buffs == false or not ns.CanCheckBuffs() or not CanReadUnit(unit) then
        return missing
    end
    for _, key in ipairs(GetWarningKeys(unit, settings)) do
        if states[key] == "missing" and ShouldWarnForFamily(unit, key, settings) then
            missing[#missing + 1] = key
        end
    end
    return missing
end
