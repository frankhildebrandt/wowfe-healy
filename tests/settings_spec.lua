-- Settings contracts with the real Healy Settings/Core integration (Lua 5.1).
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

local function setup(saved, deferred, class)
    local env = {settings = {}, controls = {}, refreshes = 0, registrations = 0,
        categories = 0, class = class or "DRUID", messages = {}, opens = 0, sizeApplications = 0}
    local function makeControl(category, setting, tooltip, kind, options)
        equal(category, env.category)
        assert(type(tooltip) == "string" and tooltip ~= "", "explanation required")
        local control = {kind = kind, options = options, evaluateVariables = {}}
        function control:SetParentInitializer(parent, predicate)
            self.parent, self.predicate = parent, predicate
        end
        function control:AddEvaluateStateCVar(variable)
            self.evaluateVariables[#self.evaluateVariables + 1] = variable
        end
        env.controls[setting.variable] = control
        return control
    end
    local api = {VarType = {Boolean = "boolean", String = "string", Number = "number"}}
    MinimalSliderWithSteppersMixin = {Label = {Left = 1, Right = 2, Top = 3}}
    function api.RegisterVerticalLayoutCategory(name)
        equal(name, "Healy")
        env.categories = env.categories + 1
        env.category = {GetID = function() return 7301 end}
        return env.category
    end
    function api.RegisterProxySetting(category, variable, kind, name, default, getter, setter)
        equal(category, env.category)
        equal(type(default), kind, "declared setting type")
        assert(type(name) == "string" and name ~= "")
        assert(not env.settings[variable], "duplicate global setting variable")
        local setting = {variable = variable, kind = kind, name = name, default = default, notifications = 0}
        function setting:GetVariable() return variable end
        function setting:GetValue() return getter() end
        function setting:SetValue(value)
            equal(type(value), kind, "native value type")
            if getter() ~= value then setter(value) end
        end
        function setting:SetValueToDefault() self:SetValue(default) end
        function setting:NotifyUpdate()
            self.notifications = self.notifications + 1
            self.lastNotifiedValue = getter()
        end
        env.settings[variable] = setting
        return setting
    end
    function api.CreateCheckbox(category, setting, tooltip)
        return makeControl(category, setting, tooltip, "checkbox")
    end
    function api.CreateDropdown(category, setting, options, tooltip)
        equal(type(options), "function", "native dropdown option provider")
        return makeControl(category, setting, tooltip, "dropdown", options)
    end
    function api.CreateSliderOptions(minimum, maximum, step)
        local options = {minimum = minimum, maximum = maximum, step = step, formatters = {}}
        function options:SetLabelFormatter(label, formatter)
            equal(type(formatter), "function", "native slider label formatter")
            self.formatters[label] = formatter
        end
        return options
    end
    function api.CreateSlider(category, setting, options, tooltip)
        assert(type(options.minimum) == "number" and type(options.maximum) == "number")
        assert(type(options.step) == "number")
        return makeControl(category, setting, tooltip, "slider", options)
    end
    function api.CreateControlTextContainer()
        local container = {data = {}}
        function container:Add(value, label, tooltip)
            self.data[#self.data + 1] = {value = value, label = label, tooltip = tooltip}
        end
        function container:GetData() return self.data end
        return container
    end
    function api.RegisterAddOnCategory(category)
        equal(category, env.category)
        env.registrations = env.registrations + 1
    end
    function api.OpenToCategory(id)
        equal(id, 7301, "use the registered category ID")
        env.opens = env.opens + 1
    end
    Settings = not deferred and api or nil
    HealyDB = saved
    SlashCmdList = {}
    CompactUnitFrame_SetUnit, CompactUnitFrame_SetUpFrame, PartyFrame = nil, nil, nil
    CreateFrame = function()
        local frame = {scripts = {}}
        function frame:RegisterEvent() end
        function frame:SetScript(event, callback) self.scripts[event] = callback end
        env.events = frame
        return frame
    end
    UnitClass = function() return "Druide", env.class end
    DEFAULT_CHAT_FRAME = {AddMessage = function(_, message)
        env.messages[#env.messages + 1] = message
    end}
    GetBuildInfo = function() return "1.60.1", "70790", "date", 16001 end
    local ns = {}
    ns.UpdateKnownBuffs = function() end
    ns.DiscoverFrames = function() ns.discoveryPending = false end
    ns.ClearBuffs = function() env.cleared = true end
    ns.RefreshAuraSettings = function() end
    ns.ClearHealPredictions = function() end
    ns.RefreshFrames = function(checkBuffs)
        equal(checkBuffs, true, "settings should apply to all indicators immediately")
        env.refreshes = env.refreshes + 1
    end
    ns.CanCheckBuffs = function() return true end
    ns.CountFrames = function() return 4 end
    ns.ApplyFrameSize = function() env.sizeApplications = env.sizeApplications + 1 end
    ns.HandleHealPredictionEvent = function() end
    assert(loadfile("Healy/Spells.lua"))("Healy", ns)
    assert(loadfile("Healy/Settings.lua"))("Healy", ns)
    assert(loadfile("Healy/Core.lua"))("Healy", ns)
    function env:dispatch(event, argument)
        self.events.scripts.OnEvent(self.events, event, argument)
    end
    function env:initialize() self:dispatch("ADDON_LOADED", "Healy") end
    function env:loadSettingsAPI() Settings = api; self:dispatch("ADDON_LOADED", "Blizzard_Settings") end
    return ns, env
end

test("native AddOns category includes the HoT prediction switch", function()
    local ns, env = setup()
    env:initialize()
    equal(env.registrations, 1)
    equal(env.controls.Healy_enabled.kind, "checkbox")
    equal(env.controls.Healy_health.kind, "checkbox")
    equal(env.controls.Healy_hotPrediction.kind, "checkbox")
    equal(env.controls.Healy_healMarkers.kind, "checkbox")
    equal(env.controls.Healy_buffs.kind, "checkbox")
    equal(env.controls.Healy_thorns.kind, "dropdown")
    equal(env.controls.Healy_expiring.kind, "checkbox")
    equal(env.controls.Healy_expireWarningSeconds.kind, "slider")
    equal(env.controls.Healy_groupWidth.kind, "slider")
    equal(env.controls.Healy_groupHeight.kind, "slider")
    equal(env.controls.Healy_groupScale, nil, "obsolete scaling must not be exposed")
    local count = 0
    for key, value in pairs(ns.defaults) do
        local setting = env.settings["Healy_" .. key]
        if key ~= "paladinBlessing" then
            count = count + 1
            equal(setting:GetValue(), value)
            equal(setting.default, value)
        else equal(setting, nil, "a druid does not get paladin-only controls") end
    end
    equal(count, 10)
    equal(env.refreshes, 0, "opening/registration must not reset saved settings")
end)

test("registration and repeated opening preserve existing preferences without duplicates", function()
    local saved = {enabled = false, health = false, buffs = true, thorns = "all",
        expiring = false, expireWarningSeconds = 120, groupWidth = 280, groupHeight = 80}
    local ns, env = setup(saved)
    env:initialize()
    ns.RegisterSettings()
    ns.OpenSettings()
    ns.OpenSettings()
    env:dispatch("ADDON_LOADED", "OtherAddon")
    equal(env.categories, 1)
    equal(env.registrations, 1)
    equal(env.opens, 2)
    equal(env.settings.Healy_enabled:GetValue(), false)
    equal(env.settings.Healy_health:GetValue(), false)
    equal(env.settings.Healy_thorns:GetValue(), "all")
    equal(env.settings.Healy_expiring:GetValue(), false)
    equal(env.settings.Healy_expireWarningSeconds:GetValue(), 120)
    equal(env.settings.Healy_groupWidth:GetValue(), 280)
    equal(env.settings.Healy_groupHeight:GetValue(), 80)
    equal(ns.db, saved)
end)

test("heal thresholds can be disabled independently and follow the master setting", function()
    local ns, env = setup()
    env:initialize()
    local control = env.controls.Healy_healMarkers
    equal(control.parent, env.controls.Healy_enabled)
    equal(control.predicate(), true)
    env.settings.Healy_healMarkers:SetValue(false)
    equal(ns.db.healMarkers, false)
    equal(ns.db.hotPrediction, true)
    env.settings.Healy_enabled:SetValue(false)
    equal(control.predicate(), false)
    env.settings.Healy_enabled:SetValue(true)
    equal(ns.db.healMarkers, false)
end)

test("checkbox interaction saves and applies immediately without chat commands", function()
    local ns, env = setup()
    env:initialize()
    env.settings.Healy_health:SetValue(false)
    equal(ns.db.health, false)
    equal(env.refreshes, 1)
    env.settings.Healy_buffs:SetValue(false)
    equal(ns.db.buffs, false)
    equal(env.refreshes, 2)
    env.settings.Healy_enabled:SetValue(false)
    equal(ns.active, false)
    equal(ns.db.enabled, false)
    equal(env.refreshes, 3)
    env.settings.Healy_enabled:SetValue(true)
    equal(ns.active, true)
    equal(env.refreshes, 4)
    equal(#env.messages, 0, "UI changes must not produce chat-command output")
end)

test("native sliders expose seconds and real pixel dimensions with readable current values", function()
    local _, env = setup()
    env:initialize()
    local warning = env.controls.Healy_expireWarningSeconds.options
    equal(warning.minimum, 10)
    equal(warning.maximum, 300)
    equal(warning.step, 10)
    local width = env.controls.Healy_groupWidth.options
    equal(width.minimum, 140)
    equal(width.maximum, 320)
    equal(width.step, 10)
    local height = env.controls.Healy_groupHeight.options
    equal(height.minimum, 60)
    equal(height.maximum, 100)
    equal(height.step, 4)
    equal(env.settings.Healy_groupWidth.name, "Breite der Gruppen-/Raidfenster")
    equal(env.settings.Healy_groupHeight.name, "Höhe der Gruppen-/Raidfenster")
    for _, value in ipairs({{warning, 60}, {width, 200, "px"}, {height, 64, "px"}}) do
        local formatter = value[1].formatters[MinimalSliderWithSteppersMixin.Label.Right]
        equal(type(formatter), "function")
        local label = formatter(value[2])
        equal(type(label), "string")
        equal(label:find(tostring(value[2]), 1, true) ~= nil, true)
        if value[3] then equal(label:find(value[3], 1, true) ~= nil, true) end
    end
end)

test("expiration checkbox and sliders save and apply through the native UI", function()
    local ns, env = setup()
    env:initialize()
    local beforeSizes = env.sizeApplications
    env.settings.Healy_expiring:SetValue(false)
    equal(ns.db.expiring, false)
    env.settings.Healy_expireWarningSeconds:SetValue(30)
    equal(ns.db.expireWarningSeconds, 30)
    env.settings.Healy_groupWidth:SetValue(280)
    equal(ns.db.groupWidth, 280)
    env.settings.Healy_groupHeight:SetValue(80)
    equal(ns.db.groupHeight, 80)
    equal(env.refreshes, 4)
    equal(env.sizeApplications - beforeSizes, 4)
    equal(#env.messages, 0)
end)

test("dropdown exposes all reminder modes and persists their underlying values", function()
    local ns, env = setup()
    env:initialize()
    local options = env.controls.Healy_thorns.options()
    equal(#options, 3)
    local labels = {off = "Aus", tank = "Nur Tanks", all = "Alle Gruppenmitglieder"}
    for _, option in ipairs(options) do
        equal(option.label, labels[option.value])
        env.settings.Healy_thorns:SetValue(option.value)
        equal(ns.db.thorns, option.value)
    end
    equal(env.refreshes, 3)
end)

test("master and buff dependencies disable controls while retaining child choices", function()
    local ns, env = setup()
    env:initialize()
    local health, buffs, thorns = env.controls.Healy_health, env.controls.Healy_buffs, env.controls.Healy_thorns
    equal(health.parent, env.controls.Healy_enabled)
    equal(buffs.parent, env.controls.Healy_enabled)
    equal(thorns.parent, buffs)
    equal(thorns.evaluateVariables[1], "Healy_enabled", "also observe the master setting")
    equal(thorns.predicate(), true)
    env.settings.Healy_buffs:SetValue(false)
    equal(thorns.predicate(), false)
    equal(health.predicate(), true)
    env.settings.Healy_buffs:SetValue(true)
    env.settings.Healy_enabled:SetValue(false)
    equal(health.predicate(), false)
    equal(buffs.predicate(), false)
    equal(thorns.predicate(), false)
    equal(ns.db.health, true)
    equal(ns.db.buffs, true)
    equal(ns.db.thorns, "tank")
    env.settings.Healy_enabled:SetValue(true)
    equal(health.predicate(), true)
    equal(buffs.predicate(), true)
    equal(thorns.predicate(), true)
end)

test("expiration and dimension control dependencies follow all ancestors without losing saved values", function()
    local ns, env = setup()
    env:initialize()
    local enabled = env.controls.Healy_enabled
    local buffs, expiring = env.controls.Healy_buffs, env.controls.Healy_expiring
    local warning = env.controls.Healy_expireWarningSeconds
    local width, height = env.controls.Healy_groupWidth, env.controls.Healy_groupHeight
    equal(expiring.parent, buffs)
    equal(warning.parent, expiring)
    equal(width.parent, enabled)
    equal(height.parent, enabled)
    equal(expiring.predicate(), true)
    equal(warning.predicate(), true)
    equal(width.predicate(), true)
    equal(height.predicate(), true)
    local observed = {}
    for _, variable in ipairs(warning.evaluateVariables) do observed[variable] = true end
    equal(observed.Healy_enabled, true, "threshold must observe master changes")
    equal(observed.Healy_buffs, true, "threshold must observe buff changes")
    env.settings.Healy_expiring:SetValue(false)
    equal(warning.predicate(), false)
    equal(expiring.predicate(), true)
    equal(width.predicate(), true)
    equal(height.predicate(), true)
    env.settings.Healy_expiring:SetValue(true)
    env.settings.Healy_buffs:SetValue(false)
    equal(expiring.predicate(), false)
    equal(warning.predicate(), false)
    equal(width.predicate(), true)
    equal(height.predicate(), true)
    env.settings.Healy_buffs:SetValue(true)
    env.settings.Healy_enabled:SetValue(false)
    equal(expiring.predicate(), false)
    equal(warning.predicate(), false)
    equal(width.predicate(), false)
    equal(height.predicate(), false)
    equal(ns.db.expiring, true)
    equal(ns.db.expireWarningSeconds, 60)
    equal(ns.db.groupWidth, 200)
    equal(ns.db.groupHeight, 64)
    env.settings.Healy_enabled:SetValue(true)
    equal(expiring.predicate(), true)
    equal(warning.predicate(), true)
    equal(width.predicate(), true)
    equal(height.predicate(), true)
end)

test("native defaults restore all settings through the same live update path", function()
    local ns, env = setup({enabled = false, health = false, buffs = false, thorns = "off",
        expiring = false, expireWarningSeconds = 120, groupWidth = 280, groupHeight = 80})
    env:initialize()
    for key in pairs(ns.defaults) do
        local setting = env.settings["Healy_" .. key]
        if setting then setting:SetValueToDefault() end
    end
    equal(ns.db.enabled, true)
    equal(ns.db.health, true)
    equal(ns.db.buffs, true)
    equal(ns.db.thorns, "tank")
    equal(ns.db.expiring, true)
    equal(ns.db.expireWarningSeconds, 60)
    equal(ns.db.groupWidth, 200)
    equal(ns.db.groupHeight, 64)
    equal(ns.active, true)
    equal(env.refreshes, 8, "the new prediction default was already enabled")
end)

test("legacy command changes notify an already open UI without a refresh loop", function()
    local ns, env = setup()
    env:initialize()
    SlashCmdList.HEALY("leben aus")
    equal(env.settings.Healy_health:GetValue(), false)
    equal(env.settings.Healy_health.lastNotifiedValue, false)
    equal(env.settings.Healy_health.notifications, 1)
    equal(env.refreshes, 1)
    SlashCmdList.HEALY("leben aus")
    equal(env.refreshes, 1, "unchanged setting must not reapply")
    equal(env.settings.Healy_health.notifications, 1)
end)

test("bare slash alias opens the native category instead of listing commands", function()
    local _, env = setup()
    env:initialize()
    SlashCmdList.HEALY("")
    equal(env.opens, 1)
    equal(#env.messages, 0)
end)

test("a late Settings API can register after the saved configuration is ready", function()
    local ns, env = setup(nil, true)
    env:initialize()
    equal(ns.db.thorns, "tank")
    equal(env.registrations, 0)
    equal(ns.OpenSettings(), false)
    env:loadSettingsAPI()
    equal(env.registrations, 1)
    equal(ns.OpenSettings(), true)
    equal(env.opens, 1)
end)

test("configuring a nonhealer class never activates healing frames", function()
    local ns, env = setup({enabled = false, health = true, buffs = true, thorns = "tank"})
    env.class = "MAGE"
    env:initialize()
    env.settings.Healy_enabled:SetValue(true)
    equal(ns.db.enabled, true)
    equal(ns.active, false)
    equal(env.registrations, 1, "settings remain accessible on every character")
end)

test("paladins get a single blessing selector and no druid-only reminders", function()
    local ns, env = setup(nil, false, "PALADIN")
    env:initialize()
    equal(ns.active, true)
    equal(env.controls.Healy_thorns, nil)
    equal(env.controls.Healy_hotPrediction.predicate(), false, "paladins keep native incoming heals without a fabricated HoT model")
    local control = env.controls.Healy_paladinBlessing
    equal(control.kind, "dropdown"); equal(control.parent, env.controls.Healy_buffs)
    local choices = control.options()
    equal(#choices, 5)
    for _, option in ipairs(choices) do
        env.settings.Healy_paladinBlessing:SetValue(option.value)
        equal(ns.db.paladinBlessing, option.value)
    end
    env.settings.Healy_buffs:SetValue(false); equal(control.predicate(), false)
end)

test("priests and shamans see relevant common settings without other classes' reminders", function()
    for _, class in ipairs({"PRIEST", "SHAMAN"}) do
        local ns, env = setup(nil, false, class)
        env:initialize()
        equal(ns.active, true)
        equal(env.controls.Healy_thorns, nil); equal(env.controls.Healy_paladinBlessing, nil)
        equal(env.controls.Healy_hotPrediction.kind, "checkbox")
        equal(env.controls.Healy_hotPrediction.predicate(), true)
    end
end)

print(string.format("Settings tests: %d passed, %d failed", passed, failed))
assert(failed == 0, "settings test failures: " .. failed)
