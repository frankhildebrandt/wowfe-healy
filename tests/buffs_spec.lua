-- Run from the repository root with Lua 5.1 (or the project's test runner).
local passed = 0
local failed = 0

local function equal(actual, expected, context)
    if actual ~= expected then
        error((context or "value") .. ": expected " .. tostring(expected)
            .. ", got " .. tostring(actual), 2)
    end
end

local function statesEqual(actual, mark, thorns)
    equal(actual.mark, mark, "Mark / Gift state")
    equal(actual.thorns, thorns, "Thorns state")
end

local function listEqual(actual, expected)
    equal(#actual, #expected, "missing-buff count")
    for index, value in ipairs(expected) do
        equal(actual[index], value, "missing buff " .. index)
    end
end

local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then
        passed = passed + 1
        print("PASS " .. name)
    else
        failed = failed + 1
        print("FAIL " .. name .. ": " .. tostring(message))
    end
end

local function setup(class)
    local env = {
        auras = {},
        known = {[1126] = true, [467] = true},
        exists = true,
        visible = true,
        connected = true,
        dead = false,
        combat = false,
        globalSecret = false,
        role = "TANK",
        class = class or "DRUID",
        powerType = 0,
        powerQueries = 0,
        queries = 0,
        secretValues = {},
        inaccessibleTables = {},
    }

    function env:secret()
        local value = {}
        self.secretValues[value] = true
        return value
    end

    issecretvalue = function(value)
        return env.secretValues[value] == true
    end
    canaccesstable = function(value)
        return not env.inaccessibleTables[value]
    end
    InCombatLockdown = function() return env.combat end
    UnitExists = function() return env.exists end
    UnitIsVisible = function() return env.visible end
    UnitIsConnected = function() return env.connected end
    UnitIsDeadOrGhost = function() return env.dead end
    UnitGroupRolesAssigned = function() return env.role end
    UnitClass = function() return "Testklasse", env.class end
    UnitPowerType = function(unit)
        equal(unit, "party1", "power-query unit")
        env.powerQueries = env.powerQueries + 1
        return env.powerType
    end
    Enum = {PowerType = {Mana = 0}}
    IsPlayerSpell = nil
    C_SpellBook = {IsSpellKnown = function(spellID) return env.known[spellID] == true end}
    C_Secrets = {
        ShouldAurasBeSecret = function() return env.globalSecret end,
        ShouldUnitAuraIndexBeSecret = function(unit, index, filter)
            equal(unit, "party1", "aura-preflight unit")
            equal(filter, "HELPFUL", "aura-preflight filter")
            return env.secretIndex == index
        end,
    }
    C_UnitAuras = {
        GetAuraDataByIndex = function(unit, index, filter)
            equal(unit, "party1", "aura-query unit")
            equal(filter, "HELPFUL", "aura-query filter")
            env.queries = env.queries + 1
            return env.auras[index]
        end,
    }

    local ns = {}
    assert(loadfile("Healy/Spells.lua"))("Healy", ns)
    assert(loadfile("Healy/Buffs.lua"))("Healy", ns)
    ns.UpdateKnownBuffs()
    return ns, env
end

test("modern spellbook recognizes learned buffs without the deprecated global", function()
    local ns, env = setup()
    IsPlayerSpell = nil
    C_SpellBook = {IsSpellKnown = function(id) return env.known[id] == true end}
    ns.UpdateKnownBuffs()
    equal(ns.knownBuffs.mark, true)
    equal(ns.knownBuffs.thorns, true)
end)

test("modern spellbook false, secret and failures do not fall back to legacy guesses", function()
    for _, mode in ipairs({"false", "secret", "error"}) do
        local ns, env = setup()
        local token = env:secret()
        C_SpellBook = {IsSpellKnown = function()
            if mode == "error" then error("not available") end
            if mode == "secret" then return token end
            return false
        end}
        local legacyCalls = 0
        IsPlayerSpell = function() legacyCalls = legacyCalls + 1; return true end
        ns.UpdateKnownBuffs()
        equal(next(ns.knownBuffs), nil, mode)
        equal(legacyCalls, 0, "modern result must not trigger the legacy fallback")
    end
end)

test("an empty, completely readable aura list means both buffs are missing", function()
    local ns, env = setup()
    statesEqual(ns.ReadBuffs("party1"), "missing", "missing")
    equal(env.queries, 1)
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "tank"}),
        {"mark", "thorns"})
end)

test("every Mark rank and both Gift ranks satisfy the same buff requirement", function()
    local ns, env = setup()
    for _, spellID in ipairs({1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850}) do
        env.auras = {{spellId = spellID}}
        statesEqual(ns.ReadBuffs("party1"), "present", "missing")
        listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "off"}), {})
    end
end)

test("every Thorns rank is recognized among unrelated auras", function()
    local ns, env = setup()
    for _, spellID in ipairs({467, 782, 1075, 8914, 9756, 9910}) do
        env.auras = {{spellId = 123456}, {spellId = spellID}, {spellId = 21850}}
        statesEqual(ns.ReadBuffs("party1"), "present", "present")
    end
end)

test("irrelevant buffs cannot hide a missing druid buff", function()
    local ns, env = setup()
    env.auras = {{spellId = 774}, {spellId = 8936}, {spellId = 123456}}
    statesEqual(ns.ReadBuffs("party1"), "missing", "missing")
end)

for _, status in ipairs({"invisible", "offline", "dead", "nonexistent"}) do
    test(status .. " units have unknown buff status and are never queried", function()
        local ns, env = setup()
        if status == "invisible" then env.visible = false end
        if status == "offline" then env.connected = false end
        if status == "dead" then env.dead = true end
        if status == "nonexistent" then env.exists = false end
        local states = ns.ReadBuffs("party1")
        statesEqual(states, "unknown", "unknown")
        equal(env.queries, 0)
        listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {})
    end)
end

test("combat prevents aura access and missing-buff reminders", function()
    local ns, env = setup()
    env.combat = true
    equal(ns.CanCheckBuffs(), false)
    local states = ns.ReadBuffs("party1")
    statesEqual(states, "unknown", "unknown")
    equal(env.queries, 0)
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {})
end)

for _, dependency in ipairs({"secrets", "global-preflight", "index-preflight", "auras", "aura-query"}) do
    test("missing " .. dependency .. " API fails closed", function()
        local ns, env = setup()
        if dependency == "secrets" then C_Secrets = nil end
        if dependency == "global-preflight" then C_Secrets.ShouldAurasBeSecret = nil end
        if dependency == "index-preflight" then C_Secrets.ShouldUnitAuraIndexBeSecret = nil end
        if dependency == "auras" then C_UnitAuras = nil end
        if dependency == "aura-query" then C_UnitAuras.GetAuraDataByIndex = nil end
        equal(ns.CanCheckBuffs(), false)
        statesEqual(ns.ReadBuffs("party1"), "unknown", "unknown")
        equal(env.queries, 0)
    end)
end

for _, kind in ipairs({"restricted", "secret-return", "error", "nil-return"}) do
    test("global aura preflight " .. kind .. " prevents queries", function()
        local ns, env = setup()
        if kind == "restricted" then env.globalSecret = true end
        if kind == "secret-return" then env.globalSecret = env:secret() end
        if kind == "error" then
            C_Secrets.ShouldAurasBeSecret = function() error("API unavailable") end
        end
        if kind == "nil-return" then C_Secrets.ShouldAurasBeSecret = function() end end
        statesEqual(ns.ReadBuffs("party1"), "unknown", "unknown")
        equal(env.queries, 0)
    end)
end

for _, kind in ipairs({"restricted", "secret-return", "error", "nil-return"}) do
    test("index preflight " .. kind .. " invalidates a partial scan", function()
        local ns, env = setup()
        env.auras = {{spellId = 1126}, {spellId = 467}}
        C_Secrets.ShouldUnitAuraIndexBeSecret = function(_, index)
            if index ~= 2 then return false end
            if kind == "restricted" then return true end
            if kind == "secret-return" then return env:secret() end
            if kind == "error" then error("aura index not accessible") end
        end
        local states = ns.ReadBuffs("party1")
        statesEqual(states, "unknown", "unknown")
        equal(env.queries, 1, "restricted index must not be queried")
        listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {})
    end)
end

test("a secret aura value invalidates the entire scan", function()
    local ns, env = setup()
    env.auras = {{spellId = 21849}, env:secret()}
    statesEqual(ns.ReadBuffs("party1"), "unknown", "unknown")
end)

test("an inaccessible aura table is not indexed", function()
    local ns, env = setup()
    local aura = setmetatable({}, {__index = function() error("secret aura was indexed") end})
    env.inaccessibleTables[aura] = true
    env.auras = {aura}
    statesEqual(ns.ReadBuffs("party1"), "unknown", "unknown")
end)

test("a secret spell ID is not compared or used as a family lookup", function()
    local ns, env = setup()
    env.auras = {{spellId = env:secret()}}
    statesEqual(ns.ReadBuffs("party1"), "unknown", "unknown")
end)

test("malformed aura records cannot establish buff absence", function()
    local ns, env = setup()
    for _, aura in ipairs({false, "invalid aura", {}, {spellId = "1126"}}) do
        env.auras = {aura}
        statesEqual(ns.ReadBuffs("party1"), "unknown", "unknown")
    end
end)

test("an aura query error after a known buff invalidates the partial result", function()
    local ns, env = setup()
    C_UnitAuras.GetAuraDataByIndex = function(_, index)
        env.queries = env.queries + 1
        if index == 1 then return {spellId = 1126} end
        error("aura access denied")
    end
    local states = ns.ReadBuffs("party1")
    statesEqual(states, "unknown", "unknown")
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {})
end)

test("a scan that hits the safety cap stays unknown even if both buffs were seen", function()
    local ns, env = setup()
    C_UnitAuras.GetAuraDataByIndex = function(_, index)
        env.queries = env.queries + 1
        return {spellId = index == 1 and 1126 or 467}
    end
    local states = ns.ReadBuffs("party1")
    statesEqual(states, "unknown", "unknown")
    equal(env.queries, 256)
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {})
end)

test("a complete list terminating at the last allowed index is accepted", function()
    local ns = setup()
    C_UnitAuras.GetAuraDataByIndex = function(_, index)
        if index < 256 then return {spellId = 1126} end
    end
    statesEqual(ns.ReadBuffs("party1"), "present", "missing")
end)

test("invalid and secret unit tokens are not passed to aura APIs", function()
    local ns, env = setup()
    statesEqual(ns.ReadBuffs(nil), "unknown", "unknown")
    statesEqual(ns.ReadBuffs(123), "unknown", "unknown")
    statesEqual(ns.ReadBuffs(env:secret()), "unknown", "unknown")
    equal(env.queries, 0)
end)

test("low-level characters are reminded only about spells they know", function()
    local ns, env = setup()
    env.known = {[1126] = true}
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "all"}), {"mark"})
    env.known = {}
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "all"}), {})
end)

test("learning a higher rank or Gift enables its buff family", function()
    local ns, env = setup()
    env.known = {[21850] = true, [9910] = true}
    ns.UpdateKnownBuffs()
    equal(ns.knownBuffs.mark, true)
    equal(ns.knownBuffs.thorns, true)
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "all"}),
        {"mark", "thorns"})
end)

test("missing spellbook API and secret knowledge results do not enable reminders", function()
    local ns, env = setup()
    C_SpellBook = nil
    IsPlayerSpell = nil
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "all"}), {})
    local secret = env:secret()
    IsPlayerSpell = function() return secret end
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {thorns = "all"}), {})
end)

test("tank-only Thorns requires an explicitly readable tank role", function()
    local ns, env = setup()
    local states = {mark = "present", thorns = "missing"}
    env.role = "TANK"
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "tank"}), {"thorns"})
    for _, role in ipairs({"HEALER", "DAMAGER", "NONE", env:secret()}) do
        env.role = role
        listEqual(ns.GetMissingBuffs("party1", states, {thorns = "tank"}), {})
    end
end)

test("Thorns all ignores role while off suppresses its reminder", function()
    local ns, env = setup()
    local states = {mark = "missing", thorns = "missing"}
    env.role = "HEALER"
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {"mark", "thorns"})
    env.role = env:secret()
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "all"}), {"mark", "thorns"})
    listEqual(ns.GetMissingBuffs("party1", states, {thorns = "off"}), {"mark"})
end)

test("disabling buffs suppresses all reminders", function()
    local ns = setup()
    listEqual(ns.GetMissingBuffs("party1", {mark = "missing", thorns = "missing"},
        {buffs = false, thorns = "all"}), {})
end)

test("unknown is never promoted to missing, including mixed known/unknown states", function()
    local ns = setup()
    listEqual(ns.GetMissingBuffs("party1", {mark = "unknown", thorns = "unknown"},
        {thorns = "all"}), {})
    listEqual(ns.GetMissingBuffs("party1", {mark = "unknown", thorns = "missing"},
        {thorns = "all"}), {"thorns"})
    listEqual(ns.GetMissingBuffs("party1", {mark = "missing", thorns = "unknown"},
        {thorns = "all"}), {"mark"})
end)

local function warningsEqual(actual, expected)
    equal(#actual, #expected, "warning count")
    for index, warning in ipairs(expected) do
        equal(actual[index].key, warning.key, "warning family " .. index)
        equal(actual[index].kind, warning.kind, "warning kind " .. index)
        equal(actual[index].remaining, warning.remaining, "remaining time " .. index)
    end
end

test("a complete scan returns absolute expiry timestamps for each buff family", function()
    local ns, env = setup()
    env.auras = {
        {spellId = 21849, duration = 3600, expirationTime = 1050},
        {spellId = 467, duration = 600, expirationTime = 1030},
        {spellId = 774},
    }
    local states, expirations = ns.ReadBuffs("party1")
    statesEqual(states, "present", "present")
    equal(expirations.mark, 1050)
    equal(expirations.thorns, 1030)
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {thorns = "all"}, 1000), {
        {key = "mark", kind = "expiring", remaining = 50},
        {key = "thorns", kind = "expiring", remaining = 30},
    })
end)

test("duplicate Mark and Gift buffs use the latest expiry in either scan order", function()
    local ns, env = setup()
    local mark = {spellId = 1126, duration = 1800, expirationTime = 1030}
    local gift = {spellId = 21850, duration = 3600, expirationTime = 2000}
    for _, auras in ipairs({{mark, gift}, {gift, mark}}) do
        env.auras = auras
        local states, expirations = ns.ReadBuffs("party1")
        equal(expirations.mark, 2000)
        warningsEqual(ns.GetBuffWarnings("party1", states, expirations,
            {thorns = "off"}, 1000), {})
    end
end)

for _, permanentField in ipairs({"duration", "expirationTime"}) do
    test("a zero " .. permanentField .. " overrides timed duplicates in either order", function()
        local ns, env = setup()
        local timed = {spellId = 1126, duration = 1800, expirationTime = 1030}
        local permanent = {spellId = 21850, duration = 3600, expirationTime = 1040}
        permanent[permanentField] = 0
        for _, auras in ipairs({{timed, permanent}, {permanent, timed}}) do
            env.auras = auras
            local states, expirations = ns.ReadBuffs("party1")
            statesEqual(states, "present", "missing")
            equal(expirations.mark, nil)
            warningsEqual(ns.GetBuffWarnings("party1", states, expirations,
                {thorns = "off"}, 1000), {})
        end
    end)
end

for _, field in ipairs({"duration", "expirationTime"}) do
    test("secret " .. field .. " suppresses expiry without hiding buff presence", function()
        local ns, env = setup()
        local unknown = {spellId = 21849, duration = 3600, expirationTime = 1040}
        unknown[field] = env:secret()
        local timed = {spellId = 1126, duration = 1800, expirationTime = 1030}
        for _, auras in ipairs({{timed, unknown}, {unknown, timed}}) do
            env.auras = auras
            local states, expirations = ns.ReadBuffs("party1")
            statesEqual(states, "present", "missing")
            equal(expirations.mark, nil)
            warningsEqual(ns.GetBuffWarnings("party1", states, expirations,
                {thorns = "off"}, 1000), {})
        end
    end)
end

test("unreadable timing suppresses only its own family", function()
    local ns, env = setup()
    local mark = setmetatable({spellId = 1126}, {
        __index = function() error("timing is inaccessible") end,
    })
    env.auras = {mark, {spellId = 467, duration = 600, expirationTime = 1045}}
    local states, expirations = ns.ReadBuffs("party1")
    statesEqual(states, "present", "present")
    equal(expirations.mark, nil)
    equal(expirations.thorns, 1045)
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {thorns = "all"}, 1000), {
        {key = "thorns", kind = "expiring", remaining = 45},
    })
end)

test("missing, malformed and non-finite timing never produces an expiry timestamp", function()
    local ns, env = setup()
    for _, field in ipairs({"duration", "expirationTime"}) do
        for _, value in ipairs({false, "1040", math.huge, -math.huge, 0 / 0, -1}) do
            local aura = {spellId = 1126, duration = 1800, expirationTime = 1040}
            aura[field] = value
            env.auras = {aura}
            local states, expirations = ns.ReadBuffs("party1")
            statesEqual(states, "present", "missing")
            equal(expirations.mark, nil)
        end
        local aura = {spellId = 1126, duration = 1800, expirationTime = 1040}
        aura[field] = nil
        env.auras = {aura}
        local states, expirations = ns.ReadBuffs("party1")
        statesEqual(states, "present", "missing")
        equal(expirations.mark, nil)
    end
end)

test("a later unreadable aura discards all previously collected expiry timestamps", function()
    local ns, env = setup()
    env.auras = {
        {spellId = 1126, duration = 1800, expirationTime = 1030},
        env:secret(),
    }
    local states, expirations = ns.ReadBuffs("party1")
    statesEqual(states, "unknown", "unknown")
    equal(next(expirations), nil)
end)

test("truncated and preflight-blocked scans return an empty expiry table", function()
    local ns, env = setup()
    C_UnitAuras.GetAuraDataByIndex = function()
        return {spellId = 1126, duration = 1800, expirationTime = 1030}
    end
    local states, expirations = ns.ReadBuffs("party1")
    statesEqual(states, "unknown", "unknown")
    equal(next(expirations), nil)
    env.globalSecret = true
    states, expirations = ns.ReadBuffs("party1")
    statesEqual(states, "unknown", "unknown")
    equal(next(expirations), nil)
end)

test("expiration warnings include the configured threshold but exclude later expiry", function()
    local ns = setup()
    local states = {mark = "present", thorns = "present"}
    warningsEqual(ns.GetBuffWarnings("party1", states, {mark = 1060, thorns = 1060.1},
        {thorns = "all"}, 1000), {{key = "mark", kind = "expiring", remaining = 60}})
    warningsEqual(ns.GetBuffWarnings("party1", states, {mark = 1020, thorns = 1021},
        {thorns = "all", expireWarningSeconds = 20}, 1000),
        {{key = "mark", kind = "expiring", remaining = 20}})
end)

test("expired or exactly expiring cached data never implies a missing buff", function()
    local ns = setup()
    local states = {mark = "present", thorns = "present"}
    warningsEqual(ns.GetBuffWarnings("party1", states, {mark = 999, thorns = 1000},
        {thorns = "all"}, 1000), {})
end)

test("missing warnings and expiring warnings retain family order and separate shapes", function()
    local ns = setup()
    warningsEqual(ns.GetBuffWarnings("party1", {mark = "missing", thorns = "present"},
        {thorns = 1030}, {thorns = "all"}, 1000), {
        {key = "mark", kind = "missing"},
        {key = "thorns", kind = "expiring", remaining = 30},
    })
    warningsEqual(ns.GetBuffWarnings("party1", {mark = "present", thorns = "missing"},
        {mark = 1030}, {thorns = "all"}, 1000), {
        {key = "mark", kind = "expiring", remaining = 30},
        {key = "thorns", kind = "missing"},
    })
end)

test("disabling expiry warnings preserves missing-buff reminders", function()
    local ns = setup()
    warningsEqual(ns.GetBuffWarnings("party1", {mark = "present", thorns = "missing"},
        {mark = 1030}, {thorns = "all", expiring = false}, 1000), {
        {key = "thorns", kind = "missing"},
    })
    warningsEqual(ns.GetBuffWarnings("party1", {mark = "missing", thorns = "present"},
        {thorns = 1030}, {thorns = "all", buffs = false}, 1000), {})
end)

test("expiry warnings follow learned spells and the Thorns target mode", function()
    local ns, env = setup()
    local states = {mark = "present", thorns = "present"}
    local expirations = {mark = 1030, thorns = 1030}
    local markOnly = {{key = "mark", kind = "expiring", remaining = 30}}
    env.role = "HEALER"
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {thorns = "tank"}, 1000), markOnly)
    env.role = "TANK"
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {thorns = "off"}, 1000), markOnly)
    env.known = {[1126] = true}
    ns.UpdateKnownBuffs()
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {thorns = "all"}, 1000), markOnly)
    env.known = {}
    ns.UpdateKnownBuffs()
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {thorns = "all"}, 1000), {})
end)

test("unknown states ignore even readable expiry timestamps", function()
    local ns = setup()
    warningsEqual(ns.GetBuffWarnings("party1", {mark = "unknown", thorns = "unknown"},
        {mark = 1030, thorns = 1030}, {thorns = "all"}, 1000), {})
end)

test("combat and secret restrictions suppress stale warning inputs", function()
    local ns, env = setup()
    local states = {mark = "missing", thorns = "present"}
    env.combat = true
    warningsEqual(ns.GetBuffWarnings("party1", states, {thorns = 1030}, {thorns = "all"}, 1000), {})
    env.combat = false
    env.globalSecret = true
    warningsEqual(ns.GetBuffWarnings("party1", states, {thorns = 1030}, {thorns = "all"}, 1000), {})
end)

test("missing expiry data and secret or invalid clock values never produce expiry warnings", function()
    local ns, env = setup()
    local states = {mark = "present", thorns = "present"}
    warningsEqual(ns.GetBuffWarnings("party1", states, {}, {thorns = "all"}, 1000), {})
    warningsEqual(ns.GetBuffWarnings("party1", states,
        {mark = env:secret(), thorns = math.huge}, {thorns = "all"}, 1000), {})
    for _, clock in ipairs({env:secret(), "1000", math.huge, -math.huge, 0 / 0}) do
        warningsEqual(ns.GetBuffWarnings("party1", states,
            {mark = 1030, thorns = 1030}, {thorns = "all"}, clock), {})
    end
end)

test("invalid warning thresholds safely use the default sixty seconds", function()
    local ns, env = setup()
    for _, threshold in ipairs({"invalid", env:secret(), math.huge, 0 / 0}) do
        warningsEqual(ns.GetBuffWarnings("party1", {mark = "present", thorns = "present"},
            {mark = 1060, thorns = 1061}, {thorns = "all", expireWarningSeconds = threshold}, 1000), {
            {key = "mark", kind = "expiring", remaining = 60},
        })
    end
end)

test("the legacy missing-buff helper never includes present expiring buffs", function()
    local ns = setup()
    listEqual(ns.GetMissingBuffs("party1", {mark = "present", thorns = "missing"},
        {thorns = "all"}), {"thorns"})
end)

test("priests read only their three ordered class families", function()
    local ns, env = setup("PRIEST")
    env.known = {[10938] = true, [27841] = true, [10958] = true, [1126] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    equal(states.mark, nil)
    equal(states.thorns, nil)
    equal(states.fortitude, "missing")
    equal(states.spirit, "missing")
    equal(states.shadowProtection, "missing")
    equal(ns.knownBuffs.mark, nil, "foreign learned family")
    listEqual(ns.GetMissingBuffs("party1", states, {}),
        {"fortitude", "spirit", "shadowProtection"})
end)

test("every priest rank and group prayer satisfies its family", function()
    local ns, env = setup("PRIEST")
    local ranks = {
        fortitude = {1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564},
        spirit = {14752, 14818, 14819, 27841, 27681},
        shadowProtection = {976, 10957, 10958, 27683},
    }
    for key, ids in pairs(ranks) do
        for _, spellID in ipairs(ids) do
            env.known = {[spellID] = true}
            ns.UpdateKnownBuffs()
            equal(ns.knownBuffs[key], true, "known rank " .. spellID)
            env.auras = {{spellId = spellID}}
            equal(ns.ReadBuffs("party1")[key], "present", "aura rank " .. spellID)
            listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {}), {})
            env.auras = {}
            listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {}), {key})
        end
    end
end)

test("unlearned priest talent buffs never become mandatory", function()
    local ns, env = setup("PRIEST")
    env.known = {[1243] = true, [1126] = true, [467] = true}
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {}), {"fortitude"})
    env.known = {}
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {}), {})
end)

test("priest expiry warnings retain class order and ignore unrelated buff timing", function()
    local ns, env = setup("PRIEST")
    env.known = {[1243] = true, [14752] = true, [976] = true}
    ns.UpdateKnownBuffs()
    env.auras = {
        {spellId = 21564, duration = 3600, expirationTime = 1030},
        {spellId = 27683, duration = 1200, expirationTime = 1040},
        setmetatable({spellId = 1126}, {__index = function() error("foreign timing read") end}),
    }
    local states, expirations = ns.ReadBuffs("party1")
    equal(expirations.mark, nil)
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations, {}, 1000), {
        {key = "fortitude", kind = "expiring", remaining = 30},
        {key = "spirit", kind = "missing"},
        {key = "shadowProtection", kind = "expiring", remaining = 40},
    })
end)

test("restricted priest scans leave every class family unknown", function()
    local ns, env = setup("PRIEST")
    env.globalSecret = true
    local states, expirations = ns.ReadBuffs("party1")
    for _, key in ipairs({"fortitude", "spirit", "shadowProtection"}) do
        equal(states[key], "unknown", key)
    end
    equal(next(expirations), nil)
    equal(env.queries, 0)
    warningsEqual(ns.GetBuffWarnings("party1", states, {}, {}, 1000), {})
end)

test("every normal and greater blessing rank satisfies its selected family", function()
    local ns, env = setup("PALADIN")
    local ranks = {
        might = {19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916},
        wisdom = {19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918},
        kings = {20217, 25898},
    }
    local keys = {might = "blessingMight", wisdom = "blessingWisdom", kings = "blessingKings"}
    for selection, ids in pairs(ranks) do
        for _, spellID in ipairs(ids) do
            env.known = {[spellID] = true}
            ns.UpdateKnownBuffs()
            equal(ns.knownBuffs[keys[selection]], true, "known blessing rank " .. spellID)
            env.auras = {{spellId = spellID}}
            equal(ns.ReadBuffs("party1")[keys[selection]], "present", "blessing aura " .. spellID)
            listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"),
                {paladinBlessing = selection}), {})
        end
    end
end)

test("paladins require exactly their one explicitly selected learned blessing", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [19742] = true, [20217] = true, [1243] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    equal(states.fortitude, nil)
    for selection, key in pairs({might = "blessingMight", wisdom = "blessingWisdom",
        kings = "blessingKings"}) do
        listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = selection}), {key})
        warningsEqual(ns.GetBuffWarnings("party1", states, {},
            {paladinBlessing = selection}, 1000), {{key = key, kind = "missing"}})
    end
    equal(env.powerQueries, 0, "explicit selection must not inspect power")
end)

test("an unlearned explicit blessing does not fall back to another requirement", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [20217] = true}
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"),
        {paladinBlessing = "wisdom"}), {})
end)

test("off and obsolete or invalid blessing choices produce no requirement", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [19742] = true, [20217] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    for _, selection in ipairs({"off", "sanctuary", "light", "salvation", "invalid", false,
        env:secret()}) do
        listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = selection}), {})
    end
    equal(env.powerQueries, 0)
end)

test("automatic blessings select Wisdom for mana and Might for other power types", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [19742] = true, [20217] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    for _, powerType in ipairs({0, 1, 3}) do
        env.powerType = powerType
        local key = powerType == 0 and "blessingWisdom" or "blessingMight"
        listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {key})
        listEqual(ns.GetMissingBuffs("party1", states, {}), {key})
    end
end)

test("automatic blessings use the native Mana enum", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [19742] = true}
    ns.UpdateKnownBuffs()
    Enum.PowerType.Mana = 7
    env.powerType = 7
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"),
        {paladinBlessing = "auto"}), {"blessingWisdom"})
end)

test("automatic blessings fall back only to learned Kings when the preferred buff is unknown", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [20217] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {"blessingKings"})
    env.powerType = 3
    listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {"blessingMight"})
    env.powerType = 0
    env.known = {[19740] = true}
    ns.UpdateKnownBuffs()
    listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {})
end)

test("another active blessing cannot satisfy the chosen family or add extra expiry warnings", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [19742] = true, [20217] = true}
    ns.UpdateKnownBuffs()
    env.auras = {
        {spellId = 25916, duration = 900, expirationTime = 1030},
        {spellId = 25898, duration = 900, expirationTime = 1040},
    }
    local states, expirations = ns.ReadBuffs("party1")
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations,
        {paladinBlessing = "auto"}, 1000), {{key = "blessingWisdom", kind = "missing"}})
    warningsEqual(ns.GetBuffWarnings("party1", states, expirations,
        {paladinBlessing = "might"}, 1000),
        {{key = "blessingMight", kind = "expiring", remaining = 30}})
end)

test("unknown blessing states never become missing or expiring", function()
    local ns, env = setup("PALADIN")
    env.known = {[19742] = true}
    ns.UpdateKnownBuffs()
    env.secretIndex = 1
    local states = ns.ReadBuffs("party1")
    equal(states.blessingWisdom, "unknown")
    listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {})
    warningsEqual(ns.GetBuffWarnings("party1", states, {blessingWisdom = 1030},
        {paladinBlessing = "auto"}, 1000), {})
end)

test("secret, malformed and unavailable power data never guesses an automatic blessing", function()
    local ns, env = setup("PALADIN")
    env.known = {[19740] = true, [19742] = true, [20217] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    for _, powerType in ipairs({env:secret(), "MANA", false, math.huge, 0 / 0, -1, 0.5}) do
        env.powerType = powerType
        listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {})
        warningsEqual(ns.GetBuffWarnings("party1", states, {},
            {paladinBlessing = "auto"}, 1000), {})
    end
    UnitPowerType = function() error("restricted power") end
    listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {})
    UnitPowerType = nil
    listEqual(ns.GetMissingBuffs("party1", states, {paladinBlessing = "auto"}), {})
end)

test("combat and unavailable units prevent automatic power queries and stale reminders", function()
    local ns, env = setup("PALADIN")
    env.known = {[19742] = true}
    ns.UpdateKnownBuffs()
    local states = ns.ReadBuffs("party1")
    local settings = {paladinBlessing = "auto"}
    env.combat = true
    listEqual(ns.GetMissingBuffs("party1", states, settings), {})
    warningsEqual(ns.GetBuffWarnings("party1", states, {}, settings, 1000), {})
    env.combat = false
    env.globalSecret = true
    listEqual(ns.GetMissingBuffs("party1", states, settings), {})
    env.globalSecret = false
    env.exists = false
    listEqual(ns.GetMissingBuffs("party1", states, settings), {})
    equal(env.powerQueries, 0)
end)

for _, field in ipairs({"exists", "visible", "connected", "dead"}) do
    test("secret " .. field .. " state does not establish readable aura or blessing status", function()
        local ns, env = setup("PALADIN")
        env.known = {[19742] = true}
        ns.UpdateKnownBuffs()
        local oldStates = ns.ReadBuffs("party1")
        env.queries = 0
        env[field] = env:secret()
        local states = ns.ReadBuffs("party1")
        equal(states.blessingWisdom, "unknown")
        equal(env.queries, 0)
        listEqual(ns.GetMissingBuffs("party1", oldStates, {paladinBlessing = "auto"}), {})
        warningsEqual(ns.GetBuffWarnings("party1", oldStates, {},
            {paladinBlessing = "auto"}, 1000), {})
        equal(env.powerQueries, 0)
    end)
end

test("shamans never require absent totems, shields or short-lived healing buffs", function()
    local ns, env = setup("SHAMAN")
    env.known = {[8075] = true, [5394] = true, [974] = true, [408521] = true, [1126] = true}
    ns.UpdateKnownBuffs()
    local states, expirations = ns.ReadBuffs("party1")
    equal(next(states), nil)
    equal(next(expirations), nil)
    equal(next(ns.knownBuffs), nil)
    equal(env.queries, 0)
    listEqual(ns.GetMissingBuffs("party1", {earthShield = "missing", riptide = "missing"}, {}), {})
    warningsEqual(ns.GetBuffWarnings("party1", {riptide = "present"}, {riptide = 1030}, {}, 1000), {})
end)

test("unsupported and unreadable player classes have no mandatory buffs", function()
    for _, class in ipairs({"WARRIOR", "UNKNOWN"}) do
        local ns, env = setup(class)
        equal(next((ns.ReadBuffs("party1"))), nil)
        equal(next(ns.knownBuffs), nil)
        equal(env.queries, 0)
        listEqual(ns.GetMissingBuffs("party1", {mark = "missing"}, {}), {})
    end
    local ns, env = setup()
    env.class = env:secret()
    ns.UpdateKnownBuffs()
    equal(next((ns.ReadBuffs("party1"))), nil)
    equal(next(ns.knownBuffs), nil)
end)

test("refreshing learned spells after a class change drops all previous class families", function()
    local ns, env = setup()
    env.class = "PRIEST"
    env.known = {[1126] = true, [467] = true, [21564] = true}
    ns.UpdateKnownBuffs()
    equal(ns.knownBuffs.mark, nil)
    equal(ns.knownBuffs.thorns, nil)
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {}), {"fortitude"})
end)

test("failed spellbook reads leave all priest requirements disabled", function()
    local ns = setup("PRIEST")
    C_SpellBook.IsSpellKnown = function() error("spellbook unavailable") end
    ns.UpdateKnownBuffs()
    equal(next(ns.knownBuffs), nil)
    listEqual(ns.GetMissingBuffs("party1", ns.ReadBuffs("party1"), {}), {})
end)

print(string.format("Buff tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "buff test failures: " .. failed)
