-- Event, persistence and slash-command contracts (Lua 5.1).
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

local function setup(saved)
    local env = {class = "DRUID", messages = {}, refreshes = {}, clears = 0,
        knownUpdates = 0, discoveries = 0, combat = false, settingsRegistrations = 0,
        settingsOpens = 0, notifications = {}, settingsAvailable = true, sizeApplications = 0,
        frameReady = true, visibilityRefreshes = 0, predictionEvents = {}, auraSettings = 0,
        predictionClears = 0}
    HealyDB = saved
    SLASH_HEALY1 = nil
    SlashCmdList = {}
    CompactUnitFrame_SetUnit, CompactUnitFrame_SetUpFrame, PartyFrame = nil, nil, nil
    CreateFrame = function()
        local frame = {registered = {}, scripts = {}}
        function frame:RegisterEvent(event) self.registered[event] = true end
        function frame:SetScript(event, callback) self.scripts[event] = callback end
        env.events = frame
        return frame
    end
    UnitClass = function() return "Druide", env.class end
    InCombatLockdown = function() return env.combat end
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, message)
        env.messages[#env.messages + 1] = message
    end}
    GetBuildInfo = function() return "1.60.1", "70790", "date", 16001 end
    hooksecurefunc = function() error("standalone cards must not install native frame hooks") end
    local ns = {}
    ns.UpdateKnownBuffs = function() env.knownUpdates = env.knownUpdates + 1 end
    ns.ClearBuffs = function() env.clears = env.clears + 1 end
    ns.RefreshAuraSettings = function() env.auraSettings = env.auraSettings + 1 end
    ns.ClearHealPredictions = function() env.predictionClears = env.predictionClears + 1 end
    ns.DiscoverFrames = function()
        env.discoveries = env.discoveries + 1
        if not env.combat and env.frameReady then ns.discoveryPending = false end
    end
    ns.RefreshFrames = function(refreshBuffs)
        env.refreshes[#env.refreshes + 1] = refreshBuffs
    end
    ns.CanCheckBuffs = function() return not env.combat end
    ns.CountFrames = function() return 12 end
    ns.ApplyFrameSize = function()
        env.sizeApplications = env.sizeApplications + 1
        if env.onApply then env.onApply() end
        ns.sizePending = env.combat or not env.frameReady
        if not ns.sizePending then ns.discoveryPending = false end
    end
    ns.RefreshNativeVisibility = function()
        env.visibilityRefreshes = env.visibilityRefreshes + 1
        ns.nativeVisibilityPending = env.combat
    end
    ns.RegisterSettings = function()
        equal(type(ns.db), "table", "settings require initialized saved variables")
        equal(type(ns.db.enabled), "boolean", "settings require sanitized options")
        env.settingsRegistrations = env.settingsRegistrations + 1
    end
    ns.OpenSettings = function()
        env.settingsOpens = env.settingsOpens + 1
        return env.settingsAvailable
    end
    ns.NotifySettingsChanged = function(key)
        env.notifications[#env.notifications + 1] = key
    end
    ns.HandleHealPredictionEvent = function(event, ...)
        env.predictionEvents[#env.predictionEvents + 1] = {event, ...}
    end
    assert(loadfile("Healy/Spells.lua"))("Healy", ns)
    assert(loadfile("Healy/Core.lua"))("Healy", ns)
    function env:dispatch(event, ...)
        self.events.scripts.OnEvent(self.events, event, ...)
    end
    function env:tick(elapsed)
        self.events.scripts.OnUpdate(self.events, elapsed)
    end
    function env:initialize() self:dispatch("ADDON_LOADED", "Healy") end
    function env:command(command) SlashCmdList.HEALY(command) end
    return ns, env
end

test("initialization waits for this addon's load and initializes exactly once", function()
    local ns, env = setup()
    env:dispatch("PLAYER_LOGIN")
    env:dispatch("ADDON_LOADED", "OtherAddon")
    env:tick(5)
    equal(ns.db, nil)
    equal(env.discoveries, 0)
    env:initialize()
    equal(ns.active, true)
    equal(env.knownUpdates, 1)
    equal(env.discoveries, 0, "initial card creation belongs to ApplyFrameSize")
    equal(env.sizeApplications, 1)
    equal(env.settingsRegistrations, 1)
    equal(SLASH_HEALY1, "/healy")
    equal(type(SlashCmdList.HEALY), "function")
    env:initialize()
    equal(env.discoveries, 0)
    equal(env.sizeApplications, 1)
end)

test("fresh or corrupt saved variables receive valid defaults", function()
    for _, saved in ipairs({false, "broken", 123, {enabled = "yes", health = 0,
        buffs = {}, thorns = "invalid", expiring = "yes", expireWarningSeconds = 0/0,
        groupWidth = 132, groupHeight = 63}}) do
        local ns, env = setup(saved)
        env:initialize()
        equal(ns.db.enabled, true)
        equal(ns.db.health, true)
        equal(ns.db.buffs, true)
        equal(ns.db.hotPrediction, true)
        equal(ns.db.paladinBlessing, "auto")
        equal(ns.db.thorns, "tank")
        equal(ns.db.expiring, true)
        equal(ns.db.expireWarningSeconds, 60)
        equal(ns.db.groupWidth, 200)
        equal(ns.db.groupHeight, 64)
        equal(ns.db, HealyDB)
    end
end)

test("valid disabled preferences survive loading", function()
    local saved = {enabled = false, health = false, buffs = false, thorns = "off",
        expiring = false, expireWarningSeconds = 120, groupWidth = 280, groupHeight = 80}
    local ns, env = setup(saved)
    env:initialize()
    equal(ns.db, saved)
    equal(ns.active, false)
    equal(ns.db.enabled, false)
    equal(ns.db.health, false)
    equal(ns.db.buffs, false)
    equal(ns.db.thorns, "off")
    equal(ns.db.expiring, false)
    equal(ns.db.expireWarningSeconds, 120)
    equal(ns.db.groupWidth, 280)
    equal(ns.db.groupHeight, 80)
end)

test("upgrading saved preferences adds new defaults without changing existing choices", function()
    local ns, env = setup({enabled = false, health = true, buffs = false, thorns = "all"})
    env:initialize()
    equal(ns.db.enabled, false)
    equal(ns.db.health, true)
    equal(ns.db.buffs, false)
    equal(ns.db.thorns, "all")
    equal(ns.db.expiring, true)
    equal(ns.db.expireWarningSeconds, 60)
    equal(ns.db.groupWidth, 200)
    equal(ns.db.groupHeight, 64)
end)

test("obsolete scale preferences are ignored when migrating to real card dimensions", function()
    local ns, env = setup({groupScale = 175, health = false, thorns = "all"})
    env:initialize()
    equal(ns.db.groupWidth, 200)
    equal(ns.db.groupHeight, 64)
    equal(ns.db.health, false)
    equal(ns.db.thorns, "all")
    equal(ns.defaults.groupScale, nil)
    equal(ns.SetOption("groupScale", 150), false)
end)

test("removed heal threshold data is purged from saved variables on load", function()
    local ns, env = setup({healMarkers = true, thorns = "all",
        healSamples = {["Player-1"] = {version = 1, spells = {}}}})
    env:initialize()
    equal(ns.db.healMarkers, nil)
    equal(ns.db.healSamples, nil)
    equal(ns.db.thorns, "all")
    equal(ns.defaults.healMarkers, nil)
    equal(ns.SetOption("healMarkers", true), false)
end)

test("invalid saved slider values migrate to safe defaults", function()
    for _, invalid in ipairs({0/0, math.huge, -math.huge, -1, 0, 9, 15, 301, 30.5, "60", false}) do
        local ns, env = setup({expireWarningSeconds = invalid})
        env:initialize()
        equal(ns.db.expireWarningSeconds, 60)
    end
    for _, invalid in ipairs({0/0, math.huge, -math.huge, 139, 321, 155, 150.5, "200", false}) do
        local ns, env = setup({groupWidth = invalid})
        env:initialize()
        equal(ns.db.groupWidth, 200)
    end
    for _, invalid in ipairs({0/0, math.huge, -math.huge, 48, 56, 59, 101, 63, 80.5, "64", false}) do
        local ns, env = setup({groupHeight = invalid})
        env:initialize()
        equal(ns.db.groupHeight, 64)
    end
end)

test("nonhealer classes remain inactive even if the addon is enabled", function()
    local ns, env = setup()
    env.class = "MAGE"
    env:initialize()
    equal(ns.active, false)
    env:command("an")
    equal(ns.db.enabled, true)
    equal(ns.active, false)
    env:command("status")
    equal(env.messages[#env.messages]:find("Schamanen", 1, true) ~= nil, true)
end)

test("all four healer classes activate the same frames and native healing display", function()
    for _, class in ipairs({"DRUID", "PALADIN", "PRIEST", "SHAMAN"}) do
        local ns, env = setup()
        env.class = class
        env:initialize()
        equal(ns.active, true, class)
        equal(ns.SetOption("enabled", false), true); equal(ns.active, false)
        equal(ns.SetOption("enabled", true), true); equal(ns.active, true)
    end
end)

test("paladin blessing preferences validate and preserve existing druid options", function()
    local ns, env = setup({thorns = "all", paladinBlessing = "wisdom"})
    env.class = "PALADIN"; env:initialize()
    equal(ns.db.paladinBlessing, "wisdom"); equal(ns.db.thorns, "all")
    for _, choice in ipairs({"off", "auto", "might", "wisdom", "kings"}) do
        equal(ns.SetOption("paladinBlessing", choice), true)
        equal(ns.db.paladinBlessing, choice)
    end
    for _, choice in ipairs({"salvation", "light", "sanctuary", "unknown", false, 3}) do
        equal(ns.SetOption("paladinBlessing", choice), false)
    end
    equal(ns.SetOption("paladinBlessing", nil), false)
end)

test("German slash commands update saved preferences and refresh immediately", function()
    local ns, env = setup()
    env:initialize()
    env:command("  AUS  ")
    equal(ns.db.enabled, false)
    equal(ns.active, false)
    env:command("an")
    equal(ns.active, true)
    env:command("leben aus")
    equal(ns.db.health, false)
    env:command("leben an")
    equal(ns.db.health, true)
    env:command("buffs aus")
    equal(ns.db.buffs, false)
    env:command("buffs an")
    equal(ns.db.buffs, true)
    for _, mode in ipairs({{"tank", "tank"}, {"alle", "all"}, {"aus", "off"}}) do
        env:command("dornen " .. mode[1])
        equal(ns.db.thorns, mode[2])
    end
    equal(#env.refreshes, 8)
    equal(env.refreshes[#env.refreshes], true)
    equal(env.clears, 8)
    equal(#env.notifications, 8, "legacy commands must synchronize the settings UI")
end)

test("invalid command values leave preferences unchanged and provide usage", function()
    local ns, env = setup()
    env:initialize()
    for _, command in ipairs({"leben maybe", "buffs", "dornen damage"}) do
        env:command(command)
        equal(env.messages[#env.messages]:find("Verwendung", 1, true) ~= nil, true)
    end
    equal(ns.db.health, true)
    equal(ns.db.buffs, true)
    equal(ns.db.thorns, "tank")
    equal(#env.refreshes, 0)
    equal(#env.notifications, 0)
end)

test("bare or unknown slash input opens the configuration UI without changing preferences", function()
    local ns, env = setup()
    env:initialize()
    for _, command in ipairs({"", "   ", "unbekannt"}) do env:command(command) end
    equal(env.settingsOpens, 3)
    equal(#env.refreshes, 0)
    equal(#env.notifications, 0)
    equal(ns.db.enabled, true)
    equal(#env.messages, 0, "opening UI must not print the old chat configuration help")
end)

test("unavailable settings UI does not fall back to chat configuration", function()
    local ns, env = setup()
    env:initialize()
    env.settingsAvailable = false
    env:command("")
    equal(env.settingsOpens, 1)
    for _, message in ipairs(env.messages) do
        equal(message:find("/healy an|aus", 1, true), nil, "no chat configuration fallback")
    end
    equal(#env.refreshes, 0)
end)

test("shared option setter validates types and values before storing or refreshing", function()
    local ns, env = setup()
    env:initialize()
    equal(ns.SetOption("enabled", false), true)
    equal(ns.db.enabled, false)
    equal(ns.active, false)
    equal(env.notifications[#env.notifications], "enabled")
    for _, key in ipairs({"health", "buffs", "expiring", "hotPrediction"}) do
        equal(ns.SetOption(key, false), true)
        equal(ns.db[key], false)
        equal(env.notifications[#env.notifications], key)
    end
    for _, mode in ipairs({"all", "tank", "off"}) do
        equal(ns.SetOption("thorns", mode), true)
        equal(ns.db.thorns, mode)
        equal(env.notifications[#env.notifications], "thorns")
    end
    local before = #env.refreshes
    for _, invalid in ipairs({{"enabled", "an"}, {"health", 1}, {"buffs", {}},
        {"thorns", true}, {"thorns", "alle"}, {"unknown", true}}) do
        equal(ns.SetOption(invalid[1], invalid[2]), false)
    end
    equal(ns.SetOption("enabled", nil), false)
    equal(#env.refreshes, before, "invalid options must not refresh")
    equal(#env.notifications, before, "invalid options must not notify UI")
    equal(env.clears, before)
    equal(HealyDB.enabled, false)
    equal(HealyDB.thorns, "off")
    equal(ns.SetOption("enabled", true), true)
    equal(ns.active, true)
end)

test("own casts and aura updates reach prediction without scheduling frame layout", function()
    local ns, env = setup()
    env:initialize()
    env.combat = true
    local layouts = env.sizeApplications
    env:dispatch("UNIT_SPELLCAST_SENT", "player", "Arael", "cast-1", 774)
    local call = env.predictionEvents[#env.predictionEvents]
    equal(call[1], "UNIT_SPELLCAST_SENT"); equal(call[2], "player")
    equal(call[3], "Arael"); equal(call[4], "cast-1"); equal(call[5], 774)
    env:dispatch("UNIT_AURA", "party1", {})
    call = env.predictionEvents[#env.predictionEvents]
    equal(call[1], "UNIT_AURA"); equal(call[2], "party1")
    equal(ns.sizePending, false); equal(ns.discoveryPending, false)
    equal(env.sizeApplications, layouts)
end)

test("prediction preference clears estimates and updates aura settings on all prepared cards", function()
    local ns, env = setup()
    env:initialize()
    equal(ns.SetOption("hotPrediction", false), true)
    equal(env.predictionClears, 1); equal(env.auraSettings, 1)
    equal(ns.db.hotPrediction, false)
    equal(ns.SetOption("hotPrediction", true), true)
    equal(env.predictionClears, 1); equal(env.auraSettings, 2)
end)

test("deferred aura configuration retries outside combat without resizing cards", function()
    local ns, env = setup()
    env:initialize()
    local layouts = env.sizeApplications
    ns.auraConfigPending = true
    env.combat = true; env:tick(1)
    equal(env.auraSettings, 0)
    env.combat = false; env:tick(1)
    equal(env.auraSettings, 1); equal(env.sizeApplications, layouts)
end)

test("numeric options accept every slider step and apply live sizing after refreshing", function()
    local ns, env = setup()
    env:initialize()
    local beforeSizes = env.sizeApplications
    local changes = 0
    for value = 10, 300, 10 do
        local changed = ns.db.expireWarningSeconds ~= value
        equal(ns.SetOption("expireWarningSeconds", value), true)
        equal(ns.db.expireWarningSeconds, value)
        if changed then changes = changes + 1 end
    end
    for value = 140, 320, 10 do
        local changed = ns.db.groupWidth ~= value
        equal(ns.SetOption("groupWidth", value), true)
        equal(ns.db.groupWidth, value)
        if changed then changes = changes + 1 end
    end
    for value = 60, 100, 4 do
        local changed = ns.db.groupHeight ~= value
        equal(ns.SetOption("groupHeight", value), true)
        equal(ns.db.groupHeight, value)
        if changed then changes = changes + 1 end
    end
    equal(#env.refreshes, changes)
    equal(#env.notifications, changes)
    equal(env.sizeApplications - beforeSizes, changes, "live changes must also apply frame sizing")
end)

test("invalid slider input leaves persistence, indicators and native frame size untouched", function()
    local ns, env = setup()
    env:initialize()
    local beforeSizes = env.sizeApplications
    for _, key in ipairs({"expireWarningSeconds", "groupWidth", "groupHeight"}) do
        for _, invalid in ipairs({0/0, math.huge, -math.huge, 0, 1, -1, 400, 132.5, "60", false, {}}) do
            equal(ns.SetOption(key, invalid), false)
        end
        equal(ns.SetOption(key, nil), false)
    end
    equal(ns.SetOption("expireWarningSeconds", 15), false)
    equal(ns.SetOption("groupWidth", 155), false)
    equal(ns.SetOption("groupHeight", 63), false)
    equal(ns.SetOption("expiring", "an"), false)
    equal(ns.db.expireWarningSeconds, 60)
    equal(ns.db.groupWidth, 200)
    equal(ns.db.groupHeight, 64)
    equal(ns.db.expiring, true)
    equal(#env.refreshes, 0)
    equal(#env.notifications, 0)
    equal(env.sizeApplications, beforeSizes)
end)

test("a pending size change is retried after combat without losing the saved preference", function()
    local ns, env = setup()
    env:initialize()
    env.combat = true
    equal(ns.SetOption("groupWidth", 250), true)
    equal(ns.db.groupWidth, 250)
    equal(ns.sizePending, true)
    local before = env.sizeApplications
    env.combat = false
    env:dispatch("PLAYER_REGEN_ENABLED")
    equal(ns.sizePending, true)
    env:tick(0.2)
    equal(env.sizeApplications, before + 1)
    equal(ns.sizePending, false)
    equal(ns.db.groupWidth, 250)
end)

test("setting an existing option value succeeds without duplicate refresh or UI notification", function()
    local ns, env = setup()
    env:initialize()
    for _, pair in ipairs({{"enabled", true}, {"health", true}, {"buffs", true},
        {"thorns", "tank"}, {"expiring", true}, {"expireWarningSeconds", 60},
        {"groupWidth", 200}, {"groupHeight", 64}}) do
        equal(ns.SetOption(pair[1], pair[2]), true)
    end
    equal(#env.refreshes, 0)
    equal(#env.notifications, 0)
    equal(env.clears, 0)
end)

test("addon load events retry settings registration when native Settings loads late", function()
    local ns, env = setup()
    env:initialize()
    equal(env.settingsRegistrations, 1)
    env:dispatch("ADDON_LOADED", "Blizzard_Settings")
    equal(env.settingsRegistrations, 2)
    env:dispatch("ADDON_LOADED", "OtherAddon")
    equal(env.settingsRegistrations, 3)
end)

test("status identifies interface and attached frame count", function()
    local ns, env = setup()
    env:initialize()
    env:command("status")
    equal(env.messages[1]:find("Interface 16001", 1, true) ~= nil, true)
    equal(env.messages[1]:find("12 Fenster", 1, true) ~= nil, true)
    equal(env.messages[2]:find("nur Tanks", 1, true) ~= nil, true)
end)

test("startup retries card readiness without requiring native group frame hooks", function()
    local ns, env = setup()
    env.frameReady = false
    env:initialize()
    equal(env.sizeApplications, 1)
    equal(ns.sizePending, true)
    env:tick(0.2)
    equal(env.sizeApplications, 2)
    equal(ns.sizePending, true)
    env.frameReady = true
    env:tick(0.2)
    equal(env.sizeApplications, 3)
    equal(ns.sizePending, false)
    equal(env.discoveries, 0, "Ensure inside ApplyFrameSize handles startup creation")
end)

test("load-on-demand notifications during card creation see an initialized addon", function()
    local ns, env = setup()
    local sent = false
    env.onApply = function()
        if sent then return end
        sent = true
        equal(type(SlashCmdList.HEALY), "function", "commands must be ready before native UI loads")
        env:dispatch("ADDON_LOADED", "Blizzard_UnitFrame")
    end
    env:initialize()
    equal(sent, true)
    equal(env.settingsRegistrations, 2, "synchronous native ADDON_LOADED event must not be dropped")
    equal(env.clears, 1)
    equal(env.sizeApplications, 1, "native load notification must not reenter card creation")
end)

test("native visibility retries do not rebuild or resize the standalone cards", function()
    local ns, env = setup()
    env:initialize()
    local sizes, discoveries = env.sizeApplications, env.discoveries
    ns.nativeVisibilityPending = true
    env:tick(0.2)
    equal(env.visibilityRefreshes, 1)
    equal(ns.nativeVisibilityPending, false)
    equal(env.sizeApplications, sizes)
    equal(env.discoveries, discoveries)
    equal(env.refreshes[1], false, "visibility retry must not force an aura refresh")
    env.combat, ns.nativeVisibilityPending = true, true
    env:tick(0.2)
    equal(ns.nativeVisibilityPending, true)
    env.combat = false
    env:tick(0.2)
    equal(ns.nativeVisibilityPending, false)
    equal(env.visibilityRefreshes, 3)
    equal(env.sizeApplications, sizes)
    equal(env.discoveries, discoveries)
end)

test("combat and restriction transitions clear buff hints synchronously", function()
    local ns, env = setup()
    env:initialize()
    for _, event in ipairs({"PLAYER_REGEN_DISABLED", "ADDON_RESTRICTION_STATE_CHANGED"}) do
        local before = env.clears
        env:dispatch(event)
        equal(env.clears, before + 1)
        equal(#env.refreshes, 0, "restriction event must not immediately requery buffs")
    end
    env:tick(0.2)
    equal(env.refreshes[1], false)
end)

test("roster events schedule discovery and a buff refresh on the next health tick", function()
    local ns, env = setup()
    env:initialize()
    env:dispatch("GROUP_ROSTER_UPDATE")
    equal(ns.discoveryPending, true)
    equal(env.discoveries, 0)
    env:tick(0.1)
    equal(#env.refreshes, 0)
    env:tick(0.1)
    equal(env.discoveries, 1)
    equal(env.refreshes[1], true)
end)

test("spellbook events update learned-buff families", function()
    local ns, env = setup()
    env:initialize()
    env:dispatch("SPELLS_CHANGED")
    equal(env.knownUpdates, 2)
    env:dispatch("PLAYER_LOGIN")
    equal(env.knownUpdates, 3)
end)

-- Forever build 71139 reports an empty realm name and no realm ID at login.
local function SimulateForever71139Realm()
    GetBuildInfo = function() return "1.60.1", "71139", "Nov 24 2026", 16001 end
    GetRealmName = function() return "" end
    GetRealmID = function() return nil end
end

test("build 71139 without realm identity initializes and keeps account-wide settings", function()
    local saved = {enabled = true, groupWidth = 240, expireWarningSeconds = 30}
    local ns, env = setup(saved)
    SimulateForever71139Realm()
    env:initialize()
    equal(ns.db, saved)
    equal(ns.db.groupWidth, 240)
    equal(ns.db.expireWarningSeconds, 30)
    equal(ns.active, true)
    equal(env.settingsRegistrations, 1)
    equal(env.sizeApplications, 1)
    equal(SLASH_HEALY1, "/healy")
    equal(type(SlashCmdList.HEALY), "function")
end)

print(string.format("Core tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "core test failures: " .. failed)
