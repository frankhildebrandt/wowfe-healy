local passed, failed = 0, 0
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function same(actual, expected)
    assert(rawequal(actual, expected), "native setter did not receive the original value")
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup(options)
    options = options or {}
    local env = {created = 0, calculators = {}, queryCount = 0, numericInspections = 0,
        health = 600, maximum = 1000, mine = 150, others = 100, absorb = 200,
        healAbsorb = 0, width = 188, height = 18, secretNumbers = options.secretNumbers}
    local secrets = setmetatable({}, {__mode = "k"})
    local function forbidden() error("Lua must never interpret a secret amount") end
    local secretMeta = {__add = forbidden, __sub = forbidden, __mul = forbidden,
        __div = forbidden, __mod = forbidden, __pow = forbidden, __unm = forbidden,
        __lt = forbidden, __le = forbidden, __eq = forbidden, __concat = forbidden,
        __tostring = forbidden}
    local function secret(value)
        local token = setmetatable({}, secretMeta)
        secrets[token] = value
        return token
    end
    -- Only the mock engine can unwrap a value. Neither UI geometry getters nor
    -- any Lua health API expose the underlying numbers to the module.
    local function native(value)
        if type(value) == "table" and secrets[value] ~= nil then return secrets[value] end
        return value
    end
    local function result(value)
        if env.secretNumbers then return secret(value) end
        return value
    end
    InCombatLockdown = function() return env.combat == true end
    issecretvalue = function(value)
        local known = type(value) == "table" and secrets[value] ~= nil
        if known and type(secrets[value]) == "number" then
            env.numericInspections = env.numericInspections + 1
        end
        return known
    end
    Enum = {
        UnitIncomingHealClampMode = {MissingHealth = 0, MaximumHealth = 1},
        UnitHealAbsorbMode = {ReducedByIncomingHeals = 0, Total = 1},
        UnitHealAbsorbClampMode = {CurrentHealth = 0, MaximumHealth = 1},
        UnitDamageAbsorbClampMode = {MissingHealth = 0, MissingHealthWithoutIncomingHeals = 1,
            MaximumHealth = 2},
    }
    local function staticOnly() assert(not env.combat, "static UI mutation during combat") end
    local function region(kind, parent)
        local item = {kind = kind, parent = parent, points = {}, shown = true,
            level = parent and parent.level + 1 or 4,
            width = env.width, height = env.height}
        function item:EnableMouse(value) staticOnly(); self.mouse = value end
        function item:GetFrameLevel() return self.level end
        function item:SetFrameLevel(value) staticOnly(); self.level = value end
        function item:SetDrawLayer(layer, sublevel) staticOnly(); self.layer, self.sublevel = layer, sublevel end
        function item:SetClipsChildren(value) staticOnly(); self.clips = value end
        function item:SetStatusBarTexture(value)
            staticOnly(); self.texture = value; self.fill = region("Texture", self); self.fill.bar = self
        end
        function item:SetStatusBarColor(...) staticOnly(); self.color = {...} end
        function item:SetReverseFill(value) staticOnly(); self.reverse = value end
        function item:SetMinMaxValues(minimum, maximum)
            if env.setterError then error("native setter rejected value") end
            self.minimum, self.maximum = minimum, maximum
            self.nativeMinimum, self.nativeMaximum = native(minimum), native(maximum)
        end
        function item:SetValue(value)
            if env.setterError then error("native setter rejected value") end
            self.value, self.nativeValue = value, native(value)
        end
        function item:GetStatusBarTexture() return self.fill end
        function item:GetMinMaxValues() error("health ranges must not be read in Lua") end
        function item:GetValue() error("health must not be read in Lua") end
        function item:ClearAllPoints() staticOnly(); self.points = {}; self.allPoints = nil end
        function item:SetPoint(...) staticOnly(); self.points[#self.points + 1] = {...} end
        function item:SetAllPoints(value) staticOnly(); self.allPoints = value end
        function item:SetSize(width, height) staticOnly(); self.width, self.height = width, height end
        function item:GetWidth()
            assert(self.kind ~= "Texture", "never read native fill width")
            return self.width
        end
        function item:GetHeight()
            assert(self.kind ~= "Texture", "never read native fill height")
            return self.height
        end
        function item:GetLeft() error("never inspect native fill position") end
        function item:GetRight() error("never inspect native fill position") end
        function item:Show() self.shown = true end
        function item:Hide() self.shown = false end
        -- Geometry resolution belongs to the simulated native engine, so it
        -- can evaluate status-bar fills without leaking secret ratios to Lua.
        function item:nativeRect()
            if self.bar then
                local x, y, width, height = self.bar:nativeRect()
                local maximum, minimum = self.bar.nativeMaximum, self.bar.nativeMinimum
                local fraction = 0
                if maximum > minimum then
                    fraction = math.max(0, math.min(1, (self.bar.nativeValue - minimum) / (maximum - minimum)))
                end
                local fillWidth = width * fraction
                if self.bar.reverse then x = x + width - fillWidth end
                return x, y, fillWidth, height
            end
            if self.allPoints then return self.allPoints:nativeRect() end
            local x, y, width, height = 0, 0, self.width, self.height
            if self.points[1] then
                local p = self.points[1]
                local rx, ry, rw = p[2]:nativeRect()
                assert(p[3] == "TOPRIGHT")
                x, y = rx + rw + p[4], ry + p[5]
                if p[1] == "TOPRIGHT" then x = x - width end
            end
            return x, y, width, height
        end
        return item
    end
    CreateFrame = function(kind, _, parent)
        staticOnly(); env.created = env.created + 1
        return region(kind, parent)
    end
    CreateUnitHealPredictionCalculator = function()
        staticOnly()
        if env.factoryError then error("calculator not ready") end
        local calculator = {}
        local setters = {"IncomingHealClampMode", "IncomingHealOverflowPercent", "HealAbsorbMode",
            "HealAbsorbClampMode", "DamageAbsorbClampMode"}
        for _, key in ipairs(setters) do
            calculator["Set" .. key] = function(self, value)
                if env.configurationError then error("calculator configuration unavailable") end
                self[key] = value
            end
        end
        function calculator:GetMaximumHealth()
            if env.getterError then error("calculator unavailable") end
            return self.maximum
        end
        function calculator:GetIncomingHeals() return self.total, self.mine, self.others, self.clamped end
        function calculator:GetDamageAbsorbs() return self.absorb, self.clamped end
        function calculator:GetHealAbsorbs() return self.healAbsorb, self.clamped end
        env.calculators[#env.calculators + 1] = calculator
        return calculator
    end
    UnitGetDetailedHealPrediction = function(unit, healer, calculator)
        env.queryCount = env.queryCount + 1
        if env.queryError then error("unit API currently restricted") end
        equal(healer, "player")
        env.lastUnit, env.lastCalculator = unit, calculator
        -- Mimic the documented engine reductions/clamps, not addon math.
        local missing = math.max(0, env.maximum - env.health)
        local total = math.max(0, env.mine + env.others - env.healAbsorb)
        local mine = math.min(env.mine, total)
        local healAbsorb = math.max(0, env.healAbsorb - env.mine - env.others)
        if calculator.IncomingHealClampMode == Enum.UnitIncomingHealClampMode.MissingHealth then
            total = math.min(total, missing)
            mine = math.min(mine, total)
        end
        calculator.maximum, calculator.total = result(env.maximum), result(total)
        calculator.mine, calculator.others = result(mine), result(total - mine)
        calculator.absorb = result(math.min(env.absorb, math.max(0, missing - total)))
        calculator.healAbsorb = result(math.min(healAbsorb, env.health))
        calculator.clamped = secret(true)
    end
    UnitHealth, UnitHealthMax, UnitGetIncomingHeals, UnitGetTotalAbsorbs,
        UnitGetTotalHealAbsorbs, CompactUnitFrame_UpdateHealPrediction = forbidden, forbidden,
        forbidden, forbidden, forbidden, forbidden
    local ns = {active = true}
    assert(loadfile("Healy/IncomingHeals.lua"))("Healy", ns)
    local health = region("StatusBar")
    health:SetStatusBarTexture("native-health")
    health.fill:SetDrawLayer("BORDER", 0)
    health:SetMinMaxValues(0, env.maximum)
    health:SetValue(env.health)
    local card = {healthBar = health, healyUnit = "party1", displayedUnit = "party1",
        statusText = {layer = "ARTWORK", sublevel = 0}, healthLabel = {layer = "OVERLAY", sublevel = 0}}
    function card:GetFrameLevel() return 4 end
    local legacy = {"myHealPrediction", "otherHealPrediction", "totalAbsorb", "totalAbsorbOverlay",
        "overAbsorbGlow", "myHealAbsorb", "myHealAbsorbOverlay", "myHealAbsorbLeftShadow",
        "myHealAbsorbRightShadow", "overHealAbsorbGlow", "TotalAbsorbLeftShadow"}
    for _, key in ipairs(legacy) do card[key] = region("Texture") end
    function env:create() self.widget = ns.CreateIncomingHeals(card); return self.widget end
    function env:layout() ns.LayoutIncomingHeals(card) end
    function env:refresh() ns.RefreshIncomingHeals(card) end
    function env:setHealth(value)
        self.health = value
        health.nativeValue = value
    end
    function env:visibleFill(bar)
        local x, y, width, height = bar.fill:nativeRect()
        local cx, cy, cw, ch = self.widget.clip:nativeRect()
        return math.max(cx, x), math.max(cy, y),
            math.max(0, math.min(cx + cw, x + width) - math.max(cx, x)),
            math.max(0, math.min(cy + ch, y + height) - math.max(cy, y))
    end
    env.card, env.secret, env.legacy = card, secret, legacy
    return ns, env
end

test("creation is pooled, noninteractive and suppresses every legacy prediction region", function()
    local ns, env = setup()
    local widget = env:create()
    equal(env.created, 5); equal(#env.calculators, 1)
    equal(widget.clip.parent, env.card.healthBar)
    equal(widget.clip:GetFrameLevel(), env.card:GetFrameLevel())
    equal(widget.clip.clips, true); equal(widget.clip.mouse, false); equal(widget.clip.shown, false)
    for _, key in ipairs({"mine", "others", "absorb", "healAbsorb"}) do
        equal(widget[key].parent, widget.clip); equal(widget[key].mouse, false)
        equal(widget[key].texture, "Interface\\Buttons\\WHITE8X8")
        equal(widget[key]:GetFrameLevel(), env.card:GetFrameLevel())
        equal(widget[key].fill.layer, "BORDER"); equal(widget[key].fill.sublevel, 5)
    end
    for _, key in ipairs(env.legacy) do equal(env.card[key].shown, false) end
    same(ns.CreateIncomingHeals(env.card), widget)
    equal(env.created, 5); equal(#env.calculators, 1)
    equal(widget.mine.color[2], 1); equal(widget.absorb.color[3], 1)
    equal(widget.healAbsorb.reverse, true)
end)

test("prediction fills share the native level and render above health but below both labels", function()
    local _, env = setup()
    local w = env:create()
    local order = {BACKGROUND = 0, BORDER = 1, ARTWORK = 2, OVERLAY = 3}
    local healthFill = env.card.healthBar.fill
    equal(env.card.healthBar:GetFrameLevel(), env.card:GetFrameLevel())
    equal(w.clip:GetFrameLevel(), env.card:GetFrameLevel())
    for _, key in ipairs({"mine", "others", "absorb", "healAbsorb"}) do
        local bar = w[key]
        equal(bar:GetFrameLevel(), env.card:GetFrameLevel())
        equal(bar.fill.layer, healthFill.layer)
        assert(bar.fill.sublevel > healthFill.sublevel)
        assert(order[bar.fill.layer] < order[env.card.statusText.layer])
        assert(order[bar.fill.layer] < order[env.card.healthLabel.layer])
    end
end)

test("native calculator performs missing-health clamps and mutual heal-absorb reductions", function()
    local _, env = setup()
    local calculator = env:create().calculator
    equal(calculator.IncomingHealClampMode, Enum.UnitIncomingHealClampMode.MissingHealth)
    equal(calculator.IncomingHealOverflowPercent, 1)
    equal(calculator.HealAbsorbMode, Enum.UnitHealAbsorbMode.ReducedByIncomingHeals)
    equal(calculator.HealAbsorbClampMode, Enum.UnitHealAbsorbClampMode.CurrentHealth)
    equal(calculator.DamageAbsorbClampMode, Enum.UnitDamageAbsorbClampMode.MissingHealth)
end)

test("sequential fills follow native health and fit inside the actual health bar", function()
    local _, env = setup()
    local w = env:create(); env:layout(); env:refresh()
    equal(w.clip.allPoints, env.card.healthBar)
    equal(w.mine.points[1][2], env.card.healthBar.fill)
    equal(w.others.points[1][2], w.mine.fill)
    equal(w.absorb.points[1][2], w.others.fill)
    equal(w.healAbsorb.points[1][1], "TOPRIGHT")
    equal(w.healAbsorb.points[1][2], env.card.healthBar.fill)
    local x, y, width, height = env:visibleFill(w.mine)
    assert(math.abs(x - 112.8) < 0.000001); equal(y, 0)
    assert(math.abs(width - 28.2) < 0.000001); equal(height, 18)
    local ox, _, ow = env:visibleFill(w.others)
    assert(math.abs(ox - 141) < 0.000001); assert(math.abs(ow - 18.8) < 0.000001)
    local ax, _, aw = env:visibleFill(w.absorb)
    assert(math.abs(ax - 159.8) < 0.000001); assert(math.abs(aw - 28.2) < 0.000001)
    equal(w.clip.shown, true)
end)

test("secret maxima, incoming heals, shields and clamp flags reach native setters unchanged", function()
    local _, env = setup({secretNumbers = true})
    local w = env:create(); env:layout()
    env.combat = true; env:refresh()
    for key, calcKey in pairs({mine = "mine", others = "others", absorb = "absorb", healAbsorb = "healAbsorb"}) do
        same(w[key].maximum, w.calculator.maximum)
        same(w[key].value, w.calculator[calcKey])
    end
    equal(env.numericInspections, 0)
    equal(env.queryCount, 1); equal(w.clip.shown, true)
    local x, _, width = env:visibleFill(w.mine)
    assert(math.abs(x - 112.8) < 0.000001); assert(math.abs(width - 28.2) < 0.000001)
end)

test("combat refresh changes only native values and visibility without recreating or anchoring", function()
    local ns, env = setup({secretNumbers = true})
    local w = env:create(); env:layout(); env:refresh()
    local created, calculators = env.created, #env.calculators
    env.combat = true; env.mine, env.others = 250, 50
    env:refresh(); env:layout(); same(ns.CreateIncomingHeals(env.card), w)
    equal(w.mine.nativeValue, 250); equal(w.others.nativeValue, 50)
    equal(env.created, created); equal(#env.calculators, calculators)
    equal(w.clip.shown, true)
end)

test("zero incoming values clear all old fills through native setters without Lua branching", function()
    local _, env = setup({secretNumbers = true})
    local w = env:create(); env:layout(); env:refresh()
    env.mine, env.others, env.absorb, env.healAbsorb = 0, 0, 0, 0
    env:refresh()
    for _, key in ipairs({"mine", "others", "absorb", "healAbsorb"}) do
        same(w[key].value, w.calculator[key]); equal(w[key].nativeValue, 0)
        local _, _, width = env:visibleFill(w[key]); equal(width, 0)
    end
    equal(env.numericInspections, 0)
end)

test("overhealing is clipped by native clamping and full-health shields never protrude", function()
    local _, env = setup({secretNumbers = true})
    local w = env:create(); env:layout()
    env:setHealth(900); env.mine, env.others, env.absorb = 800, 700, 900
    env:refresh()
    equal(w.mine.nativeValue, 100); equal(w.others.nativeValue, 0); equal(w.absorb.nativeValue, 0)
    local x, _, width = env:visibleFill(w.mine)
    assert(math.abs(x + width - env.width) < 0.000001)
    env:setHealth(1000); env:refresh()
    for _, key in ipairs({"mine", "others", "absorb"}) do
        local _, _, visibleWidth = env:visibleFill(w[key]); equal(visibleWidth, 0)
    end
end)

test("remaining heal absorption fills leftwards from health instead of healing past it", function()
    local _, env = setup({secretNumbers = true})
    local w = env:create(); env:layout()
    env.mine, env.others, env.healAbsorb, env.absorb = 50, 50, 250, 0
    env:refresh()
    equal(w.mine.nativeValue, 0); equal(w.others.nativeValue, 0); equal(w.healAbsorb.nativeValue, 150)
    local x, _, width = env:visibleFill(w.healAbsorb)
    assert(math.abs(x - 84.6) < 0.000001); assert(math.abs(width - 28.2) < 0.000001)
    env.healAbsorb = 5000; env:refresh()
    local hx, _, hw = env:visibleFill(w.healAbsorb)
    assert(math.abs(hx) < 0.000001); assert(math.abs(hw - 112.8) < 0.000001)
end)

test("resizing uses static bar dimensions once and keeps native anchors stable", function()
    local _, env = setup()
    local w = env:create(); env:layout()
    for _, size in ipairs({{128, 14}, {308, 54}, {188, 18}}) do
        env.card.healthBar:SetSize(size[1], size[2]); env:layout()
        for _, key in ipairs({"mine", "others", "absorb", "healAbsorb"}) do
            equal(w[key].width, size[1]); equal(w[key].height, size[2]); equal(#w[key].points, 1)
        end
    end
    equal(env.created, 5)
end)

test("displayed vehicle units and recycled raid units use their own fresh calculator snapshot", function()
    local _, env = setup()
    local w = env:create(); env:layout(); env:refresh()
    env.card.displayedUnit = "vehicle"; env.mine = 20; env:refresh()
    equal(env.lastUnit, "vehicle"); equal(w.mine.nativeValue, 20)
    env.card.displayedUnit = "raid17"; env.mine = 30; env:refresh()
    equal(env.lastUnit, "raid17"); equal(w.mine.nativeValue, 30)
    env.card.displayedUnit = nil; env:refresh()
    equal(env.lastUnit, "party1")
end)

test("disabled and unreadable unit states hide stale data without querying the engine", function()
    for _, mode in ipairs({"inactive", "secretDisplayed", "secretFallback", "empty", "bad"}) do
        local ns, env = setup()
        local w = env:create(); env:layout(); env:refresh()
        if mode == "inactive" then ns.active = false
        elseif mode == "secretDisplayed" then env.card.displayedUnit = env.secret("party1")
        elseif mode == "secretFallback" then env.card.displayedUnit = nil; env.card.healyUnit = env.secret("party1")
        elseif mode == "empty" then env.card.displayedUnit = ""
        else env.card.displayedUnit = {} end
        env:refresh(); equal(w.clip.shown, false); equal(env.queryCount, 1)
    end
end)

test("failed API, getter and setter calls clear the display and recover on the next refresh", function()
    for _, key in ipairs({"queryError", "getterError", "setterError"}) do
        local _, env = setup()
        local w = env:create(); env:layout(); env:refresh()
        env[key] = true; env:refresh(); equal(w.clip.shown, false)
        env[key] = false; env:refresh(); equal(w.clip.shown, true)
    end
    local _, env = setup()
    local w = env:create(); env:layout(); env:refresh()
    local query = UnitGetDetailedHealPrediction
    UnitGetDetailedHealPrediction = nil
    env:refresh(); equal(w.clip.shown, false)
    UnitGetDetailedHealPrediction = query
    env:refresh(); equal(w.clip.shown, true)
end)

test("late APIs and combat creation wait without allocating partial UI", function()
    for _, mode in ipairs({"combat", "factory", "configuration", "missingFactory", "missingEnum"}) do
        local ns, env = setup()
        local factory, enums = CreateUnitHealPredictionCalculator, Enum
        if mode == "combat" then env.combat = true
        elseif mode == "factory" then env.factoryError = true
        elseif mode == "configuration" then env.configurationError = true
        elseif mode == "missingFactory" then CreateUnitHealPredictionCalculator = nil
        else Enum = nil end
        equal(env:create(), nil); equal(env.created, 0)
        ns.LayoutIncomingHeals(env.card); ns.RefreshIncomingHeals(env.card)
        equal(env.queryCount, 0)
        env.combat, env.factoryError, env.configurationError = false, false, false
        CreateUnitHealPredictionCalculator, Enum = factory, enums
        assert(env:create()); equal(env.created, 5)
    end
end)

test("incoming native healing is independent of HoT estimation and class-specific options", function()
    local ns, env = setup()
    ns.db = {hotPrediction = false, healMarkers = false}
    ns.GetClassSpells = function() return {hasPeriodicHealing = false} end
    local w = env:create(); env:layout(); env:refresh()
    equal(w.clip.shown, true); equal(w.mine.nativeValue, 150)
end)

print(string.format("Incoming heals: %d passed, %d failed", passed, failed))
assert(failed == 0, "incoming heals tests failed")
