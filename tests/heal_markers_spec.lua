local passed, failed = 0, 0
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup()
    local env = {maximum = 1000, secret = {}, dead = false, connected = true, created = 0,
        means = {[5185] = 100, [774] = 300}}
    InCombatLockdown = function() return env.combat == true end
    issecretvalue = function(value) return env.secret[value] == true end
    UnitHealth = function() error("health must not be read for threshold placement") end
    UnitHealthMax = function() return env.maximum end
    UnitIsDeadOrGhost = function() return env.dead end
    UnitIsConnected = function() return env.connected end
    local function region(parent)
        local item = {parent = parent, points = {}, shown = true}
        function item:EnableMouse(value) assert(not env.combat); self.mouse = value end
        function item:SetAllPoints(value) assert(not env.combat); self.relative = value end
        function item:SetClipsChildren(value) assert(not env.combat); self.clips = value end
        function item:SetStatusBarTexture(value)
            assert(not env.combat); self.fill = region(self); self.texture = value
        end
        function item:GetStatusBarTexture() return self.fill end
        function item:SetStatusBarColor(...) self.color = {...} end
        function item:SetReverseFill(value) assert(not env.combat); self.reverse = value end
        function item:SetMinMaxValues(minimum, maximum)
            if env.setterError then error("native setter unavailable") end
            self.minimum, self.maximum = minimum, maximum
        end
        function item:SetValue(value) self.value = value end
        function item:SetPoint(...) assert(not env.combat); self.points[#self.points + 1] = {...} end
        function item:SetSize(width, height) assert(not env.combat); self.width, self.height = width, height end
        function item:SetWidth(width) assert(not env.combat); self.width = width end
        function item:SetColorTexture(...) self.color = {...} end
        function item:SetTexture(value) self.texture = value end
        function item:CreateTexture() assert(not env.combat); return region(self) end
        function item:Show() self.shown = true end
        function item:Hide() self.shown = false end
        return item
    end
    CreateFrame = function(_, _, parent)
        assert(not env.combat, "marker creation must wait for combat end")
        env.created = env.created + 1
        return region(parent)
    end
    local ns = {active = true, db = {healMarkers = true}, toolbarHeals = {
        {spellID = 5185, icon = 1}, {spellID = 774, icon = 2}, {spellID = 8936, icon = 3}},
        GetAverageHeal = function(id) return env.means[id] end}
    assert(loadfile("Healy/HealMarkers.lua"))("Healy", ns)
    local card = {healyUnit = "party1", displayedUnit = "party1", healthBar = region()}
    ns.CreateHealMarkers(card)
    ns.RefreshHealMarkers(card)
    env.card, env.widget = card, card.healyHealMarkers
    function env:refresh() ns.RefreshHealMarkers(card) end
    return ns, env
end

test("each learned toolbar spell gets a reverse native fill and a noninteractive clipped icon", function()
    local ns, env = setup()
    equal(env.widget.clip.relative, env.card.healthBar)
    equal(env.widget.clip.mouse, false); equal(env.widget.clip.clips, true)
    equal(#env.widget.markers, 3)
    for index, marker in ipairs(env.widget.markers) do
        equal(marker.bar.reverse, true); equal(marker.bar.mouse, false)
        equal(marker.bar.relative, env.widget.clip)
        equal(marker.icon.points[1][2], marker.bar.fill)
        equal(marker.icon.points[1][3], "TOPLEFT")
        equal(marker.bar.shown, index < 3)
    end
    equal(env.widget.markers[1].bar.value, 100)
    equal(env.widget.markers[1].bar.maximum, 1000)
    equal(env.widget.markers[2].bar.value, 300)
    equal(env.widget.markers[2].icon.texture, 2)
    local count = env.created
    ns.CreateHealMarkers(env.card)
    equal(env.created, count)
end)

test("secret maximum health is forwarded without arithmetic and combat updates never change anchors", function()
    local _, env = setup()
    local token = {}; env.secret[token] = true
    env.maximum, env.combat = token, true
    local count = env.created
    env.means[5185] = 200
    env:refresh()
    equal(env.widget.markers[1].bar.maximum, token)
    equal(env.widget.markers[1].bar.value, 200)
    equal(env.widget.markers[1].bar.shown, true)
    equal(env.created, count)
end)

test("unknown, removed and disabled spells hide their previous markers", function()
    local ns, env = setup()
    env.means[5185] = nil
    env:refresh(); equal(env.widget.markers[1].bar.shown, false)
    table.remove(ns.toolbarHeals, 2)
    env:refresh(); equal(env.widget.markers[2].bar.shown, false)
    ns.db.healMarkers = false
    env:refresh()
    for _, marker in ipairs(env.widget.markers) do equal(marker.bar.shown, false) end
end)

test("new toolbar entries wait for combat end and pooled markers are reused", function()
    local ns, env = setup()
    ns.toolbarHeals[4] = {spellID = 5186, icon = 4}; env.means[5186] = 200
    env.combat = true; env:refresh()
    equal(#env.widget.markers, 3)
    env.combat = false; env:refresh()
    equal(#env.widget.markers, 4)
    equal(env.widget.markers[4].bar.shown, true)
    local count = env.created
    env:refresh(); equal(env.created, count)
end)

test("hidden raid cards are prepared before entering combat for the first time", function()
    local ns, env = setup()
    local raid = {healthBar = env.card.healthBar, healyUnit = "raid1", displayedUnit = "raid1"}
    ns.CreateHealMarkers(raid)
    ns.cards = {env.card, raid}
    ns.toolbarHeals[4] = {spellID = 5186, icon = 4}; env.means[5186] = 250
    ns.PrepareHealMarkers()
    equal(#raid.healyHealMarkers.markers, 4)
    env.combat = true
    ns.RefreshHealMarkers(raid)
    equal(raid.healyHealMarkers.markers[4].bar.shown, true)
    equal(raid.healyHealMarkers.markers[4].bar.value, 250)
end)

test("dead, offline, vehicle and unreadable unit states hide thresholds", function()
    for _, condition in ipairs({"dead", "offline", "vehicle", "secretUnit", "secretDead", "missingQuery"}) do
        local _, env = setup()
        local token = {}; env.secret[token] = true
        if condition == "dead" then env.dead = true
        elseif condition == "offline" then env.connected = false
        elseif condition == "vehicle" then env.card.displayedUnit = "vehicle"
        elseif condition == "secretUnit" then env.card.healyUnit = token
        elseif condition == "secretDead" then env.dead = token
        else UnitIsDeadOrGhost = nil end
        env:refresh()
        for _, marker in ipairs(env.widget.markers) do equal(marker.bar.shown, false) end
    end
end)

test("invalid maximum health or rejected native setters hide previous markers", function()
    for _, maximum in ipairs({0, -1, 0/0, math.huge, "bad"}) do
        local _, env = setup()
        env.maximum = maximum
        env:refresh(); equal(env.widget.markers[1].bar.shown, false)
    end
    local _, env = setup()
    env.setterError = true
    env:refresh(); equal(env.widget.markers[1].bar.shown, false)
end)

print(string.format("Heal markers: %d passed, %d failed", passed, failed))
assert(failed == 0, "heal markers tests failed")
