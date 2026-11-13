local _, ns = ...

-- Forever's legacy CompactUnitFrame prediction routine performs Lua math on
-- secret health values. These fills use the native calculator and status bars
-- instead: only the engine interprets amounts, ratios, clamping and geometry.
-- API contracts: Gethe/wow-ui-source, forever branch,
-- Blizzard_APIDocumentationGenerated/UnitHealPredictionCalculator{API,Shared}Documentation.lua
-- and SimpleStatusBarAPIDocumentation.lua (SetValue/SetMinMaxValues allow secrets).
local legacyRegions = {
    "myHealPrediction", "otherHealPrediction", "totalAbsorb", "totalAbsorbOverlay",
    "overAbsorbGlow", "myHealAbsorb", "myHealAbsorbOverlay", "myHealAbsorbLeftShadow",
    "myHealAbsorbRightShadow", "overHealAbsorbGlow", "TotalAbsorbLeftShadow",
}

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

local function NewBar(parent, r, g, b, alpha, reverse)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:EnableMouse(false)
    bar:SetFrameLevel(parent:GetFrameLevel())
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:GetStatusBarTexture():SetDrawLayer("BORDER", 5)
    bar:SetStatusBarColor(r, g, b, alpha)
    bar:SetReverseFill(reverse == true)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    return bar
end

local function Configure(calculator)
    calculator:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
    calculator:SetIncomingHealOverflowPercent(1)
    calculator:SetHealAbsorbMode(Enum.UnitHealAbsorbMode.ReducedByIncomingHeals)
    calculator:SetHealAbsorbClampMode(Enum.UnitHealAbsorbClampMode.CurrentHealth)
    calculator:SetDamageAbsorbClampMode(Enum.UnitDamageAbsorbClampMode.MissingHealth)
end

function ns.CreateIncomingHeals(card)
    if card.healyIncomingHeals then return card.healyIncomingHeals end
    if InCombatLockdown() or not card.healthBar or not CreateFrame
        or not CreateUnitHealPredictionCalculator or not UnitGetDetailedHealPrediction
        or not Enum or not Enum.UnitIncomingHealClampMode or not Enum.UnitHealAbsorbMode
        or not Enum.UnitHealAbsorbClampMode or not Enum.UnitDamageAbsorbClampMode then return nil end
    local ok, calculator = pcall(CreateUnitHealPredictionCalculator)
    if not ok or not calculator or not pcall(Configure, calculator) then return nil end

    local clip = CreateFrame("Frame", nil, card.healthBar)
    clip:EnableMouse(false)
    -- Match the template's parent level so BORDER fills remain below the
    -- card's ARTWORK status text and OVERLAY health label.
    clip:SetFrameLevel(card:GetFrameLevel())
    clip:SetClipsChildren(true)
    local widget = {calculator = calculator, clip = clip}
    widget.mine = NewBar(clip, 0.2, 1, 0.35, 0.8)
    widget.others = NewBar(clip, 0.1, 0.75, 0.25, 0.7)
    widget.absorb = NewBar(clip, 0.25, 0.65, 1, 0.75)
    widget.healAbsorb = NewBar(clip, 0.7, 0.15, 0.25, 0.8, true)
    card.healyIncomingHeals = widget
    for _, key in ipairs(legacyRegions) do
        if card[key] then card[key]:Hide() end
    end
    clip:Hide()
    return widget
end

local function Place(bar, previousFill, width, height, reverse)
    bar:ClearAllPoints()
    if reverse then
        bar:SetPoint("TOPRIGHT", previousFill, "TOPRIGHT", 0, 0)
    else
        bar:SetPoint("TOPLEFT", previousFill, "TOPRIGHT", 0, 0)
    end
    bar:SetSize(width, height)
end

function ns.LayoutIncomingHeals(card)
    local widget = card.healyIncomingHeals
    if not widget or InCombatLockdown() then return end
    local health = card.healthBar
    local width, height = health:GetWidth(), health:GetHeight()
    local healthFill = health:GetStatusBarTexture()
    widget.clip:ClearAllPoints()
    widget.clip:SetAllPoints(health)
    -- Each bar keeps the full static health-bar size. Its native fill supplies
    -- the next anchor; no fill width or position is ever read back into Lua.
    Place(widget.mine, healthFill, width, height)
    Place(widget.others, widget.mine:GetStatusBarTexture(), width, height)
    Place(widget.absorb, widget.others:GetStatusBarTexture(), width, height)
    Place(widget.healAbsorb, healthFill, width, height, true)
end

local function Update(widget, unit)
    local calculator = widget.calculator
    UnitGetDetailedHealPrediction(unit, "player", calculator)
    local maximum = calculator:GetMaximumHealth()
    local _, mine, others = calculator:GetIncomingHeals()
    local absorb = calculator:GetDamageAbsorbs()
    local healAbsorb = calculator:GetHealAbsorbs()
    -- Amounts (including zero), maximum and clamp flags can all be secret.
    -- Never branch on them, default them with `or`, or do arithmetic here.
    widget.mine:SetMinMaxValues(0, maximum)
    widget.others:SetMinMaxValues(0, maximum)
    widget.absorb:SetMinMaxValues(0, maximum)
    widget.healAbsorb:SetMinMaxValues(0, maximum)
    widget.mine:SetValue(mine)
    widget.others:SetValue(others)
    widget.absorb:SetValue(absorb)
    widget.healAbsorb:SetValue(healAbsorb)
end

function ns.RefreshIncomingHeals(card)
    local widget = card.healyIncomingHeals
    if not widget then return end
    if not ns.active or not UnitGetDetailedHealPrediction then widget.clip:Hide(); return end
    local unit = card.displayedUnit
    if Secret(unit) then widget.clip:Hide(); return end
    if unit == nil then unit = card.healyUnit end
    if Secret(unit) or type(unit) ~= "string" or unit == "" then widget.clip:Hide(); return end
    -- API failures must clear the previous unit's display instead of leaving
    -- stale predictions. This does not inspect or expose the returned values.
    if not pcall(Update, widget, unit) then widget.clip:Hide(); return end
    widget.clip:Show()
end
