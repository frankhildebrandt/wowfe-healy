local _, ns = ...
local cards, roots = {}, {}
local created, editHooksInstalled = false, false
local lastActive
ns.cards = cards

local function CopyOptions()
    local options = {}
    for key, value in pairs(DefaultCompactUnitFrameOptions) do options[key] = value end
    options.displayName, options.displayStatusText, options.healthText = true, true, "none"
    options.pvpHealthText, options.smoothHealthUpdates, options.fadeOutOfRange = "none", false, false
    options.useClassColors, options.displayHealPrediction = true, false
    options.displayBuffs, options.displayDebuffs, options.displayDispelDebuffs = true, true, false
    options.displayOnlyDispellableDebuffs, options.displayLargerRoleSpecificDebuffs = false, false
    options.raidFramesCenterBigDefensive = false
    options.raidFramesDispelIndicatorType = Enum.RaidDispelDisplayType.Disabled
    return options
end

local function Place(region, relative, point, relativePoint, x, y, width, height)
    region:ClearAllPoints()
    region:SetPoint(point, relative, relativePoint, x, y)
    if width then region:SetSize(width, height) end
end

local function CreateRoot(mode)
    local root = CreateFrame("Frame", "Healy" .. mode .. "Frames", UIParent)
    root.memberUnitFrames = {}
    root:SetMovable(true)
    root:SetClampedToScreen(true)
    local position = ns.db[mode .. "Position"]
    local anchors = {TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true,
        RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true}
    if type(position) == "table" and anchors[position.point] and anchors[position.relativePoint]
        and type(position.x) == "number" and type(position.y) == "number"
        and math.abs(position.x) < 100000 and math.abs(position.y) < 100000 then
        root:SetPoint(position.point, UIParent, position.relativePoint, position.x, position.y)
    else
        root:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 30, -220)
    end
    local handle = CreateFrame("Button", nil, root)
    handle:SetPoint("TOPLEFT", root, "TOPLEFT", 0, 0)
    handle:SetPoint("TOPRIGHT", root, "TOPRIGHT", 0, 0)
    handle:SetHeight(18)
    handle:RegisterForDrag("LeftButton")
    local label = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetPoint("LEFT", handle, "LEFT", 4, 0)
    label:SetPoint("RIGHT", handle, "RIGHT", -4, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetText("Healy · " .. (mode == "party" and "Gruppe" or "Raid"))
    handle:SetScript("OnDragStart", function()
        if not InCombatLockdown() then root:StartMoving() end
    end)
    handle:SetScript("OnDragStop", function()
        if InCombatLockdown() then return end
        root:StopMovingOrSizing()
        local point, _, relativePoint, x, y = root:GetPoint(1)
        ns.db[mode .. "Position"] = {point = point, relativePoint = relativePoint, x = x, y = y}
    end)
    roots[mode] = root
    root:Hide()
    return root
end

local function CreateCard(root, mode, index, unit)
    local card = CreateFrame("Button", "Healy" .. mode .. "Member" .. index, root,
        "CompactRaidGroupUnitFrameTemplate")
    ns.InstallUnitUpdates(card)
    card.groupType = mode == "party" and CompactRaidGroupTypeEnum.Party or CompactRaidGroupTypeEnum.Raid
    -- Native custom containers own auras; suppress the template's private host.
    card.UpdatePrivateAuras = function() end
    DefaultCompactUnitFrameSetup(card)
    card.updateAllSetupFunc, card.updateAllSetupFuncArg = nil, nil
    CompactUnitFrame_SetOptionTable(card, CopyOptions())
    card.background:SetColorTexture(0.035, 0.055, 0.065, 0.96)
    card.healthLabel = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.healthLabel:SetShadowOffset(1, -1)
    card.healthLabel:SetWordWrap(false)
    card.healthLabel:SetJustifyH("CENTER")
    card.healyUnit = unit
    ns.BindUnitCard(card, unit)
    card.auraDisplay = ns.CreateAuraDisplay(card, unit)
    ns.CreateIncomingHeals(card)
    ns.CreateHealPrediction(card)
    ns.CreateHealMarkers(card)
    RegisterUnitWatch(card)
    cards[#cards + 1] = card
    return card
end

local function EnsureCards()
    if created then return true end
    if not (DefaultCompactUnitFrameSetup and DefaultCompactUnitFrameOptions
        and CompactUnitFrame_SetOptionTable and ns.InstallUnitUpdates and ns.BindUnitCard
        and CompactRaidGroupTypeEnum and RegisterUnitWatch and RegisterStateDriver
        and ns.CreateAuraDisplay and ns.CanConfigureNativeAuras and ns.CanConfigureNativeAuras()
        and ns.CreateIncomingHeals and ns.CreateHealPrediction and ns.CreateHealMarkers) then
        ns.discoveryPending = true
        return false
    end
    local party, raid = CreateRoot("party"), CreateRoot("raid")
    CreateCard(party, "party", 1, "player")
    for index = 1, 4 do CreateCard(party, "party", index + 1, "party" .. index) end
    for index = 1, 40 do CreateCard(raid, "raid", index, "raid" .. index) end
    created = true
    ns.discoveryPending = false
    return true
end

local function LayoutCard(card, width, height)
    card:SetSize(width, height)
    Place(card.name, card, "TOPLEFT", "TOPLEFT", 6, -4, width - 50, 14)
    card.name:SetWordWrap(false)
    card.name:SetFontObject(GameFontHighlightSmall)
    Place(card.roleIcon, card, "TOPRIGHT", "TOPRIGHT", -6, -5, 12, 12)
    Place(card.readyCheckIcon, card, "TOPRIGHT", "TOPRIGHT", -22, -5, 12, 12)
    Place(card.healthBar, card, "TOPLEFT", "TOPLEFT", 6, -22, width - 12, height - 46)
    Place(card.powerBar, card, "TOPLEFT", "TOPLEFT", 6, -(height - 23), width - 12, 3)
    card.powerBar:Show()
    Place(card.statusText, card.healthBar, "CENTER", "CENTER", 0, 0, width - 20, height - 46)
    card.statusText:SetFontObject(GameFontHighlightSmall)
    card.statusText:SetWordWrap(false)
    Place(card.healthLabel, card.healthBar, "CENTER", "CENTER", 0, 0, width - 20, height - 46)
    Place(card.centerStatusIcon, card.healthBar, "CENTER", "CENTER", 0, 0, 16, 16)
    ns.LayoutAuraDisplay(card.auraDisplay, width, height)
    ns.LayoutIncomingHeals(card)
    ns.LayoutHealPrediction(card)
end

function ns.RefreshNativeVisibility()
    return ns.SetNativeFramesHidden(lastActive == true and created)
end

function ns.ApplyFrameSize()
    if InCombatLockdown() then ns.sizePending = true; return false end
    if not editHooksInstalled and EventRegistry then
        EventRegistry:RegisterCallback("EditMode.Enter", function() ns.ApplyFrameSize() end, ns)
        EventRegistry:RegisterCallback("EditMode.Exit", function() ns.ApplyFrameSize() end, ns)
        editHooksInstalled = true
    end
    local editing = EditModeManagerFrame and EditModeManagerFrame:IsEditModeActive()
    local enabled = ns.active and not editing
    if enabled and not EnsureCards() then ns.sizePending = true; return false end
    ns.discoveryPending = false
    if created then
        local width, height = ns.db.groupWidth, ns.db.groupHeight
        local columns = math.max(1, math.min(8, math.floor((UIParent:GetWidth() - 60) / (width + 6))))
        roots.party:SetSize(width, 20 + 5 * (height + 4) - 4)
        roots.raid:SetSize(columns * (width + 6) - 6, 20 + math.ceil(40 / columns) * (height + 4) - 4)
        for index, card in ipairs(cards) do
            LayoutCard(card, width, height)
            if index <= 5 then
                Place(card, roots.party, "TOPLEFT", "TOPLEFT", 0, -20 - (index - 1) * (height + 4))
            else
                local slot = index - 6
                Place(card, roots.raid, "TOPLEFT", "TOPLEFT", (slot % columns) * (width + 6),
                    -20 - math.floor(slot / columns) * (height + 4))
            end
        end
        if lastActive ~= enabled then
            RegisterStateDriver(roots.party, "visibility", enabled and "[group:raid] hide; show" or "hide")
            RegisterStateDriver(roots.raid, "visibility", enabled and "[group:raid] show; hide" or "hide")
            lastActive = enabled
        end
    else
        lastActive = false
    end
    ns.RefreshNativeVisibility()
    ns.sizePending = false
    return true
end

function ns.DiscoverFrames()
    return ns.ApplyFrameSize()
end

function ns.ClearBuffs()
    for _, card in ipairs(cards) do ns.ClearAuraWarnings(card.auraDisplay) end
end

function ns.RefreshAuraSettings()
    for _, card in ipairs(cards) do ns.RefreshAuraDisplay(card.auraDisplay) end
end

function ns.RefreshFrames(refreshBuffs)
    if not created then return end
    for _, card in ipairs(cards) do
        if card:IsVisible() then
            if ns.db.health and not card.statusText:IsShown() then
                card.healthLabel:SetFormattedText("%.0f%%", UnitHealthPercent(card.displayedUnit,
                    true, CurveConstants.ScaleTo100))
                card.healthLabel:Show()
            else
                card.healthLabel:Hide()
            end
            ns.RefreshIncomingHeals(card)
            ns.RefreshHealPrediction(card)
            ns.RefreshHealMarkers(card)
            if refreshBuffs then ns.RefreshAuraDisplay(card.auraDisplay) end
        end
    end
end

function ns.CountFrames()
    return #cards
end
