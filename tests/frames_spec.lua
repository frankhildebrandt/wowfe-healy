-- Standalone frame integration contracts. Aura and prediction modules have separate tests.
local passed, failed = 0, 0
local function equal(actual, expected, context)
    if actual ~= expected then error((context or "value") .. ": expected " .. tostring(expected)
        .. ", got " .. tostring(actual), 2) end
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup()
    local env = {combat = false, raid = false, editing = false, frames = {}, named = {}, units = {},
        watches = {}, drivers = {}, nativeCalls = {}, anchors = {}, callbacks = {},
        setupCalls = 0, writes = 0, anchorCalls = 0, rowRefreshes = {}, rowClears = {},
        queries = 0, nativeHidden = false}
    local ns
    local function write()
        if env.combat then error("protected frame mutation in combat", 3) end
        env.writes = env.writes + 1
    end
    local function region(parent)
        local item = {parent = parent, shown = true, points = {}, scripts = {}, attributes = {}}
        function item:SetSize(w, h) write(); self.width, self.height = w, h end
        function item:SetWidth(w) write(); self.width = w end
        function item:SetHeight(h) write(); self.height = h end
        function item:GetWidth() return self.width or 0 end
        function item:GetHeight() return self.height or 0 end
        function item:ClearAllPoints() write(); self.points = {} end
        function item:SetPoint(...) write(); self.points[#self.points + 1] = {...} end
        function item:GetPoint(i) return unpack(self.points[i or 1] or {}) end
        function item:Hide() self.shown = false end
        function item:Show() self.shown = true end
        function item:IsShown() return self.shown end
        function item:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
        function item:SetMovable(v) write(); self.movable = v end
        function item:SetClampedToScreen(v) write(); self.clamped = v end
        function item:RegisterForDrag(v) write(); self.dragButton = v end
        function item:SetScript(k, v) write(); self.scripts[k] = v end
        function item:GetScript(k) return self.scripts[k] end
        function item:StartMoving() write(); self.moving = true end
        function item:StopMovingOrSizing() write(); self.moving = false end
        function item:EnableMouse(v) self.mouse = v end
        function item:SetColorTexture(...) self.color = {...} end
        function item:SetText(v) self.text = v end
        function item:SetFormattedText(f, v) self.format, self.value = f, v end
        function item:SetShadowOffset(...) self.shadow = {...} end
        function item:SetWordWrap(v) self.wordWrap = v end
        function item:SetJustifyH(v) self.justify = v end
        function item:SetFontObject(v) self.font = v end
        function item:SetAlpha(v) self.alpha = v end
        function item:CreateFontString() return region(self) end
        function item:SetAttribute(k, v) write(); self.attributes[k] = v end
        function item:GetAttribute(k) return self.attributes[k] end
        return item
    end
    UIParent = region()
    UIParent.width, UIParent.height = 1280, 800
    GameFontHighlightSmall = {}
    InCombatLockdown = function() return env.combat end
    EditModeManagerFrame = {IsEditModeActive = function() return env.editing end}
    EventRegistry = {RegisterCallback = function(_, event, callback)
        equal(env.callbacks[event], nil, "no duplicate Edit Mode callback")
        env.callbacks[event] = callback
    end}
    Enum = {RaidDispelDisplayType = {Disabled = 0},
        RaidAuraOrganizationType = {BuffsTopDebuffsBottom = 2}}
    CompactRaidGroupTypeEnum = {Party = 2, Raid = 1}
    CurveConstants = {ScaleTo100 = {}}
    DefaultCompactUnitFrameOptions = {displayName = false, displayBuffs = false, sentinel = {}}
    ContainerPrivateAuraBehaviorMixin = {}
    for _, key in ipairs({"BuffAuraSize", "DebuffAuraSize", "BuffBorderScale", "DebuffBorderScale",
        "PowerBarUsedHeight", "AuraOrganizationType"}) do
        ContainerPrivateAuraBehaviorMixin["Set" .. key] = function(self, v) write(); self[key] = v end
    end
    function ContainerPrivateAuraBehaviorMixin:GetIconAnchor()
        return {point = "TOPLEFT", relativeTo = self, relativePoint = "TOPLEFT", offsetX = 0, offsetY = 0}
    end
    function ContainerPrivateAuraBehaviorMixin:SetPrivateAuraAnchorSettings()
        self:SetAttribute("max-buffs", self.maxBuffs)
        self:SetAttribute("max-debuffs", self.maxDebuffs)
        self:SetAttribute("always-hide-duration", true)
    end
    function ContainerPrivateAuraBehaviorMixin:UpdatePrivateAuras(force)
        if self.privateAuraUnit == self.displayedUnit and not force then return end
        if self.anchorID then C_UnitAuras.RemovePrivateAuraAnchor(self.anchorID) end
        self.privateAuraUnit = self.displayedUnit
        self:AddPrivateAuraAnchor(self.displayedUnit)
    end
    Mixin = function(target, mixin) for k, v in pairs(mixin) do target[k] = v end end
    C_UnitAuras = {
        AddPrivateAuraAnchor = function(args)
            write()
            equal(args.parent:GetScript("OnAttributeChanged"), nil,
                "Blizzard must own the private container attribute handler")
            equal(args.isContainer, true)
            equal(args.showCountdownNumbers, true)
            env.anchorCalls = env.anchorCalls + 1
            env.anchors[env.anchorCalls] = args
            args.parent.scripts.OnAttributeChanged = function() end
            return env.anchorCalls
        end,
        RemovePrivateAuraAnchor = function(id)
            write(); env.anchors[id].parent.scripts.OnAttributeChanged = nil
        end,
        GetAuraDataByIndex = function()
            env.queries = env.queries + 1
            error("Frames must delegate aura handling to NativeAuras")
        end,
    }
    CreateFrame = function(kind, name, parent, template)
        write()
        local frame = region(parent)
        frame.kind, frame.name, frame.template = kind, name, template
        env.frames[#env.frames + 1] = frame
        if name then env.named[name] = frame end
        if template then
            equal(template, "CompactRaidGroupUnitFrameTemplate")
            for _, key in ipairs({"background", "healthBar", "powerBar", "name", "roleIcon",
                "readyCheckIcon", "statusText", "centerStatusIcon"}) do frame[key] = region(frame) end
            frame.statusText:Hide()
        end
        return frame
    end
    DefaultCompactUnitFrameSetup = function(card)
        write()
        env.setupCalls = env.setupCalls + 1
        card.setupCalls = (card.setupCalls or 0) + 1
        card.updateAllSetupFunc, card.updateAllSetupFuncArg = DefaultCompactUnitFrameSetup, {}
        card:UpdatePrivateAuras()
    end
    CompactUnitFrame_SetOptionTable = function(card, options) write(); card.optionTable = options end
    CompactUnitFrame_SetUnit = function()
        error("legacy SetUnit calls unsafe CompactUnitFrame_UpdateAll")
    end
    local function bindUnit(card, token)
        write()
        equal(card.safeUpdatesInstalled, true, "install safe callbacks before binding the unit")
        card.unit, card.displayedUnit = token, token
        card:SetAttribute("unit", token)
        -- Native SecureUnitButton defaults, not addon click handlers.
        card:SetAttribute("*type1", "target")
        card:SetAttribute("*type2", "togglemenu")
        env.units[token] = env.units[token] or {exists = not token:match("^raid"), health = 78}
        card:UpdatePrivateAuras()
    end
    RegisterUnitWatch = function(card)
        write(); env.watches[#env.watches + 1] = card
        card.shown = env.units[card.unit].exists
    end
    RegisterStateDriver = function(root, state, condition)
        write(); equal(state, "visibility")
        env.drivers[root] = condition
        root.shown = condition ~= "hide" and ((root.name == "HealypartyFrames" and not env.raid)
            or (root.name == "HealyraidFrames" and env.raid))
    end
    function env:updateVisibility()
        for root, condition in pairs(self.drivers) do
            root.shown = condition ~= "hide" and ((root.name == "HealypartyFrames" and not self.raid)
                or (root.name == "HealyraidFrames" and self.raid))
        end
        for _, card in ipairs(self.watches) do card.shown = self.units[card.unit].exists end
    end
    UnitHealthPercent = function(unit, predicted, curve)
        equal(predicted, true); equal(curve, CurveConstants.ScaleTo100)
        return env.units[unit].health
    end
    local oldRoot = setmetatable({}, {
        __index = function() error("standalone Frames read an old native root") end,
        __newindex = function() error("standalone Frames mutated an old native root") end,
    })
    PartyFrame, CompactPartyFrame, CompactRaidFrameContainer = oldRoot, oldRoot, oldRoot
    ns = {active = true, db = {enabled = true, health = true, buffs = true, groupWidth = 220, groupHeight = 90}}
    ns.SetNativeFramesHidden = function(hidden)
        if hidden then
            equal(ns.CountFrames(), 45, "replacement cards must precede native suppression")
            equal(#env.watches, 45, "replacement targets must be ready before native suppression")
        end
        env.nativeCalls[#env.nativeCalls + 1] = hidden
        env.nativeHidden = hidden
        return true
    end
    ns.CreateAuraDisplay = function(card, unit) write(); return {card = card, unit = unit} end
    ns.CanConfigureNativeAuras = function() return not env.combat and not env.restricted end
    ns.LayoutAuraDisplay = function(display, width, height)
        write(); display.width, display.height = width, height
    end
    ns.ClearAuraWarnings = function(display)
        env.rowClears[#env.rowClears + 1] = {display = display}
    end
    ns.RefreshAuraDisplay = function(display)
        env.rowRefreshes[#env.rowRefreshes + 1] = {display = display, unit = display.unit}
    end
    ns.CreateHealPrediction = function(card) write(); card.predictionCreated = true end
    ns.InstallUnitUpdates = function(card) write(); card.safeUpdatesInstalled = true end
    ns.BindUnitCard = bindUnit
    ns.CreateIncomingHeals = function(card) write(); card.incomingCreated = true end
    ns.LayoutIncomingHeals = function(card) write(); card.incomingLaidOut = true end
    ns.RefreshIncomingHeals = function(card) card.incomingRefreshes = (card.incomingRefreshes or 0) + 1 end
    ns.LayoutHealPrediction = function(card) write(); card.predictionLaidOut = true end
    ns.RefreshHealPrediction = function(card) card.predictionRefreshes = (card.predictionRefreshes or 0) + 1 end
    ns.CreateHealMarkers = function(card) write(); card.healMarkersCreated = true end
    ns.RefreshHealMarkers = function(card) card.healMarkersRefreshes = (card.healMarkersRefreshes or 0) + 1 end
    assert(loadfile("Healy/Frames.lua"))("Healy", ns)
    return ns, env
end

test("creates five party and forty raid cards with stable secure targets exactly once", function()
    local ns, env = setup()
    equal(ns.DiscoverFrames(), true); equal(ns.CountFrames(), 45); equal(#env.watches, 45)
    for i, card in ipairs(ns.cards) do
        local token = i == 1 and "player" or (i <= 5 and "party" .. (i - 1) or "raid" .. (i - 5))
        equal(card.template, "CompactRaidGroupUnitFrameTemplate")
        equal(card.healyUnit, token); equal(card:GetAttribute("unit"), token)
        equal(card:GetAttribute("*type1"), "target"); equal(card:GetAttribute("*type2"), "togglemenu")
        equal(card.groupType, i <= 5 and CompactRaidGroupTypeEnum.Party or CompactRaidGroupTypeEnum.Raid)
        equal(card.setupCalls, 1); equal(card.updateAllSetupFunc, nil); equal(card.updateAllSetupFuncArg, nil)
        equal(card.healMarkersCreated, true)
        equal(card.incomingCreated, true)
    end
    local count = #env.frames
    ns.DiscoverFrames()
    equal(#env.frames, count); equal(env.setupCalls, 45); equal(#env.watches, 45)
    equal(env.nativeHidden, true)
end)

test("unavailable APIs leave native frames visible and allow a single successful retry", function()
    local ns, env = setup()
    local api = ns.CreateAuraDisplay
    ns.CreateAuraDisplay = nil
    equal(ns.DiscoverFrames(), false); equal(#env.frames, 0); equal(env.nativeHidden, false)
    equal(ns.discoveryPending, true)
    ns.CreateAuraDisplay = api
    equal(ns.DiscoverFrames(), true); equal(ns.discoveryPending, false); equal(ns.sizePending, false)
    equal(env.nativeHidden, true)
    local count = #env.frames
    ns.DiscoverFrames(); equal(#env.frames, count)
end)

test("native aura displays replace private anchors and initialize heal prediction once", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    equal(DefaultCompactUnitFrameOptions.displayBuffs, false, "shared native options stay unchanged")
    for _, card in ipairs(ns.cards) do
        equal(card.optionTable.displayName, true); equal(card.optionTable.displayHealPrediction, false)
        equal(card.auraDisplay.card, card); equal(card.auraDisplay.unit, card.healyUnit)
        equal(card.buffHost, nil); equal(card.debuffHost, nil)
        equal(card.predictionCreated, true); equal(card.predictionLaidOut, true)
        equal(card.incomingCreated, true); equal(card.incomingLaidOut, true)
    end
    equal(env.queries, 0); equal(env.anchorCalls, 0)
end)

test("restricted aura setup waits before creating any replacement frames", function()
    local ns, env = setup()
    env.restricted = true
    equal(ns.DiscoverFrames(), false); equal(#env.frames, 0); equal(env.nativeHidden, false)
    env.restricted = false
    equal(ns.DiscoverFrames(), true); equal(ns.CountFrames(), 45)
end)

test("aura settings also reach hidden raid cards before a combat group switch", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    ns.RefreshAuraSettings()
    equal(#env.rowRefreshes, 45)
    for i, call in ipairs(env.rowRefreshes) do equal(call.display, ns.cards[i].auraDisplay) end
end)

test("names health mana buffs and debuffs occupy separate lanes at all supported heights", function()
    local ns = setup()
    for _, height in ipairs({60, 90, 140}) do
        ns.db.groupHeight = height; ns.DiscoverFrames()
        for _, card in ipairs(ns.cards) do
            equal(card.width, ns.db.groupWidth); equal(card.height, height)
            local nameTop, healthTop = -card.name.points[1][5], -card.healthBar.points[1][5]
            local manaTop = -card.powerBar.points[1][5]
            local buffTop = height - 19
            equal(nameTop + card.name.height <= healthTop, true, "name overlaps health")
            equal(healthTop + card.healthBar.height <= manaTop, true, "health overlaps mana")
            equal(manaTop + card.powerBar.height <= buffTop, true, "mana overlaps buffs")
            equal(card.auraDisplay.width, card.width); equal(card.auraDisplay.height, card.height)
            equal(card.healthLabel.points[1][2], card.healthBar); equal(card.statusText.points[1][2], card.healthBar)
            equal(card.name.wordWrap, false)
        end
    end
end)

test("all raid cards fit their real-size grid without overlapping or escaping its bounds", function()
    local ns, env = setup()
    ns.db.groupWidth, ns.db.groupHeight = 280, 100
    ns.DiscoverFrames()
    local root, occupied = env.named.HealyraidFrames, {}
    for i = 6, 45 do
        local card = ns.cards[i]
        local point = card.points[1]
        equal(point[2], root)
        local x, y = point[4], -point[5]
        equal(x >= 0 and x + card.width <= root.width, true)
        equal(y >= 20 and y + card.height <= root.height, true)
        for _, other in ipairs(occupied) do
            equal(x + card.width <= other.x or other.x + other.width <= x
                or y + card.height <= other.y or other.y + other.height <= y, true, "overlapping raid cards")
        end
        occupied[#occupied + 1] = {x = x, y = y, width = card.width, height = card.height}
    end
    equal(#occupied, 40); equal(root.width <= UIParent:GetWidth(), true)
    equal(env.named.HealypartyFrames.width, ns.db.groupWidth)
end)

test("secure group visibility and unit watches switch layouts and react to roster changes", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    equal(env.drivers[env.named.HealypartyFrames], "[group:raid] hide; show")
    equal(env.drivers[env.named.HealyraidFrames], "[group:raid] show; hide")
    equal(ns.cards[1]:IsVisible(), true); equal(ns.cards[6]:IsVisible(), false)
    env.raid, env.units.raid1.exists = true, true
    env:updateVisibility()
    equal(ns.cards[1]:IsVisible(), false); equal(ns.cards[6]:IsVisible(), true)
    env.units.raid1.exists = false; env:updateVisibility(); equal(ns.cards[6]:IsVisible(), false)
end)

test("combat defers creation and dimension changes without secure mutations", function()
    local ns, env = setup()
    env.combat = true
    equal(ns.DiscoverFrames(), false); equal(#env.frames, 0); equal(ns.sizePending, true)
    equal(env.writes, 0); equal(#env.nativeCalls, 0)
    env.combat = false; ns.DiscoverFrames()
    local writes = env.writes
    env.combat = true; ns.db.groupWidth = 300
    equal(ns.ApplyFrameSize(), false); equal(ns.cards[1].width, 220); equal(env.writes, writes)
    env.combat = false
    equal(ns.ApplyFrameSize(), true); equal(ns.cards[1].width, 300); equal(ns.sizePending, false)
end)

test("disabling and Edit Mode restore native UI and hide both replacement roots", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    ns.active = false; ns.ApplyFrameSize()
    equal(env.nativeHidden, false); equal(env.drivers[env.named.HealypartyFrames], "hide")
    equal(env.drivers[env.named.HealyraidFrames], "hide")
    ns.active = true; ns.ApplyFrameSize(); equal(env.nativeHidden, true)
    env.editing = true; env.callbacks["EditMode.Enter"]()
    equal(env.nativeHidden, false)
    equal(env.named.HealypartyFrames:IsVisible(), false); equal(env.named.HealyraidFrames:IsVisible(), false)
    env.editing = false; env.callbacks["EditMode.Exit"]()
    equal(env.nativeHidden, true); equal(env.named.HealypartyFrames:IsVisible(), true)
end)

test("initial inactivity creates no replacement frames and leaves native UI available", function()
    local ns, env = setup()
    ns.active = false
    equal(ns.DiscoverFrames(), true); equal(ns.CountFrames(), 0)
    equal(#env.frames, 0); equal(env.nativeHidden, false)
end)

test("rediscovery after roster events completes instead of relaying out every update", function()
    local ns = setup()
    ns.DiscoverFrames()
    ns.discoveryPending, ns.sizePending = true, true
    equal(ns.DiscoverFrames(), true)
    equal(ns.discoveryPending, false)
    equal(ns.sizePending, false)
    equal(ns.CountFrames(), 45)
end)

test("saved positions restore and dragging saves a new position only outside combat", function()
    local ns, env = setup()
    ns.db.partyPosition = {point = "CENTER", relativePoint = "CENTER", x = 123, y = -45}
    ns.DiscoverFrames()
    local root = env.named.HealypartyFrames
    local point, relative, relativePoint, x, y = root:GetPoint(1)
    equal(point, "CENTER"); equal(relative, UIParent); equal(relativePoint, "CENTER"); equal(x, 123); equal(y, -45)
    local handle
    for _, frame in ipairs(env.frames) do
        if frame.parent == root and frame.scripts.OnDragStart then handle = frame; break end
    end
    equal(handle.dragButton, "LeftButton")
    handle.scripts.OnDragStart(); equal(root.moving, true)
    root:ClearAllPoints(); root:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -120)
    handle.scripts.OnDragStop(); equal(root.moving, false)
    equal(ns.db.partyPosition.point, "TOPRIGHT"); equal(ns.db.partyPosition.x, -80)
    local saved, writes = ns.db.partyPosition, env.writes
    env.combat = true; handle.scripts.OnDragStart(); handle.scripts.OnDragStop()
    equal(ns.db.partyPosition, saved); equal(env.writes, writes)
end)

test("invalid saved positions fall back to an on-screen default", function()
    local ns, env = setup()
    ns.db.partyPosition = {point = "BOGUS", relativePoint = "CENTER", x = 0, y = 0}
    ns.db.raidPosition = {point = "CENTER", relativePoint = "CENTER", x = math.huge, y = 0}
    ns.DiscoverFrames()
    for _, name in ipairs({"HealypartyFrames", "HealyraidFrames"}) do
        local point, _, _, x, y = env.named[name]:GetPoint(1)
        equal(point, "TOPLEFT"); equal(x, 30); equal(y, -220)
    end
end)

test("secret health is passed unchanged to native text without Lua arithmetic or formatting", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    local secret = setmetatable({}, {
        __tostring = function() error("secret formatted in Lua") end,
        __add = function() error("secret used in Lua math") end,
        __mul = function() error("secret used in Lua math") end,
        __div = function() error("secret used in Lua math") end,
    })
    env.units.player.health = secret
    ns.RefreshFrames(false)
    equal(ns.cards[1].healthLabel.format, "%.0f%%"); equal(ns.cards[1].healthLabel.value, secret)
    equal(ns.cards[1].healthLabel:IsShown(), true)
end)

test("native status takes precedence and disabling numbers retains the health bar", function()
    local ns = setup()
    ns.DiscoverFrames()
    local card = ns.cards[1]
    ns.RefreshFrames(false); equal(card.healthLabel:IsShown(), true)
    card.statusText:Show(); ns.RefreshFrames(false); equal(card.healthLabel:IsShown(), false)
    card.statusText:Hide(); ns.db.health = false; ns.RefreshFrames(false)
    equal(card.healthLabel:IsShown(), false); equal(card.healthBar:IsShown(), true)
end)

test("requested buff refreshes reach helpers only for visible watched units", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    env.units.party4.exists = false; env:updateVisibility()
    ns.RefreshFrames(false); equal(#env.rowRefreshes, 0)
    ns.RefreshFrames(true); equal(#env.rowRefreshes, 4)
    for index = 1, 4 do equal(ns.cards[index].healMarkersRefreshes, 2) end
    equal(ns.cards[5].healMarkersRefreshes, nil)
    for i, call in ipairs(env.rowRefreshes) do
        equal(call.display, ns.cards[i].auraDisplay); equal(call.unit, ns.cards[i].healyUnit)
    end
    equal(env.queries, 0)
end)

test("clearing buff warnings never stops native auras or mutates protected frames", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    local writes = env.writes
    env.combat = true; ns.ClearBuffs()
    equal(#env.rowClears, 45)
    for i, call in ipairs(env.rowClears) do equal(call.display, ns.cards[i].auraDisplay) end
    equal(env.queries, 0); equal(env.writes, writes)
    ns.db.buffs = false; ns.ClearBuffs(); equal(#env.rowClears, 90)
end)

test("combat refreshes preserve unit bindings and update healing predictions without private anchors", function()
    local ns, env = setup()
    ns.DiscoverFrames()
    local writes, anchors = env.writes, env.anchorCalls
    env.combat = true
    ns.RefreshFrames(true); ns.RefreshFrames(false)
    equal(env.writes, writes); equal(env.anchorCalls, anchors)
    equal(#env.rowRefreshes, 5); equal(env.queries, 0)
    equal(ns.cards[1].predictionRefreshes, 2)
    equal(ns.cards[1].incomingRefreshes, 2)
    equal(ns.cards[1]:GetAttribute("unit"), "player")
end)

print(string.format("Frame tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "frame test failures: " .. failed)
