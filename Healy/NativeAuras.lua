local _, ns = ...
local ICON_SIZE, SPACING = 16, 18
local HEALTH_ICON_SIZE, HEALTH_SPACING = 14, 16
local displays, curveCache = {}, {}

local function FiniteNumber(value)
    return not ns.IsSecret(value) and type(value) == "number"
        and value == value and value > -math.huge and value < math.huge
end

local function UpdatePending()
    ns.auraConfigPending = false
    for _, display in ipairs(displays) do
        display.pending = display.pendingUnit or display.pendingLayout or display.pendingSettings or false
        if display.pending then ns.auraConfigPending = true end
    end
end

local function CanConfigure()
    if InCombatLockdown() or not C_Secrets or not C_Secrets.ShouldAurasBeSecret then return false end
    local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
    return ok and not ns.IsSecret(secret) and secret == false
end

function ns.NativeAurasAvailable()
    return CreateFrame and CreateColor and C_CurveUtil and C_CurveUtil.CreateColorCurve
        and C_Secrets and C_Secrets.ShouldAurasBeSecret and Enum and Enum.LuaCurveType
        and Enum.DurationTextBindingProperty and AnchorUtil and AnchorUtil.FlowDirection
        and AuraContainerSortMethod and AuraContainerSortDirection and true or false
end

function ns.CanConfigureNativeAuras()
    return ns.NativeAurasAvailable() and CanConfigure()
end

local function CurrentOptions()
    local threshold = ns.db.expireWarningSeconds
    if not FiniteNumber(threshold) or threshold <= 0 then threshold = 60 end
    return ns.db.buffs ~= false, ns.db.expiring ~= false, threshold
end

local function WarningCurve(enabled, threshold)
    local key = enabled and tostring(threshold) or "disabled"
    if not curveCache[key] then
        local curve = C_CurveUtil.CreateColorCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        local white = CreateColor(1, 1, 1, 1)
        if enabled then
            curve:AddPoint(0, CreateColor(1, 0.95, 0.25, 1))
            curve:AddPoint(threshold + 0.001, white)
        else
            curve:AddPoint(0, white)
            curve:AddPoint(1, white)
        end
        curveCache[key] = curve
    end
    return curveCache[key]
end

local function CountdownOptions(display)
    return {textColor = {curve = display.curve, property = Enum.DurationTextBindingProperty.RemainingDuration}}
end

local function Font(parent, point, relative, relativePoint, x, y, justify, width)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint(point, relative, relativePoint, x, y)
    text:SetWidth(width or ICON_SIZE)
    text:SetWordWrap(false)
    text:SetJustifyH(justify)
    text:SetShadowOffset(1, -1)
    if STANDARD_TEXT_FONT then text:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE") end
    return text
end

local function InitializeAura(display, button, debuff, size)
    -- This callback initializes a newly allocated native button, never an aura
    -- record. Blizzard owns all subsequent visibility, icons and timer updates.
    size = size or ICON_SIZE
    button:SetSize(size, size)
    button:EnableMouse(false)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(button)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetIcon(icon)

    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    cooldown:SetAllPoints(button)
    cooldown:EnableMouse(false)
    cooldown:SetDrawEdge(false)
    cooldown:SetHideCountdownNumbers(true)
    cooldown:SetReverse(true)
    button:SetDurationCooldown(cooldown)

    -- Put our registered native text regions above the cooldown swipe. These
    -- remain descendants of the aura button, as required by the inbound API.
    local textLayer = CreateFrame("Frame", nil, button)
    textLayer:SetAllPoints(button)
    textLayer:EnableMouse(false)
    textLayer:SetFrameLevel(cooldown:GetFrameLevel() + 1)
    local duration = Font(textLayer, "BOTTOM", button, "BOTTOM", 0, 0, "CENTER", size)
    local count = Font(textLayer, "TOPRIGHT", button, "TOPRIGHT", 0, 0, "RIGHT", size)
    button:SetDurationText(duration, CountdownOptions(display))
    button:SetApplicationCount(count)
    if debuff then
        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints(button)
        button:AddDispelTypeTexture(border)
    end
    -- Retain only objects we initialized, to rebind public style options outside
    -- restrictions. Never enumerate native children or inspect their data.
    display.widgets[#display.widgets + 1] = {button = button, duration = duration}
end

local function DisplayedUnit(card, fallback)
    local unit = card.displayedUnit
    if ns.IsSecret(unit) then return nil end
    if unit == nil then unit = fallback end
    if ns.IsSecret(unit) or type(unit) ~= "string" or unit == "" then return nil end
    return unit
end

local function CreateContainer(display, unit)
    local card = display.card
    local container = CreateFrame("AuraContainer", nil, display.root, "CustomAuraContainerTemplate")
    container:EnableMouse(false)
    -- Prediction fills and heal markers sit two levels above the health bar.
    -- Reserve the next level for auras before native buttons are allocated,
    -- so icons and countdowns remain above those overlays during combat.
    container:SetFrameLevel(card.healthBar:GetFrameLevel() + 3)
    container:SetUnit(unit)
    return container
end

local function CreateWarnings(display)
    display.warningSlots = {}
    for index = 1, display.warningCapacity do
        local icon = display.card:CreateTexture(nil, "OVERLAY")
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icon:SetPoint("BOTTOMRIGHT", display.card, "BOTTOMRIGHT", -6 - (display.warningCapacity - index) * SPACING, 3)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetVertexColor(1, 0.7, 0.45)
        local text = Font(display.card, "CENTER", icon, "CENTER", 0, 0, "CENTER")
        text:SetText("!")
        text:SetTextColor(1, 0.7, 0.45)
        icon:Hide()
        text:Hide()
        display.warningSlots[index] = {icon = icon, text = text}
    end
    display.warningCount = 0
end

function ns.ClearAuraWarnings(display)
    if not display then return end
    for _, slot in ipairs(display.warningSlots) do
        slot.icon:Hide()
        slot.text:Hide()
    end
    display.warningCount = 0
end

local function RefreshWarnings(display)
    ns.ClearAuraWarnings(display)
    if InCombatLockdown() or not ns.active or ns.db.buffs == false or not ns.CanCheckBuffs() then return end
    local states, expirations = ns.ReadBuffs(display.unit)
    local warnings = ns.GetBuffWarnings(display.unit, states, expirations, ns.db, GetTime())
    for _, warning in ipairs(warnings) do
        local family = ns.buffFamilies[warning.key]
        if warning.kind == "missing" and family and display.warningCount < display.warningCapacity then
            display.warningCount = display.warningCount + 1
            local slot = display.warningSlots[display.warningCount]
            slot.icon:SetTexture(family.icon)
            slot.icon:Show()
            slot.text:Show()
        end
    end
end

local function ApplySettings(display, buffs, expiring, threshold)
    display.curve = WarningCurve(expiring, threshold)
    for _, widget in ipairs(display.widgets) do
        widget.button:SetDurationText(widget.duration, CountdownOptions(display))
    end
    display.buffs:SetEnabled(buffs)
    display.hots:SetEnabled(buffs)
    display.debuffs:SetEnabled(true)
    display.appliedBuffs, display.appliedExpiring, display.appliedThreshold = buffs, expiring, threshold
    display.pendingSettings = false
end

function ns.CreateAuraDisplay(card, unit)
    if not ns.CanConfigureNativeAuras() then
        ns.auraConfigPending, ns.sizePending = true, true
        return nil
    end
    if ns.IsSecret(unit) or type(unit) ~= "string" or not card or not card.healthBar then return nil end
    unit = DisplayedUnit(card, unit)
    if not unit then return nil end
    local profile = ns.GetClassSpells()
    if not profile then return nil end
    local buffs, expiring, threshold = CurrentOptions()
    local display = {card = card, unit = unit, widgets = {}, hotSlots = {},
        warningCapacity = ns.GetPlayerClass() == "PALADIN" and 1 or #profile.buffKeys,
        curve = WarningCurve(expiring, threshold)}
    -- This addon-owned ancestor can hide stale native auras while a changed
    -- displayed unit waits for access to the native containers again.
    display.root = CreateFrame("Frame", nil, card)
    display.root:SetAllPoints(card)
    display.root:EnableMouse(false)
    display.warningSpace = display.warningCapacity > 0 and display.warningCapacity * SPACING + 2 or 0
    display.buffs = CreateContainer(display, unit)
    display.buffs:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    display.buffs:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
    display.buffs:AddAuraGroup("activeBuffs", "HELPFUL", {
        maxFrameCount = 1,
        sortMethod = AuraContainerSortMethod.Default,
        sortDirection = AuraContainerSortDirection.Normal,
        layout = {elementWidth = ICON_SIZE, elementHeight = ICON_SIZE, elementSpacing = SPACING - ICON_SIZE},
        initializeFrame = function(button) InitializeAura(display, button, false) end,
    })
    display.hots = CreateContainer(display, unit)
    for _, hot in ipairs(profile.indicators) do
        local spellIDs = {}
        for _, spellID in ipairs(hot.ids) do spellIDs[spellID] = true end
        display.hotSlots[#display.hotSlots + 1] = display.hots:AddAuraSlot(hot.key, "HELPFUL|PLAYER", {
            candidateFilters = {includeSpellIDs = spellIDs},
            sortMethod = AuraContainerSortMethod.Expiration,
            sortDirection = AuraContainerSortDirection.Normal,
            initializeFrame = function(button) InitializeAura(display, button, false, HEALTH_ICON_SIZE) end,
        })
    end
    display.debuffs = CreateContainer(display, unit)
    display.debuffs:SetFlowLayoutAnchorPoint("TOPRIGHT")
    display.debuffs:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Down)
    display.debuffs:AddAuraGroup("activeDebuffs", "HARMFUL", {
        maxFrameCount = 2,
        sortMethod = AuraContainerSortMethod.UnitFrameDebuff,
        sortDirection = AuraContainerSortDirection.Normal,
        layout = {elementWidth = HEALTH_ICON_SIZE, elementHeight = HEALTH_ICON_SIZE,
            elementSpacing = HEALTH_SPACING - HEALTH_ICON_SIZE},
        initializeFrame = function(button) InitializeAura(display, button, true, HEALTH_ICON_SIZE) end,
    })
    CreateWarnings(display)
    displays[#displays + 1] = display
    ApplySettings(display, buffs, expiring, threshold)
    display.pendingLayout = true
    UpdatePending()
    return display
end

function ns.LayoutAuraDisplay(display, width, height)
    if not display or not FiniteNumber(width) or not FiniteNumber(height) then return false end
    display.width, display.height = width, height
    if not CanConfigure() then
        display.pendingLayout, ns.sizePending = true, true
        UpdatePending()
        return false
    end
    local availableWidth = math.max(ICON_SIZE, width - 12 - display.warningSpace)
    local capacity = math.max(1, math.floor((availableWidth + SPACING - ICON_SIZE) / SPACING))
    display.buffs:ClearAllPoints()
    display.buffs:SetPoint("BOTTOMLEFT", display.card, "BOTTOMLEFT", 6, 3)
    display.buffs:SetFlowLayoutMaximumLineSize(availableWidth)
    display.buffs:SetAuraGroupMaxFrameCount("activeBuffs", capacity)
    display.hots:ClearAllPoints()
    display.hots:SetAllPoints(display.card.healthBar)
    for index, button in ipairs(display.hotSlots) do
        button:ClearAllPoints()
        button:SetPoint("LEFT", display.card.healthBar, "LEFT", 2 + (index - 1) * HEALTH_SPACING, 0)
    end
    display.debuffs:ClearAllPoints()
    display.debuffs:SetPoint("TOPRIGHT", display.card.healthBar, "TOPRIGHT", -2, 0)
    display.debuffs:SetFlowLayoutMaximumLineSize(2 * HEALTH_SPACING)
    display.capacity = capacity
    display.pendingLayout = false
    UpdatePending()
    return true
end

function ns.RefreshAuraDisplay(display)
    if not display then return false end
    ns.ClearAuraWarnings(display)
    local unit = DisplayedUnit(display.card, display.unit)
    if not unit then
        display.root:Hide()
        display.pendingUnit = true
        UpdatePending()
        return false
    end
    local unitChanged = unit ~= display.unit
    display.pendingUnit = unitChanged
    if unitChanged then display.root:Hide() else display.root:Show() end
    local buffs, expiring, threshold = CurrentOptions()
    local changed = display.appliedBuffs ~= buffs or display.appliedExpiring ~= expiring
        or display.appliedThreshold ~= threshold
    if unitChanged or changed or display.pendingSettings or display.pendingLayout then
        if not CanConfigure() then
            display.pendingSettings = changed or display.pendingSettings
            UpdatePending()
            return false
        end
        if unitChanged then
            display.buffs:SetUnit(unit)
            display.hots:SetUnit(unit)
            display.debuffs:SetUnit(unit)
            display.unit, display.pendingUnit = unit, false
        end
        if changed or display.pendingSettings then ApplySettings(display, buffs, expiring, threshold) end
        if display.pendingLayout and display.width then
            ns.LayoutAuraDisplay(display, display.width, display.height)
        end
    end
    display.root:Show()
    RefreshWarnings(display)
    UpdatePending()
    return true
end
