-- One Forever spell catalog drives reminders, indicators and own-HoT forecasts.
local passed, failed = 0, 0
local function equal(actual, expected, label)
    if actual ~= expected then
        error((label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end
local function contains(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end
local function ordered(actual, expected)
    equal(#actual, #expected, "entry count")
    for index, value in ipairs(expected) do equal(actual[index], value, "entry " .. index) end
end

local function setup(class)
    local env = {class = class or "DRUID", queries = 0, secret = {}}
    issecretvalue = function(value) return env.secret[value] == true end
    UnitClass = function(unit)
        equal(unit, "player")
        env.queries = env.queries + 1
        return "Lokalisierter Klassenname", env.class
    end
    CreateFrame = function() error("the catalog must not create UI") end
    C_UnitAuras = {GetAuraDataByIndex = function() error("the catalog must not inspect auras") end}
    C_Spell = {GetSpellDescription = function() error("the catalog must not read spell values") end}
    local ns = {}
    assert(loadfile("Healy/Spells.lua"))("Healy", ns)
    return ns, env
end

test("loading the data catalog performs no player, aura or UI queries", function()
    local _, env = setup()
    equal(env.queries, 0)
end)

test("exactly the four Forever healing classes have complete profiles", function()
    local ns = setup()
    local count = 0
    for class, profile in pairs(ns.classSpells) do
        count = count + 1
        equal(ns.IsSupportedClass(class), true)
        assert(type(profile.label) == "string" and profile.label ~= "")
        assert(type(profile.buffKeys) == "table")
        assert(type(profile.indicators) == "table" and #profile.indicators <= 2)
        assert(type(profile.hasPeriodicHealing) == "boolean")
        for _, key in ipairs(profile.buffKeys) do
            local family = assert(ns.buffFamilies[key], "missing family " .. key)
            equal(family.class, class, "reminders must belong to this caster class")
            assert(type(family.label) == "string" and family.label ~= "")
            assert(family.icon and #family.spellIDs > 0)
        end
    end
    equal(count, 4)
    for _, class in ipairs({"DRUID", "PRIEST", "PALADIN", "SHAMAN"}) do
        equal(ns.IsSupportedClass(class), true)
    end
    for _, class in ipairs({"MAGE", "WARLOCK", "WARRIOR", "HUNTER", "ROGUE", "MONK", "EVOKER"}) do
        equal(ns.IsSupportedClass(class), false)
    end
end)

test("current class profile is selected from the stable token in every locale", function()
    local ns, env = setup()
    for _, class in ipairs({"DRUID", "PRIEST", "PALADIN", "SHAMAN"}) do
        env.class = class
        equal(ns.GetPlayerClass(), class)
        equal(ns.GetClassSpells(), ns.classSpells[class])
    end
    env.class = "MAGE"
    equal(ns.GetPlayerClass(), "MAGE")
    equal(ns.GetClassSpells(), nil)
end)

test("unavailable or failing player-class API never selects a supported profile", function()
    local ns = setup()
    UnitClass = nil
    equal(ns.GetPlayerClass(), nil)
    equal(ns.GetClassSpells(), nil)
    UnitClass = function() error("not loaded") end
    equal(ns.GetClassSpells(), nil)
    UnitClass = function() return "Druide" end
    equal(ns.GetClassSpells(), nil)
end)

test("secret and malformed class tokens are rejected before table lookup", function()
    local ns, env = setup()
    local token = setmetatable({}, {__eq = function() error("secret comparison") end})
    env.secret[token], env.class = true, token
    equal(ns.GetPlayerClass(), nil)
    equal(ns.GetClassSpells(), nil)
    equal(ns.IsSupportedClass(token), false)
    env.secret.DRUID = true
    equal(ns.IsSupportedClass("DRUID"), false)
    for _, value in ipairs({true, 1, {}, function() end, "druid", ""}) do
        equal(ns.IsSupportedClass(value), false)
    end
    equal(ns.IsSupportedClass(nil), false)
end)

test("class detection works on clients without the optional secret-value predicate", function()
    local ns = setup("PRIEST")
    issecretvalue = nil
    equal(ns.GetPlayerClass(), "PRIEST")
    equal(ns.GetClassSpells(), ns.classSpells.PRIEST)
end)

test("all original druid buff data and native HoT ranks remain intact", function()
    local ns = setup()
    ordered(ns.classSpells.DRUID.buffKeys, {"mark", "thorns"})
    equal(ns.buffFamilies.mark.label, "Mal / Gabe der Wildnis")
    equal(ns.buffFamilies.mark.icon, 136078)
    ordered(ns.buffFamilies.mark.spellIDs, {1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850})
    equal(ns.buffFamilies.thorns.label, "Dornen")
    equal(ns.buffFamilies.thorns.icon, 136104)
    ordered(ns.buffFamilies.thorns.spellIDs, {467, 782, 1075, 8914, 9756, 9910})
    local indicators = ns.classSpells.DRUID.indicators
    equal(indicators[1].key, "rejuvenation")
    equal(indicators[2].key, "regrowth")
    equal(contains(indicators[1].ids, 25299), true, "Rejuvenation rank eleven")
    equal(#indicators[1].ids, 11)
    equal(#indicators[2].ids, 9)
end)

test("priest reminders include learned single and prayer rank families", function()
    local ns = setup()
    ordered(ns.classSpells.PRIEST.buffKeys, {"fortitude", "spirit", "shadowProtection"})
    ordered(ns.buffFamilies.fortitude.spellIDs, {1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564})
    ordered(ns.buffFamilies.spirit.spellIDs, {14752, 14818, 14819, 27841, 27681})
    ordered(ns.buffFamilies.shadowProtection.spellIDs, {976, 10957, 10958, 27683})
    equal(ns.buffFamilies.innerFire, nil, "self-only buffs are not group requirements")
    equal(ns.buffFamilies.fearWard, nil, "a situational cooldown is not routine upkeep")
end)

test("paladin reminders contain only supported blessing families including Greater variants", function()
    local ns = setup()
    ordered(ns.classSpells.PALADIN.buffKeys, {"blessingMight", "blessingWisdom", "blessingKings"})
    for _, id in ipairs({19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916}) do
        equal(contains(ns.buffFamilies.blessingMight.spellIDs, id), true)
    end
    for _, id in ipairs({19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918}) do
        equal(contains(ns.buffFamilies.blessingWisdom.spellIDs, id), true)
    end
    ordered(ns.buffFamilies.blessingKings.spellIDs, {20217, 25898})
    for _, key in ipairs({"blessingLight", "blessingSalvation", "blessingSanctuary"}) do
        equal(ns.buffFamilies[key], nil, "removed blessing " .. key)
    end
end)

test("shamans have no invented mandatory totem or shield buff reminders", function()
    local ns = setup()
    equal(#ns.classSpells.SHAMAN.buffKeys, 0)
    equal(#ns.classSpells.SHAMAN.indicators, 1)
    equal(ns.classSpells.SHAMAN.indicators[1].key, "riptide")
    ordered(ns.classSpells.SHAMAN.indicators[1].ids, {408521, 1239242, 1239243})
    for _, family in pairs(ns.buffFamilies) do assert(family.class ~= "SHAMAN") end
end)

test("native priest and paladin protection indicators never become periodic healing", function()
    local ns = setup()
    local priest, paladin = ns.classSpells.PRIEST.indicators, ns.classSpells.PALADIN.indicators
    equal(priest[1].key, "renew")
    equal(priest[2].key, "powerWordShield")
    equal(paladin[1].key, "blessingProtection")
    equal(paladin[2].key, "blessingFreedom")
    for _, indicators in ipairs({{priest[2]}, paladin}) do
        for _, indicator in ipairs(indicators) do
            for _, id in ipairs(indicator.ids) do equal(ns.periodicSpells[id], nil) end
        end
    end
    equal(ns.classSpells.PALADIN.hasPeriodicHealing, false)
end)

test("every real own HoT rank has the same forecast and native-indicator identity", function()
    local ns = setup()
    local periodicCount = 0
    for _, class in ipairs({"DRUID", "PRIEST", "SHAMAN"}) do
        local profile = ns.classSpells[class]
        equal(profile.hasPeriodicHealing, true)
        for _, indicator in ipairs(profile.indicators) do
            if indicator.key ~= "powerWordShield" then
                for _, id in ipairs(indicator.ids) do
                    equal(ns.periodicSpells[id], indicator.key)
                    periodicCount = periodicCount + 1
                end
            end
        end
    end
    local actualCount = 0
    for _ in pairs(ns.periodicSpells) do actualCount = actualCount + 1 end
    equal(actualCount, periodicCount, "no additional speculative heal family")
    equal(ns.periodicSpells[425268], "renew")
    equal(ns.periodicSpells[425277], "renew")
    for _, id in ipairs({61295, 974, 383648, 33763, 48438, 53563, 156322, 5394, 5672,
        331, 635, 19750, 17, 1038, 20911}) do
        equal(ns.periodicSpells[id], nil, "no unsupported retail, proc, totem or direct heal " .. id)
    end
end)

test("rank IDs are positive integers without ambiguous cross-family ownership", function()
    local ns = setup()
    local seen = {}
    for key, family in pairs(ns.buffFamilies) do
        for _, id in ipairs(family.spellIDs) do
            assert(type(id) == "number" and id > 0 and id == math.floor(id))
            equal(seen[id], nil, "duplicate buff rank " .. id)
            seen[id] = key
        end
    end
    seen = {}
    for class, profile in pairs(ns.classSpells) do
        local keys = {}
        for _, indicator in ipairs(profile.indicators) do
            equal(keys[indicator.key], nil, "duplicate indicator key")
            keys[indicator.key] = true
            for _, id in ipairs(indicator.ids) do
                assert(type(id) == "number" and id > 0 and id == math.floor(id))
                equal(seen[id], nil, "ambiguous native indicator " .. id)
                seen[id] = class
            end
        end
    end
end)

print(string.format("Spell catalog tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "spell catalog tests failed")
