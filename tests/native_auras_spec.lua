-- Native AuraContainer display contracts; no secret aura data enters addon Lua.
local passed, failed = 0, 0
local function equal(actual, expected, context)
    if actual ~= expected then
        error((context or "value") .. ": expected " .. tostring(expected)
            .. ", got " .. tostring(actual), 2)
    end
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup(class)
    local env = {combat = false, secret = false, readable = true, frames = {}, containers = {},
        nativeWrites = 0, auraQueries = 0, warningReads = 0, warnings = {}, curves = 0,
        class = class or "DRUID"}
    local function configurable()
        assert(not env.combat and not env.secret, "native aura configuration touched during restrictions")
        env.nativeWrites = env.nativeWrites + 1
    end
    local function region(parent, kind)
        local item = {parent = parent, kind = kind or "Region", shown = true,
            level = parent and parent:GetFrameLevel() + 1 or 3}
        function item:SetPoint(...) self.point = {...} end
        function item:ClearAllPoints() self.point = nil end
        function item:SetAllPoints(target) self.allPoints = target end
        function item:SetSize(width, height) self.width, self.height = width, height end
        function item:SetWidth(width) self.width = width end
        function item:EnableMouse(value) self.mouseEnabled = value end
        function item:SetDrawEdge(value) self.drawEdge = value end
        function item:SetHideCountdownNumbers(value) self.hideCountdownNumbers = value end
        function item:SetReverse(value) self.reverse = value end
        function item:SetTexCoord(...) self.coords = {...} end
        function item:SetVertexColor(...) self.color = {...} end
        function item:SetTextColor(...) self.color = {...} end
        function item:SetWordWrap(value) self.wrap = value end
        function item:SetJustifyH(value) self.justify = value end
        function item:SetShadowOffset(...) end
        function item:SetFont(...) self.font = {...} end
        function item:SetText(value)
            assert(not self.nativeText, "addon wrote to a native secret countdown or stack text")
            self.text = value
        end
        function item:GetText() error("secret text must never be read") end
        function item:SetTexture(value) self.texture = value end
        function item:Show() self.shown = true end
        function item:Hide() self.shown = false end
        function item:GetFrameLevel() return self.level end
        function item:SetFrameLevel(value) self.level = value end
        function item:CreateTexture() return region(self, "Texture") end
        function item:CreateFontString() return region(self, "FontString") end
        function item:GetChildren() error("native aura children must not be enumerated") end
        function item:IsShown() error("native aura visibility must not be inspected") end
        function item:SetAlpha() error("native aura display must not use an alpha-only fallback") end
        return item
    end
    local function auraButton(parent)
        local button = region(parent, "AuraButton")
        function button:SetIcon(texture) configurable(); self.registeredIcon = texture end
        function button:SetDurationCooldown(cooldown) configurable(); self.registeredCooldown = cooldown end
        function button:SetDurationText(text, options)
            configurable()
            equal(options.textColor.property, Enum.DurationTextBindingProperty.RemainingDuration)
            text.nativeText = true
            self.registeredDuration, self.durationOptions = text, options
        end
        function button:SetApplicationCount(text)
            configurable()
            text.nativeText = true
            self.registeredCount = text
        end
        function button:AddDispelTypeTexture(texture) configurable(); self.dispelBorder = texture end
        function button:GetAuraInstance() error("secret aura instances must not be queried") end
        function button:GetAuraDuration() error("native duration values belong to the native binding") end
        return button
    end
    CreateFrame = function(kind, name, parent, template)
        if kind == "AuraContainer" then
            configurable()
            equal(template, "CustomAuraContainerTemplate")
            local host = region(parent, kind)
            host.groups, host.slots = {}, {}
            function host:SetUnit(unit) configurable(); self.unit = unit end
            function host:SetEnabled(value) configurable(); self.enabled = value end
            function host:SetFlowLayoutAnchorPoint(value) configurable(); self.flowAnchor = value end
            function host:SetFlowLayoutGrowthDirection(horizontal, vertical)
                configurable(); self.growth = {horizontal, vertical}
            end
            function host:SetFlowLayoutMaximumLineSize(value) configurable(); self.lineSize = value end
            function host:AddAuraGroup(key, filter, options)
                configurable()
                equal(type(options.initializeFrame), "function")
                self.groups[key] = {filter = filter, options = options, buttons = {}}
                -- Native groups allocate a fixed initial batch, independently of
                -- current aura presence. No addon aura scanner drives these.
                for index = 1, 10 do
                    local button = auraButton(self)
                    self.groups[key].buttons[index] = button
                    options.initializeFrame(button)
                end
            end
            function host:AddAuraSlot(key, filter, options)
                configurable()
                local button = auraButton(self)
                self.slots[key] = {filter = filter, options = options, button = button}
                options.initializeFrame(button)
                return button
            end
            function host:SetAuraGroupMaxFrameCount(key, value)
                configurable(); self.groups[key].options.maxFrameCount = value
            end
            env.containers[#env.containers + 1] = host
            return host
        end
        local frame = region(parent, kind)
        env.frames[#env.frames + 1] = frame
        return frame
    end
    C_CurveUtil = {CreateColorCurve = function()
        env.curves = env.curves + 1
        local curve = {points = {}}
        function curve:SetType(value) self.type = value end
        function curve:AddPoint(x, color) self.points[#self.points + 1] = {x = x, color = color} end
        return curve
    end}
    CreateColor = function(r, g, b, a) return {r = r, g = g, b = b, a = a} end
    Enum = {LuaCurveType = {Step = 1}, DurationTextBindingProperty = {RemainingDuration = 0}}
    AnchorUtil = {FlowDirection = {Right = 1, Left = 2, Up = 3, Down = 4}}
    AuraContainerSortMethod = {Default = 0, Expiration = 1, UnitFrameDebuff = 2}
    AuraContainerSortDirection = {Normal = 0}
    STANDARD_TEXT_FONT = "Fonts/FRIZQT__.TTF"
    C_Secrets = {ShouldAurasBeSecret = function() return env.secret end}
    C_UnitAuras = setmetatable({}, {__index = function()
        return function() env.auraQueries = env.auraQueries + 1; error("manual active-aura scan") end
    end})
    InCombatLockdown = function() return env.combat end
    UnitClass = function() return env.class, env.class end
    GetTime = function() return 100 end
    local ns = {active = true, db = {buffs = true, expiring = true, expireWarningSeconds = 60},
        buffFamilies = {mark = {icon = 136078}, thorns = {icon = 136104}}}
    ns.IsSecret = function(value) return env.secretToken ~= nil and value == env.secretToken end
    ns.CanCheckBuffs = function() return env.readable and not env.combat and not env.secret end
    ns.ReadVisibleBuffs = function() error("native display must replace the old manual active-buff list") end
    ns.ReadBuffs = function(unit)
        env.warningReads = env.warningReads + 1
        env.warningUnit = unit
        return {mark = "missing", thorns = "present"}, {}
    end
    ns.GetBuffWarnings = function() return env.warnings end
    assert(loadfile("Healy/Spells.lua"))("Healy", ns)
    assert(loadfile("Healy/NativeAuras.lua"))("Healy", ns)
    local card = region(nil, "Button")
    card.healthBar = region(card, "StatusBar")
    card.name = region(card, "FontString")
    function card:GetWidth() return 200 end
    function card:GetHeight() return 64 end
    function env:create(unit) return ns.CreateAuraDisplay(card, unit or "party1") end
    return ns, env, card
end

test("native groups and fixed own-HoT slots replace active-aura scanning", function()
    local ns, env, card = setup()
    local display = env:create()
    equal(display.buffs.unit, "party1")
    equal(display.hots.unit, "party1")
    equal(display.debuffs.unit, "party1")
    equal(display.buffs.groups.activeBuffs.filter, "HELPFUL")
    equal(display.debuffs.groups.activeDebuffs.filter, "HARMFUL")
    equal(display.hots.slots.rejuvenation.filter, "HELPFUL|PLAYER")
    equal(display.hots.slots.regrowth.filter, "HELPFUL|PLAYER")
    equal(display.hots.slots.rejuvenation.options.candidateFilters.includeSpellIDs[774], true)
    equal(display.hots.slots.rejuvenation.options.candidateFilters.includeSpellIDs[25299], true, "AQ rank included")
    equal(display.hots.slots.regrowth.options.candidateFilters.includeSpellIDs[8936], true)
    equal(display.hots.slots.regrowth.options.candidateFilters.includeSpellIDs[9858], true)
    equal(display.hots.slots.regrowth.options.candidateFilters.includeSpellIDs[774], nil)
    equal(#env.containers, 3)
    equal(env.auraQueries, 0)
    equal(env.warningReads, 0)
    equal(card.name.point, nil, "name lane must remain untouched")
end)

test("initial native aura binding follows an already displayed vehicle", function()
    local ns, env, card = setup()
    card.displayedUnit = "partypet1"
    local display = env:create("party1")
    for _, host in ipairs({display.buffs, display.hots, display.debuffs}) do
        equal(host.unit, "partypet1")
    end
    ns.RefreshAuraDisplay(display)
    equal(display.unit, "partypet1")
    equal(env.warningUnit, "partypet1")
end)

test("vehicle entry and exit keep all aura hosts and warning queries on the displayed unit", function()
    local ns, env, card = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    for _, unit in ipairs({"partypet1", "party1"}) do
        card.displayedUnit = unit
        equal(ns.RefreshAuraDisplay(display), true)
        equal(display.unit, unit)
        for _, host in ipairs({display.buffs, display.hots, display.debuffs}) do equal(host.unit, unit) end
        equal(env.warningUnit, unit)
    end
end)

test("restricted vehicle rebinding hides stale auras and replays on the next allowed refresh", function()
    local ns, env, card = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    env.warnings = {{key = "mark", kind = "missing"}}
    ns.RefreshAuraDisplay(display)
    local writes, reads = env.nativeWrites, env.warningReads
    env.secret, card.displayedUnit = true, "partypet1"
    equal(ns.RefreshAuraDisplay(display), false)
    equal(display.pendingUnit, true)
    equal(ns.auraConfigPending, true)
    equal(display.root.shown, false, "hide the addon-owned ancestor while hosts still refer to the old unit")
    equal(display.warningCount, 0)
    equal(env.nativeWrites, writes)
    equal(env.warningReads, reads)
    env.secret = false
    equal(ns.RefreshAuraDisplay(display), true)
    equal(display.unit, "partypet1")
    for _, host in ipairs({display.buffs, display.hots, display.debuffs}) do equal(host.unit, "partypet1") end
    equal(display.root.shown, true)
    equal(display.pendingUnit, false)
    equal(ns.auraConfigPending, false)
    equal(env.warningUnit, "partypet1")
end)

test("priests have Renew and shield slots with room for all three missing group buffs", function()
    local ns, env = setup("PRIEST")
    local display = env:create()
    equal(display.hots.slots.renew.filter, "HELPFUL|PLAYER")
    equal(display.hots.slots.powerWordShield.filter, "HELPFUL|PLAYER")
    equal(display.hots.slots.rejuvenation, nil)
    equal(#display.warningSlots, 3)
    env.warnings = {{key = "fortitude", kind = "missing"}, {key = "spirit", kind = "missing"},
        {key = "shadowProtection", kind = "missing"}}
    ns.RefreshAuraDisplay(display)
    equal(display.warningCount, 3)
    for _, width in ipairs({140, 200, 320}) do
        ns.LayoutAuraDisplay(display, width, 60)
        local buffsRight = 6 + (display.capacity - 1) * 18 + 16
        local warningLeft = width + display.warningSlots[1].icon.point[4] - 16
        equal(buffsRight < warningLeft, true)
    end
end)

test("paladin blessings and shaman Riptide use their own class indicators", function()
    for _, class in ipairs({"PALADIN", "SHAMAN"}) do
        local _, env = setup(class)
        local display = env:create()
        equal(display.hots.slots.rejuvenation, nil)
        if class == "PALADIN" then
            equal(#display.warningSlots, 1)
            equal(display.hots.slots.blessingProtection.filter, "HELPFUL|PLAYER")
            equal(display.hots.slots.blessingFreedom.filter, "HELPFUL|PLAYER")
        else
            equal(#display.warningSlots, 0)
            local ids = display.hots.slots.riptide.options.candidateFilters.includeSpellIDs
            equal(ids[408521], true); equal(ids[1239242], true); equal(ids[1239243], true)
        end
    end
end)

test("each native button owns icon, cooldown, duration binding and native stack text", function()
    local _, env = setup()
    local display = env:create()
    for _, widget in ipairs(display.widgets) do
        local button = widget.button
        local size = button.parent == display.buffs and 16 or 14
        equal(button.width, size)
        equal(button.height, size)
        equal(button.mouseEnabled, false, "healing clicks pass through icons")
        equal(button.registeredIcon ~= nil, true)
        equal(button.registeredCooldown.hideCountdownNumbers, true, "one native countdown text per icon")
        equal(button.registeredDuration.nativeText, true)
        equal(button.registeredCount.nativeText, true)
        equal(button.durationOptions.textColor.property, Enum.DurationTextBindingProperty.RemainingDuration)
    end
    equal(display.debuffs.groups.activeDebuffs.buttons[1].dispelBorder ~= nil, true)
    equal(display.buffs.groups.activeBuffs.buttons[1].dispelBorder, nil)
end)

test("HoT icons and countdowns stay above healing fills and markers in combat", function()
    local ns, env, card = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    -- Prediction and marker bars are grandchildren of the health bar, and
    -- are allocated after the aura containers by CreateCard.
    local clip = CreateFrame("Frame", nil, card.healthBar)
    local prediction = CreateFrame("StatusBar", nil, clip)
    env.combat, env.secret = true, true
    ns.RefreshAuraDisplay(display)
    for _, container in ipairs({display.hots, display.debuffs}) do
        equal(container:GetFrameLevel() > prediction:GetFrameLevel(), true,
            "aura layer above health overlays")
    end
    for _, widget in ipairs(display.widgets) do
        if widget.button.parent == display.hots then
            equal(widget.button:GetFrameLevel() > prediction:GetFrameLevel(), true, "HoT icon")
            equal(widget.duration.parent:GetFrameLevel() > prediction:GetFrameLevel(), true, "HoT countdown")
        end
    end
end)

test("native bottom lane leaves room for two manual missing warnings at all frame widths", function()
    local ns, env, card = setup()
    local display = env:create()
    for _, width in ipairs({140, 200, 320}) do
        equal(ns.LayoutAuraDisplay(display, width, 64), true)
        equal(display.capacity, math.floor((width - 48) / 18))
        equal(display.buffs.groups.activeBuffs.options.maxFrameCount, display.capacity)
        equal(display.buffs.lineSize, width - 50)
        equal(display.buffs.point[1], "BOTTOMLEFT")
        equal(display.buffs.point[2], card)
        equal(display.buffs.point[4], 6)
        equal(display.buffs.point[5], 3)
        equal(display.warningSlots[1].icon.point[4], -24)
        equal(display.warningSlots[2].icon.point[4], -6)
        equal(display.hotSlots[1].point[2], card.healthBar)
        equal(display.hotSlots[1].point[4], 2)
        equal(display.hotSlots[2].point[4], 18)
        equal(display.debuffs.point[1], "TOPRIGHT")
        equal(display.debuffs.point[2], card.healthBar)
        equal(display.debuffs.point[5], 0, "14px native icons fit even the minimum health-bar height")
        equal(card.name.point, nil)
    end
end)

test("remaining-time color is configured as a native curve without reading any timer value", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    local curve = display.curve
    equal(curve.type, Enum.LuaCurveType.Step)
    equal(curve.points[1].x, 0)
    equal(curve.points[1].color.b, 0.25)
    equal(curve.points[2].x > 60 and curve.points[2].x < 61, true)
    equal(curve.points[2].color.b, 1)
    ns.db.expireWarningSeconds = 120
    ns.RefreshAuraDisplay(display)
    equal(display.curve ~= curve, true)
    equal(display.curve.points[2].x > 120 and display.curve.points[2].x < 121, true)
    for _, widget in ipairs(display.widgets) do equal(widget.button.durationOptions.textColor.curve, display.curve) end
    equal(env.auraQueries, 0)
end)

test("the buff preference disables native buffs and HoTs while native debuffs remain enabled", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    ns.db.buffs = false
    equal(ns.RefreshAuraDisplay(display), true)
    equal(display.buffs.enabled, false)
    equal(display.hots.enabled, false)
    equal(display.debuffs.enabled, true)
    equal(display.warningCount, 0)
    ns.db.buffs = true
    ns.db.expiring = false
    ns.RefreshAuraDisplay(display)
    equal(display.buffs.enabled, true)
    equal(display.hots.enabled, true)
    equal(display.curve.points[1].color.b, 1)
    equal(display.curve.points[2].color.b, 1)
end)

test("only safely readable missing warnings are drawn manually, never active or expiring auras", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    env.warnings = {{key = "mark", kind = "expiring", remaining = 20}, {key = "thorns", kind = "missing"}}
    equal(ns.RefreshAuraDisplay(display), true)
    equal(display.warningCount, 1)
    equal(display.warningSlots[1].icon.texture, 136104)
    equal(display.warningSlots[1].icon.shown, true)
    equal(display.warningSlots[2].icon.shown, false)
    equal(env.warningUnit, "party1")
    equal(env.auraQueries, 0)
    env.readable = false
    ns.RefreshAuraDisplay(display)
    equal(display.warningCount, 0)
    equal(display.warningSlots[1].icon.shown, false)
end)

test("combat keeps native display alive and clears manual warnings without aura queries or UI configuration", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    env.warnings = {{key = "mark", kind = "missing"}}
    ns.RefreshAuraDisplay(display)
    local writes, reads = env.nativeWrites, env.warningReads
    env.combat, env.secret = true, true
    equal(ns.RefreshAuraDisplay(display), true)
    equal(display.warningCount, 0)
    equal(display.buffs.enabled, true)
    equal(display.hots.enabled, true)
    equal(display.debuffs.enabled, true)
    equal(env.nativeWrites, writes)
    equal(env.warningReads, reads)
    equal(env.auraQueries, 0)
end)

test("settings and layout changes defer during combat and are replayed by Refresh after combat", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    local writes = env.nativeWrites
    env.combat, env.secret = true, true
    ns.db.buffs, ns.db.expireWarningSeconds = false, 120
    equal(ns.LayoutAuraDisplay(display, 320, 80), false)
    equal(ns.RefreshAuraDisplay(display), false)
    equal(ns.auraConfigPending, true)
    equal(ns.sizePending, true)
    equal(display.pending, true)
    equal(env.nativeWrites, writes)
    env.combat, env.secret = false, false
    equal(ns.RefreshAuraDisplay(display), true)
    equal(display.capacity, 15)
    equal(display.buffs.enabled, false)
    equal(display.debuffs.enabled, true)
    equal(display.appliedThreshold, 120)
    equal(display.pending, false)
    equal(ns.auraConfigPending, false)
end)

test("out-of-combat aura restrictions also defer configuration until native objects are accessible", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    local writes = env.nativeWrites
    env.secret = true
    ns.db.expiring = false
    equal(ns.RefreshAuraDisplay(display), false)
    equal(env.nativeWrites, writes)
    env.secret = false
    equal(ns.RefreshAuraDisplay(display), true)
    equal(display.pending, false)
end)

test("the global pending flag remains set until every display has finished its deferred update", function()
    local ns, env = setup()
    local first, second = env:create("party1"), env:create("party2")
    ns.LayoutAuraDisplay(first, 200, 64)
    ns.LayoutAuraDisplay(second, 200, 64)
    env.combat = true
    ns.db.expireWarningSeconds = 100
    ns.RefreshAuraDisplay(first)
    ns.RefreshAuraDisplay(second)
    env.combat = false
    ns.RefreshAuraDisplay(first)
    equal(ns.auraConfigPending, true)
    ns.RefreshAuraDisplay(second)
    equal(ns.auraConfigPending, false)
end)

test("manual warning clearing is immediate and does not touch native restricted elements", function()
    local ns, env = setup()
    local display = env:create()
    ns.LayoutAuraDisplay(display, 200, 64)
    env.warnings = {{key = "mark", kind = "missing"}, {key = "thorns", kind = "missing"}}
    ns.RefreshAuraDisplay(display)
    equal(display.warningCount, 2)
    local writes = env.nativeWrites
    env.combat, env.secret = true, true
    ns.ClearAuraWarnings(display)
    equal(display.warningCount, 0)
    equal(display.warningSlots[1].text.shown, false)
    equal(display.warningSlots[2].icon.shown, false)
    equal(env.nativeWrites, writes)
    ns.ClearAuraWarnings(nil)
end)

test("creation is deferred rather than constructing forbidden widgets in combat or secret states", function()
    for _, mode in ipairs({"combat", "secret"}) do
        local ns, env = setup()
        env[mode] = true
        equal(ns.CanConfigureNativeAuras(), false)
        equal(env:create(), nil)
        equal(#env.containers, 0)
        equal(ns.auraConfigPending, true)
        equal(ns.sizePending, true)
    end
end)

test("preflight allows root creation only when the native templates can be safely configured", function()
    local ns, env = setup()
    equal(ns.CanConfigureNativeAuras(), true)
    env.combat = true
    equal(ns.CanConfigureNativeAuras(), false)
    env.combat, env.secret = false, true
    equal(ns.CanConfigureNativeAuras(), false)
    env.secret = false
    C_CurveUtil = nil
    equal(ns.CanConfigureNativeAuras(), false)
    equal(#env.containers, 0)
end)

test("missing native capabilities fail closed and invalid tokens never reach native unit binding", function()
    local ns, env, card = setup()
    C_CurveUtil = nil
    equal(ns.NativeAurasAvailable(), false)
    equal(env:create(), nil)
    equal(#env.containers, 0)
    ns, env, card = setup()
    env.secretToken = {}
    equal(ns.CreateAuraDisplay(card, env.secretToken), nil)
    equal(ns.CreateAuraDisplay(card, 123), nil)
    equal(ns.CreateAuraDisplay(nil, "party1"), nil)
    equal(#env.containers, 0)
end)

print(string.format("Native aura tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "native aura test failures: " .. failed)
