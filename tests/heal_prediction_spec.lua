-- Estimated own HoTs stay separate from Blizzard's genuine incoming heals.
local passed, failed = 0, 0
local function equal(actual, expected, label)
    if actual ~= expected then
        error((label or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end
local function near(actual, expected)
    assert(math.abs(actual - expected) < 0.0001, tostring(actual) .. " differs from " .. tostring(expected))
end
local function test(name, callback)
    local ok, message = pcall(callback)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(message)) end
end

local function setup(class, customizeCatalog)
    local env = {now = 100, combat = false, created = 0, queries = 0, tooltipQueries = 0,
        class = class or "DRUID", descriptionQueries = 0,
        maximum = 1000, secret = {}, inaccessible = {}, auras = {}, tooltips = {},
        known = {[774] = true, [8936] = true}, descriptions = {
            [774] = "Heals the target for 120 over 12 sec.",
            [8936] = "Heals a friendly target for 100 to 200 and another 140 over 21 sec.",
        }, units = {
            player = {guid = "self", name = "Druid", connected = true},
            party1 = {guid = "friend", name = "Target", realm = "Realm", connected = true},
            party2 = {guid = "other", name = "Other", connected = true},
        }}
    local function region()
        local item = {shown = true, points = {}}
        function item:ClearAllPoints() assert(not env.combat); self.points = {} end
        function item:SetAllPoints(relative) assert(not env.combat); self.allPoints = relative end
        function item:SetPoint(...) assert(not env.combat); self.points[#self.points + 1] = {...} end
        function item:SetSize(width, height) assert(not env.combat); self.width, self.height = width, height end
        function item:SetClipsChildren(clips) assert(not env.combat); self.clips = clips end
        function item:EnableMouse(enabled) assert(not env.combat); self.mouse = enabled end
        function item:SetStatusBarTexture(texture) assert(not env.combat); self.texture = texture end
        function item:SetStatusBarColor(...) assert(not env.combat); self.color = {...} end
        function item:SetVertexColor(...) assert(not env.combat); self.color = {...} end
        function item:SetMinMaxValues(minimum, maximum) self.range = {minimum, maximum} end
        function item:SetValue(value) self.value = value end
        function item:Show() self.shown = true end
        function item:Hide() self.shown = false end
        function item:GetWidth() return self.width or 188 end
        return item
    end
    UNKNOWNOBJECT = "Unknown"
    GetTime = function() return env.now end
    InCombatLockdown = function() return env.combat end
    issecretvalue = function(value) return env.secret[value] == true end
    canaccesstable = function(value) return not env.inaccessible[value] end
    UnitExists = function(unit) return env.units[unit] ~= nil end
    UnitIsVisible = function(unit) return env.units[unit] and env.units[unit].invisible ~= true or false end
    UnitIsConnected = function(unit) return env.units[unit] and env.units[unit].connected or false end
    UnitIsDeadOrGhost = function(unit) return env.units[unit] and env.units[unit].dead == true or false end
    UnitGUID = function(unit) return env.units[unit] and env.units[unit].guid end
    UnitName = function(unit)
        local who = env.units[unit]
        if who then return who.name, who.realm end
    end
    UnitClass = function(unit)
        equal(unit, "player")
        return env.class, env.class
    end
    UnitHealth = function() error("health arithmetic must remain native") end
    UnitHealthMax = function() return env.maximum end
    IsPlayerSpell = nil
    C_SpellBook = {IsSpellKnown = function(id) return env.known[id] == true end}
    C_Spell = {GetSpellDescription = function(id)
        env.descriptionQueries = env.descriptionQueries + 1
        return env.descriptions[id]
    end}
    C_Secrets = {ShouldUnitAuraIndexBeSecret = function(_, index, filter)
        assert(not env.combat, "aura preflight called in combat")
        equal(filter, "HELPFUL|PLAYER")
        return env.secretIndex == index
    end}
    C_UnitAuras = {GetAuraDataByIndex = function(unit, index, filter)
        assert(not env.combat, "auras queried in combat")
        equal(filter, "HELPFUL|PLAYER", "other casters must be filtered by the engine")
        env.queries = env.queries + 1
        if env.queryError then error("not accessible") end
        if env.infinite then return {spellId = 1126} end
        return (env.auras[unit] or {})[index]
    end}
    C_TooltipInfo = {GetUnitBuffByAuraInstanceID = function(_, id, filter)
        assert(not env.combat, "tooltip read in combat")
        equal(filter, "HELPFUL|PLAYER")
        env.tooltipQueries = env.tooltipQueries + 1
        return env.tooltips[id]
    end}
    CreateFrame = function(kind, _, parent)
        assert(not env.combat, "prediction frame created in combat")
        env.created = env.created + 1
        local frame = region()
        frame.kind, frame.parent = kind, parent
        return frame
    end
    local ns = {active = true, db = {hotPrediction = true}, CanCheckBuffs = function()
        return not env.combat and not env.restricted
    end}
    assert(loadfile("Healy/Spells.lua"))("Healy", ns)
    ns.active = ns.IsSupportedClass(env.class)
    if customizeCatalog then customizeCatalog(ns, env) end
    local card = {healyUnit = "party1", displayedUnit = "party1", healthBar = region(),
        myHealPrediction = region(), otherHealPrediction = region()}
    local fill = region()
    card.healthBar.GetStatusBarTexture = function() return fill end
    assert(loadfile("Healy/HealPrediction.lua"))("Healy", ns)
    local widget = ns.CreateHealPrediction(card)
    ns.LayoutHealPrediction(card)
    env.card, env.widget, env.fill = card, widget, fill
    function env:refresh() ns.RefreshHealPrediction(card); return widget.bar.value end
    function env:cast(spellID, target, guid)
        guid = guid or "cast"
        ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", "player", target or "Target", guid, spellID or 774)
        ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spellID or 774)
    end
    function env:learn()
        self:refresh()
        self.combat = true
    end
    return ns, env
end

local function aura(env, spellID, amount, interval, duration, text)
    local item = {spellId = spellID or 774, auraInstanceID = 1,
        duration = duration or 12, expirationTime = env.now + (duration or 12)}
    env.auras.party1 = {item}
    env.tooltips[1] = {lines = {{leftText = "Rejuvenation"},
        {leftText = text or ("Heals " .. (amount or 45) .. " damage every " .. (interval or 3) .. " seconds.")}}}
    return item
end

test("setup creates only a noninteractive clipped strip and keeps native prediction textures", function()
    local ns, env = setup()
    equal(env.created, 2)
    equal(ns.CreateHealPrediction(env.card), env.widget)
    equal(env.created, 2, "setup is idempotent")
    equal(env.widget.clip.parent, env.card.healthBar)
    equal(env.widget.clip.clips, true)
    equal(env.widget.clip.mouse, false)
    equal(env.widget.bar.mouse, false)
    equal(env.widget.clip.allPoints, env.card.healthBar)
    equal(env.widget.bar.points[1][2], env.fill, "native fill is the moving anchor")
    equal(env.widget.bar.points[1][3], "BOTTOMRIGHT")
    equal(env.widget.bar.width, 188)
    equal(env.widget.bar.height, 4)
    equal(env.card.myHealPrediction.color[2], 1)
    equal(env.card.otherHealPrediction.color[2], 1)
    equal(env.widget.bar.color[3], 0.9, "own estimates are turquoise")
end)

test("setup and layout defer all geometry changes during combat", function()
    local ns, env = setup()
    env.combat = true
    equal(ns.CreateHealPrediction({healthBar = env.card.healthBar}), nil)
    ns.LayoutHealPrediction(env.card)
    equal(env.created, 2)
end)

test("a learned English spell description supports the first own combat cast", function()
    local _, env = setup()
    env:learn()
    env:cast()
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
    env.now = env.now + 3
    near(env:refresh(), 90)
end)

test("modern spellbook supports the first combat HoT without deprecated globals", function()
    local _, env = setup()
    IsPlayerSpell = nil
    C_SpellBook = {IsSpellKnown = function(id) return env.known[id] == true end}
    env:learn()
    env:cast()
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("older clients can still learn HoTs through the legacy spellbook fallback", function()
    local _, env = setup()
    C_SpellBook = nil
    IsPlayerSpell = function(id) return env.known[id] == true end
    env:learn()
    env:cast()
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("spell text loaded during combat supports a confirmed HoT without aura reads", function()
    local ns, env = setup()
    env.descriptions[774] = nil
    env:learn()
    local queries = env.queries
    env.descriptions[774] = "Heals the target for 180 over 12 sec."
    ns.HandleHealPredictionEvent("SPELL_TEXT_UPDATE", 774)
    env:cast()
    equal(env:refresh(), 180)
    equal(env.widget.clip.shown, true)
    equal(env.queries, queries)
end)

test("a confirmed HoT waits for delayed text without restarting its application time", function()
    local ns, env = setup()
    env.descriptions[774] = nil
    env:learn()
    env:cast()
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.now = 103
    env.descriptions[774] = "Heals the target for 120 over 12 sec."
    ns.HandleHealPredictionEvent("SPELL_TEXT_UPDATE", 774)
    near(env:refresh(), 90)
    equal(env.widget.clip.shown, true)
    env.now = 112
    env:refresh()
    equal(env.widget.clip.shown, false, "text loading must not extend the HoT")
end)

test("Regrowth learns only its periodic portion, excluding its direct heal", function()
    local _, env = setup()
    env:learn()
    env:cast(8936)
    equal(env:refresh(), 140)
    env.now = env.now + 10.5
    near(env:refresh(), 70)
end)

test("German Rejuvenation and Regrowth spell descriptions are learned", function()
    local _, env = setup()
    env.descriptions[774] = "Heilt das Ziel im Verlauf von 12 Sek. um 120."
    env.descriptions[8936] = "Heilt ein befreundetes Ziel um 100 bis 200 und im Verlauf von 21 Sek. um weitere 140."
    env:learn()
    env:cast(774, "Target", "one")
    env:cast(8936, "Target", "two")
    equal(env:refresh(), 260)
end)

test("Rejuvenation rank eleven is tracked", function()
    local _, env = setup()
    env.known[25299] = true
    env.descriptions[25299] = "Heals the target for 900 over 12 sec."
    env:learn()
    env:cast(25299)
    equal(env:refresh(), 900)
end)

test("periodic spell families come from the shared client catalog", function()
    local ns = setup()
    equal(ns.periodicSpells[774], "rejuvenation")
    equal(ns.periodicSpells[8936], "regrowth")
    equal(ns.periodicSpells[139], "renew")
    equal(ns.periodicSpells[408521], "riptide")
    equal(ns.periodicSpells[17], nil, "Power Word: Shield is not periodic healing")
    equal(ns.periodicSpells[974], nil, "Earth Shield charges are not fixed HoT ticks")
    equal(ns.periodicSpells[635], nil, "Holy Light is native incoming healing only")
end)

test("a removed catalog entry cannot survive as a hardcoded druid fallback", function()
    local _, env = setup("DRUID", function(ns) ns.periodicSpells[774] = nil end)
    env:learn()
    env:cast(774)
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

test("Priest Renew learns English health-over and restores descriptions", function()
    for _, description in ipairs({"Heals the target for 150 health over 15 sec.",
        "Restores 150 health over 15 sec.", "Heals the target for 150 damage over 15 sec."}) do
        local _, env = setup("PRIEST")
        env.known, env.descriptions = {[139] = true}, {[139] = description}
        env:learn()
        env:cast(139)
        equal(env:refresh(), 150)
        env.now = 107.5
        near(env:refresh(), 75)
    end
end)

test("Priest Renew learns German full-second descriptions and applied aura ticks", function()
    local _, env = setup("PRIEST")
    env.known, env.descriptions = {[139] = true},
        {[139] = "Heilt das Ziel im Verlauf von 15 Sekunden um 150 Gesundheit."}
    env:learn()
    env:cast(139)
    equal(env:refresh(), 150)
    local _, observed = setup("PRIEST")
    observed.known, observed.descriptions = {[139] = true}, {}
    aura(observed, 139, 36, 3, 15, "Restores 36 health every 3 seconds.")
    equal(observed:refresh(), 180, "applied Renew tooltip refines the five actual ticks")
    observed.combat, observed.now = true, 103
    equal(observed:refresh(), 144)
end)

test("Shaman Riptide forecasts only the English periodic portion", function()
    local _, env = setup("SHAMAN")
    env.known, env.descriptions = {[408521] = true}, {
        [408521] = "Heals a friendly target for 600 health instantly and another 90 health over 15 sec.",
    }
    env:learn()
    env:cast(408521)
    equal(env:refresh(), 90, "the initial six-hundred-point heal must not enter the HoT estimate")
    env.now = 107.5
    near(env:refresh(), 45)
    env:cast(408521, "Target", "refresh")
    equal(env:refresh(), 90, "refreshing Riptide replaces its earlier periodic remainder")
end)

test("Shaman Riptide forecasts only the German periodic portion", function()
    local _, env = setup("SHAMAN")
    env.known, env.descriptions = {[408521] = true}, {
        [408521] = "Heilt ein befreundetes Ziel sofort um 600 und im Verlauf von 15 Sekunden um weitere 90 Gesundheit.",
    }
    env:learn()
    env:cast(408521)
    equal(env:refresh(), 90)
end)

test("German applied Riptide ticks support legacy wording without um", function()
    local _, env = setup("SHAMAN")
    env.known, env.descriptions = {[408521] = true}, {}
    aura(env, 408521, nil, nil, 15, "Heilt alle 3 Sek. 18 Gesundheit.")
    equal(env:refresh(), 90)
    env.combat, env.now = true, 103
    equal(env:refresh(), 72)
end)

test("all catalogued Renew aura ranks and Forever Riptide ranks support observed ticks", function()
    local catalog = setup()
    for spellID, family in pairs(catalog.periodicSpells) do
        if family == "renew" or family == "riptide" then
            local _, env = setup(family == "renew" and "PRIEST" or "SHAMAN")
            env.known, env.descriptions = {[spellID] = true}, {}
            aura(env, spellID, 18, 3, 15)
            equal(env:refresh(), 90, "catalogued periodic aura " .. spellID)
        end
    end
end)

test("Paladin direct heals and priest or shaman shields never become periodic forecasts", function()
    for _, spell in ipairs({{"PALADIN", 635}, {"PRIEST", 17}, {"SHAMAN", 974}}) do
        local _, env = setup(spell[1])
        env.known, env.descriptions = {[spell[2]] = true}, {
            [spell[2]] = "Heals the target for 600 health over 15 sec.",
        }
        env:learn()
        env:cast(spell[2])
        env:refresh()
        equal(env.widget.clip.shown, false, "uncatalogued spells cannot become invented HoTs")
        equal(env.card.myHealPrediction.color[2], 1, "native incoming heals stay green for every healer")
        equal(env.card.otherHealPrediction.color[2], 1)
    end
end)

test("applied shields and reactive Earth Shield charges cannot be parsed as fixed ticks", function()
    for _, spell in ipairs({{"PRIEST", 17}, {"SHAMAN", 974}}) do
        local _, env = setup(spell[1])
        env.known, env.descriptions = {[spell[2]] = true}, {}
        aura(env, spell[2], 100, 3, 15)
        env:refresh()
        equal(env.widget.clip.shown, false)
        equal(env.tooltipQueries, 0, "only catalogued periodic spells may have their tick text read")
    end
end)

test("unsupported classes neither learn nor create their own healing forecasts", function()
    for _, class in ipairs({"WARRIOR", "MAGE", "WARLOCK", "ROGUE", "HUNTER"}) do
        local ns, env = setup(class)
        equal(ns.active, false)
        env.known, env.descriptions = {[139] = true}, {[139] = "Heals the target for 150 health over 15 sec."}
        env:refresh()
        env:cast(139)
        env:refresh()
        equal(env.widget.clip.shown, false)
        equal(env.queries, 0)
        equal(env.descriptionQueries, 0)
        equal(env.tooltipQueries, 0)
    end
end)

test("Paladin retains native incoming-heal colors without scanning for an invented own HoT", function()
    local ns, env = setup("PALADIN")
    equal(ns.active, true, "Paladin is a supported healing class")
    equal(ns.GetClassSpells().hasPeriodicHealing, false)
    env:refresh()
    env.combat = true
    env:cast(635)
    env:refresh()
    equal(env.widget.clip.shown, false)
    equal(env.descriptionQueries, 0)
    equal(env.queries, 0)
    equal(env.tooltipQueries, 0)
    equal(env.card.myHealPrediction.color[2], 1)
    equal(env.card.otherHealPrediction.color[2], 1)
end)

test("actual own aura tooltips refine estimates to measured tick amounts", function()
    local _, env = setup()
    aura(env, 774, 45, 3, 12)
    equal(env:refresh(), 180, "aura amount supersedes the description")
    env.combat, env.now = true, 103
    equal(env:refresh(), 135)
    env.now = 111.9
    equal(env:refresh(), 45)
    env.now = 112
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

test("German own aura text supplies both interval and amount", function()
    local _, env = setup()
    aura(env, 774, nil, nil, 12, "Heilt alle 3 Sek. um 45.")
    equal(env:refresh(), 180)
end)

test("different own HoT families sum while refreshing one family replaces it", function()
    local _, env = setup()
    env:learn()
    env:cast(774, "Target", "one")
    env:cast(8936, "Target", "two")
    equal(env:refresh(), 260)
    env:cast(774, "Target", "three")
    equal(env:refresh(), 260, "a refresh must not double count the same HoT")
end)

test("a secret maximum is forwarded to native range setter without Lua math", function()
    local _, env = setup()
    env:learn()
    env:cast()
    local secret = setmetatable({}, {__add = function() error("secret arithmetic") end,
        __div = function() error("secret arithmetic") end, __lt = function() error("secret comparison") end})
    env.secret[secret], env.maximum = true, secret
    env:refresh()
    equal(env.widget.bar.range[1], 0)
    equal(env.widget.bar.range[2], secret)
    equal(env.widget.bar.value, 120)
    equal(env.widget.clip.clips, true, "native clipping prevents overflow")
end)

test("combat refresh and events query no auras or tooltips", function()
    local ns, env = setup()
    env:learn()
    local queries, tooltips = env.queries, env.tooltipQueries
    env:cast()
    ns.HandleHealPredictionEvent("UNIT_AURA", "party1")
    for _ = 1, 5 do env:refresh() end
    equal(env.queries, queries)
    equal(env.tooltipQueries, tooltips)
    equal(env.created, 2)
end)

for _, field in ipairs({"unit", "target", "guid", "spellID"}) do
    test("secret cast " .. field .. " never creates an estimate", function()
        local ns, env = setup()
        env:learn()
        local token = {}
        env.secret[token] = true
        local args = {"player", "Target", "cast", 774}
        args[({unit = 1, target = 2, guid = 3, spellID = 4})[field]] = token
        ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", unpack(args))
        ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 774)
        env:refresh()
        equal(env.widget.clip.shown, false)
    end)
end

test("ambiguous same-name targets are rejected but full realm names are resolved", function()
    local _, env = setup()
    env.units.party2.name, env.units.party2.realm = "Target", "Elsewhere"
    env:learn()
    env:cast(774, "Target", "ambiguous")
    env:refresh()
    equal(env.widget.clip.shown, false)
    env:cast(774, "Target-Realm", "exact")
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("casts from another unit and unknown spells never affect own forecast", function()
    local ns, env = setup()
    env:learn()
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", "party2", "Target", "other", 774)
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "party2", "other", 774)
    env:cast(1126)
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

for _, event in ipairs({"UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED"}) do
    test(event .. " cancels pending estimates", function()
        local ns, env = setup()
        env:learn()
        ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", "player", "Target", "cast", 774)
        ns.HandleHealPredictionEvent(event, "player", "cast", 774)
        ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 774)
        env:refresh()
        equal(env.widget.clip.shown, false)
    end)
end

test("unmatched, expired and mismatched successes are rejected", function()
    local ns, env = setup()
    env:learn()
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "absent", 774)
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", "player", "Target", "wrong", 774)
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "wrong", 8936)
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", "player", "Target", "old", 774)
    env.now = env.now + 11
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "old", 774)
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

test("complete OOC aura reconciliation removes a dispelled HoT", function()
    local ns, env = setup()
    aura(env)
    env:refresh()
    env.auras.party1 = {}
    ns.HandleHealPredictionEvent("UNIT_AURA", "party1")
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

for _, condition in ipairs({"restricted", "queryError", "secretIndex", "infinite", "inaccessible"}) do
    test("an " .. condition .. " OOC scan drops stale estimates", function()
        local ns, env = setup()
        local item = aura(env)
        env:refresh()
        if condition == "secretIndex" then env.secretIndex = 1
        elseif condition == "inaccessible" then env.inaccessible[item] = true
        else env[condition] = true end
        ns.HandleHealPredictionEvent("UNIT_AURA", "party1")
        env:refresh()
        equal(env.widget.clip.shown, false)
    end)
end

test("secret aura timing is never used in arithmetic or replaced with guessed timing", function()
    local _, env = setup()
    local item = aura(env)
    local token = {}
    env.secret[token] = true
    item.duration, item.expirationTime = token, token
    env:refresh()
    equal(env.widget.clip.shown, false)
    equal(env.tooltipQueries, 0)
end)

test("unsupported or grouped-number descriptions never invent healing amounts", function()
    for _, text in ipairs({"Soigne la cible pour 120 en 12 secondes.",
        "Heals the target for 1,200 over 12 sec.", "Heals the target for 1 200 over 12 sec."}) do
        local _, env = setup()
        env.descriptions[774] = text
        env:learn()
        env:cast()
        env:refresh()
        equal(env.widget.clip.shown, false, text)
    end
end)

test("unknown and secret tooltip text never creates an unlearned forecast", function()
    local _, env = setup()
    env.descriptions[774] = nil
    aura(env)
    local token = {}
    env.secret[token] = true
    env.tooltips[1].lines[2].leftText = token
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

test("late spell text retries outside combat and never parses secret descriptions", function()
    local ns, env = setup()
    local token = {}
    env.secret[token], env.descriptions[774] = true, token
    env:learn()
    env:cast()
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.combat, env.descriptions[774] = false, "Heals the target for 180 over 12 sec."
    ns.HandleHealPredictionEvent("SPELL_TEXT_UPDATE", 774)
    env:refresh()
    env.combat = true
    env:cast()
    equal(env:refresh(), 180)
end)

test("an unreadable aura after a valid HoT discards the whole partial scan", function()
    for _, condition in ipairs({"secretID", "secretAura", "secretIndex"}) do
        local _, env = setup()
        aura(env)
        local token = {}
        env.secret[token] = true
        if condition == "secretID" then env.auras.party1[2] = {spellId = token}
        elseif condition == "secretAura" then env.auras.party1[2] = token
        else env.secretIndex = 2 end
        env:refresh()
        equal(env.widget.clip.shown, false)
    end
end)

test("invalid maximum health and unavailable native setters hide the estimate", function()
    local _, env = setup()
    env:learn()
    env:cast()
    env.maximum = 0
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.maximum = 1000
    env.widget.bar.SetMinMaxValues = function() error("native capability unavailable") end
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

test("death or disconnect discards estimates rather than reviving them later", function()
    for _, state in ipairs({"dead", "disconnected"}) do
        local _, env = setup()
        env:learn()
        env:cast()
        env:refresh()
        if state == "dead" then env.units.party1.dead = true else env.units.party1.connected = false end
        env:refresh()
        equal(env.widget.clip.shown, false)
        env.units.party1.dead, env.units.party1.connected = false, true
        env:refresh()
        equal(env.widget.clip.shown, false)
    end
end)

test("unchanged roster updates in combat preserve running HoTs and permit renewal", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    equal(env:refresh(), 120)
    env.now = 103
    ns.HandleHealPredictionEvent("GROUP_ROSTER_UPDATE")
    near(env:refresh(), 90)
    equal(env.widget.clip.shown, true)
    env:cast(774, "Target", "renewal")
    equal(env:refresh(), 120)
end)

test("combat roster changes follow the owner rather than a recycled party slot", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    env.units.party1, env.units.party2 = env.units.party2, env.units.party1
    ns.HandleHealPredictionEvent("GROUP_ROSTER_UPDATE")
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.card.healyUnit, env.card.displayedUnit = "party2", "party2"
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("a roster update between cast sent and success keeps the verified target", function()
    local ns, env = setup()
    env:learn()
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SENT", "player", "Target", "cast", 774)
    ns.HandleHealPredictionEvent("GROUP_ROSTER_UPDATE")
    ns.HandleHealPredictionEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 774)
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("secret combat roster identities hide forecasts and recover only with readable identities", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    local token = setmetatable({}, {__tostring = function() error("secret identity") end})
    env.secret[token] = true
    env.units.party1.guid = token
    ns.HandleHealPredictionEvent("GROUP_ROSTER_UPDATE")
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.units.party1.guid, env.now = "friend", 101
    equal(env:refresh(), 110)
    equal(env.widget.clip.shown, true)
end)

test("a replacement member cannot inherit an estimate when combat identities become readable", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    UnitGUID = function() error("identity unavailable") end
    ns.HandleHealPredictionEvent("GROUP_ROSTER_UPDATE")
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.units.party1.guid, env.now = "replacement", 101
    UnitGUID = function(unit) return env.units[unit] and env.units[unit].guid end
    env:refresh()
    equal(env.widget.clip.shown, false)
    env:cast(774, "Target", "new-member")
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("a name-cache event resolves an initially unknown group target during combat", function()
    local ns, env = setup()
    env.units.party1.name = UNKNOWNOBJECT
    env:learn()
    env.units.party1.name = "Target"
    ns.HandleHealPredictionEvent("UNIT_NAME_UPDATE", "party1")
    env:cast()
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("a name-cache event retries a previously missing GUID before the roster throttle expires", function()
    local ns, env = setup()
    env.units.party1.guid, env.units.party1.name = nil, ""
    env:learn()
    env.units.party1.guid, env.units.party1.name = "friend", "Target"
    ns.HandleHealPredictionEvent("UNIT_NAME_UPDATE", "party1")
    env:cast()
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("a missing name is retried during combat even without a cache event", function()
    local ns, env = setup()
    env.units.party1.name = ""
    env:learn()
    env.units.party1.name, env.now = "Target", 101
    env:cast()
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("combat uses cached identities until an actual roster update invalidates them", function()
    local _, env = setup()
    env:learn()
    env:cast()
    UnitGUID = function() error("identity temporarily unavailable") end
    UnitName = function() error("name temporarily unavailable") end
    env.now = 103
    near(env:refresh(), 90)
    equal(env.widget.clip.shown, true)
    env:cast(774, "Target", "refresh")
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("unknown combat life and connection states do not erase a bounded estimate", function()
    local _, env = setup()
    env:learn()
    env:cast()
    local token = {}
    env.secret[token] = true
    UnitIsDeadOrGhost = function() return token end
    UnitIsConnected = function() error("connection unavailable") end
    env.now = 103
    near(env:refresh(), 90)
    equal(env.widget.clip.shown, true)
    env.now = 112
    env:refresh()
    equal(env.widget.clip.shown, false, "cached estimates still expire")
end)

test("combat spell-list changes retain learned amounts and confirmed renewals", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    env.now = 103
    ns.HandleHealPredictionEvent("SPELLS_CHANGED")
    near(env:refresh(), 90)
    equal(env.widget.clip.shown, true)
    env:cast(774, "Target", "refresh")
    equal(env:refresh(), 120)
    equal(env.widget.clip.shown, true)
end)

test("combat cache reconciles removed HoTs and changed spell amounts after combat", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    ns.HandleHealPredictionEvent("SPELLS_CHANGED")
    env.descriptions[774] = "Heals the target for 240 over 12 sec."
    env.combat = false
    ns.HandleHealPredictionEvent("PLAYER_REGEN_ENABLED")
    env:refresh()
    equal(env.widget.clip.shown, false, "absent actual aura removes the combat estimate")
    env.combat = true
    env:cast(774, "Target", "new-combat")
    equal(env:refresh(), 240, "descriptions are relearned after combat")
end)

test("gear changes discard stale amounts and permit fresh public text in combat", function()
    local ns, env = setup()
    env:learn()
    ns.HandleHealPredictionEvent("PLAYER_EQUIPMENT_CHANGED")
    env.descriptions[774] = nil
    env:cast()
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.descriptions[774] = "Heals the target for 240 over 12 sec."
    ns.HandleHealPredictionEvent("SPELL_TEXT_UPDATE", 774)
    env:refresh()
    env:cast()
    equal(env:refresh(), 240)
end)

test("disabled, cleared and vehicle cards hide the estimate without queries", function()
    local ns, env = setup()
    env:learn()
    env:cast()
    env:refresh()
    local queries = env.queries
    ns.db.hotPrediction = false
    env:refresh()
    equal(env.widget.clip.shown, false)
    ns.db.hotPrediction = true
    env.card.displayedUnit = "vehicle"
    env:refresh()
    equal(env.widget.clip.shown, false)
    env.card.displayedUnit = "party1"
    env:refresh()
    equal(env.widget.clip.shown, true)
    ns.ClearHealPredictions()
    equal(env.widget.clip.shown, false)
    equal(env.queries, queries)
    env:refresh()
    equal(env.widget.clip.shown, false)
end)

print(string.format("Heal prediction: %d passed, %d failed", passed, failed))
assert(failed == 0, "heal prediction tests failed")
