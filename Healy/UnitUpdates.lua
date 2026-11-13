local _, ns = ...

-- CompactUnitFrame's Shared implementation still performs Lua arithmetic on
-- hidden health in UpdateHealPrediction, including when its option is off.
-- Its documented per-frame OnEvent/OnUpdate hooks let our cards keep the
-- native partial updates without ever entering that legacy full-refresh path.
-- Source: Blizzard_UnitFrame/Shared/CompactUnitFrame.lua, Forever branch.
local vehicleEvents = {
    UNIT_ENTERED_VEHICLE = true, UNIT_EXITED_VEHICLE = true,
    PLAYER_GAINS_VEHICLE_DATA = true, PLAYER_LOSES_VEHICLE_DATA = true,
}

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function Call(callback, card, ...)
    if callback then callback(card, ...) end
end

local function RefreshHealthColor(card)
    local connected = UnitIsConnected(card.unit)
    local red, green, blue = 0.5, 0.5, 0.5
    if Secret(connected) or connected ~= false then
        local _, class = UnitClass(card.unit)
        local color = not Secret(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if color then red, green, blue = color.r, color.g, color.b
        else red, green, blue = 0.2, 0.8, 0.35 end
    end
    card.healthBar:SetStatusBarColor(red, green, blue)
end

local function RefreshHealth(card)
    local unit = card.displayedUnit
    if not unit or not card.healthBar then return end
    -- Secret health values go straight into the native renderers. Do not read
    -- them back from the bar or pass them through Lua smoothing arithmetic.
    card.healthBar:SetMinMaxValues(0, UnitHealthMax(unit))
    card.healthBar:SetValue(UnitHealth(unit))
    Call(CompactUnitFrame_UpdateName, card)
    RefreshHealthColor(card)
end

local function RefreshIncoming(card)
    card.healPredictionDirty = false
    if ns.RefreshIncomingHeals then ns.RefreshIncomingHeals(card) end
end

local function RefreshVehicle(card)
    if InCombatLockdown() then
        card.healyVehiclePending = true
        return
    end
    -- This native helper changes the displayed token/attribute and unit event
    -- registrations, but does not call UpdateAll or UpdateHealPrediction.
    Call(CompactUnitFrame_UpdateInVehicle, card)
    if card.auraDisplay and ns.RefreshAuraDisplay then
        ns.RefreshAuraDisplay(card.auraDisplay)
    end
    card.healyVehiclePending = false
end

function ns.RefreshUnitCard(card)
    if not card.unit then return false end
    RefreshVehicle(card)
    RefreshHealth(card)
    Call(CompactUnitFrame_UpdateMaxPower, card)
    Call(CompactUnitFrame_UpdatePower, card)
    Call(CompactUnitFrame_UpdatePowerColor, card)
    -- healthText='none' below preserves native Dead/Offline labels while
    -- avoiding its legacy lost-health/percentage calculations.
    Call(CompactUnitFrame_UpdateStatusText, card)
    Call(CompactUnitFrame_UpdateRoleIcon, card)
    Call(CompactUnitFrame_UpdateReadyCheck, card)
    Call(CompactUnitFrame_UpdateCenterStatusIcon, card)
    RefreshIncoming(card)
    card.healthDirty, card.aurasDirty = false, false
    return true
end

local function OnUpdate(card, elapsed)
    Call(CompactUnitFrame_CheckReadyCheckDecay, card, elapsed)
    if card.aurasDirty then
        -- Healy's custom aura containers already subscribe to native updates.
        -- The template's private host is disabled on these standalone cards.
        card.aurasDirty = false
    end
    if card.healthDirty then
        card.healthDirty = false
        RefreshHealth(card)
    end
    if card.healPredictionDirty then RefreshIncoming(card) end
end

local function OnEvent(card, event, ...)
    local unit = ...
    if Secret(unit) then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if card.healyVehiclePending then ns.RefreshUnitCard(card) end
        return
    end
    if card.updateAllEvent and event == card.updateAllEvent then
        if not card.updateAllFilter or card.updateAllFilter(card, event, ...) then
            ns.RefreshUnitCard(card)
            return
        end
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "VARIABLES_LOADED"
        or (event == "CVAR_UPDATE" and unit == "nameplateShowCastBars") then
        ns.RefreshUnitCard(card)
        return
    end
    local matches = unit == card.unit or unit == card.displayedUnit
    if (event == "UNIT_PET" and matches)
        or (vehicleEvents[event] and (matches or unit == "player")) then
        ns.RefreshUnitCard(card)
        return
    end
    -- These fixed party/raid cards never display world loot objects. Avoid the
    -- standard handler's unconditional loot-object UpdateAll branch as well.
    if card.isLootObject then
        card.isLootObject = false
        ns.RefreshUnitCard(card)
        return
    end
    if event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then
        -- The template's temporary-max-health-loss bar is a nameplate feature;
        -- its arithmetic is unnecessary for Healy's group cards.
        return
    end
    if (event == "UNIT_NAME_UPDATE" or event == "UNIT_CONNECTION") and matches then
        ns.RefreshUnitCard(card)
        return
    end
    if event == "GROUP_JOINED" or event == "GROUP_LEFT" then
        ns.RefreshUnitCard(card)
        return
    end
    if event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" then
        -- The legacy helpers compare restricted threat values and color by
        -- them. Healy keeps its safely selected class color instead.
        return
    end
    if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_SOFT_FRIEND_CHANGED"
        or event == "PLAYER_SOFT_ENEMY_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        -- Legacy selection/border coloring branches on UnitIsUnit results.
        -- The unit name update itself does not need these comparisons with
        -- Healy's standard name options.
        Call(CompactUnitFrame_UpdateName, card)
        return
    end
    -- Safe partial native updates retain names, roles, ready checks, power,
    -- status and dirty flags. Every native full-refresh branch was intercepted.
    CompactUnitFrame_OnEvent(card, event, ...)
end

function ns.InstallUnitUpdates(card)
    if InCombatLockdown() then return false end
    local options = {}
    for key, value in pairs(card.optionTable or {}) do options[key] = value end
    options.healthText, options.pvpHealthText, options.smoothHealthUpdates = "none", "none", false
    options.fadeOutOfRange = false
    card.optionTable = options
    if card.healyUnitUpdatesInstalled then return true end
    card.OnUpdate, card.OnEvent = OnUpdate, OnEvent
    card:SetScript("OnUpdate", OnUpdate)
    card:SetScript("OnEvent", OnEvent)
    card:RegisterEvent("PLAYER_REGEN_ENABLED")
    card.healyUnitUpdatesInstalled = true
    return true
end

function ns.BindUnitCard(card, unit)
    if InCombatLockdown() or Secret(unit) or type(unit) ~= "string" or unit == "" then return false end
    if not ns.InstallUnitUpdates(card) then return false end
    -- The essential binding/secure-click initialization from native SetUnit,
    -- with its unconditional legacy UpdateAll replaced by RefreshUnitCard.
    card.unit, card.displayedUnit, card.healyUnit = unit, unit, unit
    card.inVehicle, card.hasValidVehicleDisplay, card.isLootObject = false, false, false
    card.readyCheckStatus, card.readyCheckDecay, card.isTanking = nil, nil, nil
    card.aurasDirty, card.healthDirty, card.healPredictionDirty = nil, nil, nil
    card.needsUpdate = nil
    card.healthBar.healthBackground = nil
    card:SetAttribute("unit", unit)
    CompactUnitFrame_RegisterEvents(card)
    if card.CastBarsContainer then
        -- These are healing cards, not nameplates. Keep an optional inherited
        -- nameplate castbar disabled rather than entering its unit renderer.
        card.CastBarsContainer.castBar:SetAndUpdateShowCastbar(false)
        card.CastBarsContainer.castBar:SetUnit(nil, nil, nil)
    end
    SecureUnitButton_OnLoad(card, unit, CompactUnitFrame_OpenMenu)
    ns.RefreshUnitCard(card)
    return true
end
