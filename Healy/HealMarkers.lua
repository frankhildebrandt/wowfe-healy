local _, ns = ...

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function Hide(widget)
    for _, marker in ipairs(widget.markers) do marker.bar:Hide() end
end

local function UnitState(query, unit, expected)
    if not query then return false end
    local ok, value = pcall(query, unit)
    return ok and not Secret(value) and value == expected
end

local function CreateMarker(widget)
    local bar = CreateFrame("StatusBar", nil, widget.clip)
    bar:EnableMouse(false)
    bar:SetAllPoints(widget.clip)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(1, 1, 1, 0)
    bar:SetReverseFill(true)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local fill = bar:GetStatusBarTexture()
    local tick = bar:CreateTexture(nil, "OVERLAY")
    tick:SetColorTexture(1, 0.85, 0.3, 0.95)
    tick:SetWidth(1)
    tick:SetPoint("TOP", fill, "TOPLEFT")
    tick:SetPoint("BOTTOM", fill, "BOTTOMLEFT")
    local icon = bar:CreateTexture(nil, "OVERLAY", nil, 1)
    icon:SetSize(8, 8)
    icon:SetPoint("TOP", fill, "TOPLEFT", 0, -1)
    local marker = {bar = bar, icon = icon}
    widget.markers[#widget.markers + 1] = marker
    bar:Hide()
    return marker
end

local function Prepare(widget)
    if InCombatLockdown() then return end
    for index = #widget.markers + 1, #ns.toolbarHeals do CreateMarker(widget) end
end

function ns.CreateHealMarkers(card)
    if card.healyHealMarkers or InCombatLockdown() then return end
    local clip = CreateFrame("Frame", nil, card.healthBar)
    clip:EnableMouse(false)
    clip:SetAllPoints(card.healthBar)
    clip:SetClipsChildren(true)
    card.healyHealMarkers = {clip = clip, markers = {}}
    Prepare(card.healyHealMarkers)
end

-- Hidden raid cards need their pool before a roster switch during combat.
function ns.PrepareHealMarkers()
    if InCombatLockdown() then return end
    for _, card in ipairs(ns.cards or {}) do
        if card.healyHealMarkers then Prepare(card.healyHealMarkers) end
    end
end

-- Reverse native fills position thresholds at maximum minus average healing.
-- Secret maximum health goes only to the native setter, never Lua arithmetic.
function ns.RefreshHealMarkers(card)
    local widget = card.healyHealMarkers
    if not widget then return end
    Prepare(widget)
    Hide(widget)
    if not ns.active or not ns.db or ns.db.healMarkers == false then return end
    local unit, displayed = card.healyUnit, card.displayedUnit
    if Secret(unit) or type(unit) ~= "string" or Secret(displayed)
        or (displayed and displayed ~= unit) then return end
    if not UnitState(UnitIsDeadOrGhost, unit, false)
        or not UnitState(UnitIsConnected, unit, true) then return end
    if not UnitHealthMax then return end
    local ok, maximum = pcall(UnitHealthMax, unit)
    if not ok or (not Secret(maximum) and (type(maximum) ~= "number"
        or maximum ~= maximum or maximum <= 0 or maximum == math.huge)) then return end
    for index, spell in ipairs(ns.toolbarHeals) do
        local marker = widget.markers[index]
        local average = ns.GetAverageHeal(spell.spellID)
        if marker and average then
            local rangeOK = pcall(marker.bar.SetMinMaxValues, marker.bar, 0, maximum)
            if rangeOK then
                marker.bar:SetValue(average)
                marker.icon:SetTexture(spell.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                marker.bar:Show()
            end
        end
    end
end
