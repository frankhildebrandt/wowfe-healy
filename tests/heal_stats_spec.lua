local passed, failed = 0, 0
local function equal(actual, expected)
    assert(actual == expected, "expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup(saved, guid, internal)
    local env = {now = 100, secret = {}, slots = {[1] = {"spell", 5185},
        [2] = {"spell", 774}, [3] = {"macro", 1}, [4] = {"spell", 5186}}, macros = {[1] = 8936}}
    InCombatLockdown = function() return env.combat == true end
    GetTime = function() return env.now end
    UnitGUID = function() assert(not env.combat); return guid or "player-guid" end
    issecretvalue = function(value) return env.secret[value] == true end
    MAX_ACTION_BUTTONS = 12
    GetActionInfo = function(slot)
        assert(not env.combat, "action slots read during combat")
        return unpack(env.slots[slot] or {})
    end
    GetMacroSpell = function(id) return env.macros[id] end
    C_ActionBar = nil
    C_Spell = {GetSpellTexture = function(id) return id + 10000 end}
    C_CombatLog = {IsCombatLogRestricted = function() return env.restricted or false end}
    C_CombatLogInternal, CombatLogGetCurrentEventInfo = nil, nil
    local function reader()
        env.reads = (env.reads or 0) + 1
        if env.readerError then error("restricted") end
        return unpack(env.log)
    end
    if internal then C_CombatLogInternal = {GetCurrentEventInfo = reader}
    else C_CombatLog.GetCurrentEventInfo = reader end
    CreateFrame = function()
        local frame = {registered = {}, scripts = {}}
        function frame:RegisterEvent(event) self.registered[event] = true end
        function frame:SetScript(event, callback) self.scripts[event] = callback end
        env.frame = frame
        return frame
    end
    local ns = {active = true, db = saved or {}, periodicSpells = {[774] = "rejuvenation", [8936] = "regrowth"}}
    assert(loadfile("Healy/HealStats.lua"))("Healy", ns)
    ns.UpdateHealStats()
    function env:event(kind, spellID, amount, target, source, overheal)
        self.log = {self.now, kind, false, source or "player-guid", "Player", 0, 0,
            target or "friend", "Friend", 0, 0, spellID or 5185, "Heal", 1, amount or 0, overheal or 0, 0, false}
        env.frame.scripts.OnEvent(env.frame, internal and "COMBAT_LOG_EVENT_INTERNAL_UNFILTERED"
            or "COMBAT_LOG_EVENT_UNFILTERED")
    end
    function env:cast(amount, spellID, target)
        self:event("SPELL_CAST_SUCCESS", spellID, nil, target)
        self:event("SPELL_HEAL", spellID, amount, target)
    end
    function env:advance(seconds)
        self.now = self.now + seconds
        ns.UpdateHealStats()
    end
    return ns, env
end

test("toolbar discovers distinct exact ranks and resolves macros without combat reads", function()
    local ns, env = setup()
    equal(#ns.toolbarHeals, 4)
    equal(ns.toolbarHeals[3].spellID, 8936)
    env.slots[5] = {"spell", 5185}
    env.slots[6] = {"item", 111}
    env:advance(1)
    equal(#ns.toolbarHeals, 4)
    env.combat = true
    env:advance(2)
    equal(#ns.toolbarHeals, 4)
end)

test("current actionbar API resolves macros even without the legacy macro getter", function()
    local ns, env = setup()
    GetMacroSpell = nil
    C_ActionBar = {GetSpell = function(slot)
        equal(slot, 3)
        return 8936
    end}
    env:advance(1)
    equal(ns.toolbarHeals[3].spellID, 8936)
    local token = {}; env.secret[token] = true
    C_ActionBar.GetSpell = function() return token end
    env:advance(1)
    equal(#ns.toolbarHeals, 3)
end)

test("average uses whole own casts, total logged healing and separate ranks", function()
    local ns, env = setup()
    env:event("SPELL_HEAL", 5185, 9999) -- No correlated cast.
    env:cast(100)
    env:event("SPELL_CAST_SUCCESS", 5185, nil, "friend", "other-player")
    env:event("SPELL_HEAL", 5185, 9999, "friend", "other-player")
    env:advance(5)
    equal(ns.GetAverageHeal(5185), 100)
    env:event("SPELL_CAST_SUCCESS", 5185)
    env:event("SPELL_HEAL", 5185, 300, nil, nil, 200) -- amount includes overheal already.
    env:advance(5)
    local mean, count = ns.GetAverageHeal(5185)
    equal(mean, 200); equal(count, 2)
    env:cast(800, 5186)
    env:advance(5)
    equal(ns.GetAverageHeal(5186), 800)
    equal(ns.GetAverageHeal(5185), 200)
end)

test("HoTs aggregate ticks per target and include a mixed spell's direct heal", function()
    local ns, env = setup()
    env:event("SPELL_CAST_SUCCESS", 774)
    env:event("SPELL_PERIODIC_HEAL", 774, 30)
    env:event("SPELL_CAST_SUCCESS", 774, nil, "second")
    env:event("SPELL_PERIODIC_HEAL", 774, 50, "second")
    env:advance(3)
    env:event("SPELL_PERIODIC_HEAL", 774, 30)
    equal(ns.GetAverageHeal(774), nil)
    env:event("SPELL_AURA_REMOVED", 774)
    equal(ns.GetAverageHeal(774), 60)
    env:event("SPELL_AURA_REMOVED", 774, nil, "second")
    local mean, count = ns.GetAverageHeal(774)
    equal(mean, 55); equal(count, 2)
    env:cast(100, 8936)
    env:event("SPELL_PERIODIC_HEAL", 8936, 40)
    env:event("SPELL_PERIODIC_HEAL", 8936, 40)
    env:event("SPELL_AURA_REMOVED", 8936)
    equal(ns.GetAverageHeal(8936), 180)
end)

test("early HoT refresh records actual delivered healing and starts a fresh application", function()
    local ns, env = setup()
    env:event("SPELL_CAST_SUCCESS", 774)
    env:event("SPELL_PERIODIC_HEAL", 774, 30)
    env:event("SPELL_CAST_SUCCESS", 774)
    equal(ns.GetAverageHeal(774), 30)
    env:event("SPELL_PERIODIC_HEAL", 774, 60)
    env:event("SPELL_AURA_REMOVED", 774)
    equal(ns.GetAverageHeal(774), 45)
end)

test("group and channeled casts average whole per-recipient totals, not group totals or ticks", function()
    local ns, env = setup()
    env:event("SPELL_CAST_SUCCESS", 5185)
    env:event("SPELL_HEAL", 5185, 100)
    env:event("SPELL_HEAL", 5185, 50, "second")
    env:advance(3)
    env:event("SPELL_PERIODIC_HEAL", 5185, 100)
    env:event("SPELL_PERIODIC_HEAL", 5185, 50, "second")
    env:advance(5)
    local mean, count = ns.GetAverageHeal(5185)
    equal(mean, 150); equal(count, 2)
end)

test("samples persist per character and corrupt records do not render or poison new means", function()
    local saved = {}
    local ns, env = setup(saved)
    env:cast(125); env:advance(5)
    ns, env = setup(saved)
    equal(ns.GetAverageHeal(5185), 125)
    local other = setup(saved, "another-guid")
    equal(other.GetAverageHeal(5185), nil)
    saved.healSamples["player-guid"].spells[5185] = {mean = math.huge, count = 0}
    ns, env = setup(saved)
    equal(ns.GetAverageHeal(5185), nil)
    env:cast(75); env:advance(5)
    equal(ns.GetAverageHeal(5185), 75)
end)

test("restrictions, unreadable amounts and reader failures discard incomplete measurements", function()
    for _, condition in ipairs({"restricted", "secret", "error", "secretRestriction"}) do
        local ns, env = setup()
        env:cast(100)
        if condition == "restricted" then env.restricted = true
        elseif condition == "secretRestriction" then
            local token = {}; env.secret[token] = true; env.restricted = token
        elseif condition == "secret" then
            local token = {}; env.secret[token] = true
            env:event("SPELL_HEAL", 5185, token)
        else env.readerError = true; env:event("SPELL_HEAL", 5185, 10) end
        env:advance(5)
        env.restricted, env.readerError = false, false
        env:advance(5)
        equal(ns.GetAverageHeal(5185), nil)
    end
end)

test("disabled tracking, unavailable log API and untracked actions never learn", function()
    local ns, env = setup()
    ns.db.healMarkers = false
    env:cast(100); env:advance(5)
    equal(ns.GetAverageHeal(5185), nil)
    ns.db.healMarkers = true
    env:cast(100, 123456); env:advance(5)
    equal(ns.GetAverageHeal(123456), nil)
    C_CombatLog.GetCurrentEventInfo = nil
    ns.UpdateHealStats()
    equal(ns.GetAverageHeal(5185), nil)
end)

test("toolbar changes remove old spells and resolve a macro's changed spell", function()
    local ns, env = setup()
    env.slots[1], env.macros[1] = nil, 5186
    env.frame.scripts.OnEvent(env.frame, "UPDATE_MACROS")
    ns.UpdateHealStats()
    equal(#ns.toolbarHeals, 2)
    equal(ns.toolbarHeals[1].spellID, 774)
    equal(ns.toolbarHeals[2].spellID, 5186)
end)

test("gear and talent changes reset stale healing while world transitions discard only pending casts", function()
    for _, event in ipairs({"PLAYER_EQUIPMENT_CHANGED", "PLAYER_TALENT_UPDATE"}) do
        local ns, env = setup()
        env:cast(100); env:advance(5)
        ns.HandleHealStatsEvent(event)
        equal(ns.GetAverageHeal(5185), nil)
    end
    local ns, env = setup()
    env:cast(100); env:advance(5)
    env:cast(900)
    ns.HandleHealStatsEvent("PLAYER_ENTERING_WORLD")
    env:advance(5)
    equal(ns.GetAverageHeal(5185), 100)
end)

test("a missing HoT end is discarded and the public internal callback is supported", function()
    local ns, env = setup(nil, nil, true)
    equal(env.frame.registered.COMBAT_LOG_EVENT_INTERNAL_UNFILTERED, true)
    env:cast(100); env:advance(5)
    equal(ns.GetAverageHeal(5185), 100)
    env:event("SPELL_CAST_SUCCESS", 774)
    env:event("SPELL_PERIODIC_HEAL", 774, 20)
    env:advance(121)
    equal(ns.GetAverageHeal(774), nil)
end)

print(string.format("Heal stats: %d passed, %d failed", passed, failed))
assert(failed == 0, "heal stats tests failed")
