local _, ns = ...
local settings = {}

function ns.NotifySettingsChanged(key)
    -- Also update open controls when a legacy command changes the saved value.
    if settings[key] then settings[key]:NotifyUpdate() end
end

function ns.RegisterSettings()
    if ns.settingsCategory then return true end
    if not ns.db or not Settings or not Settings.RegisterVerticalLayoutCategory then
        return false
    end

    local category = Settings.RegisterVerticalLayoutCategory("Healy")
    local function Register(key, kind, label)
        local setting = Settings.RegisterProxySetting(
            category, "Healy_" .. key, kind, label, ns.defaults[key],
            function() return ns.db[key] end,
            function(value) ns.SetOption(key, value) end
        )
        settings[key] = setting
        return setting
    end

    local enabled = Register("enabled", Settings.VarType.Boolean, "Healy aktivieren")
    local enabledControl = Settings.CreateCheckbox(category, enabled,
        "Zeigt Gruppen- und Raidfenster für Druiden, Paladine, Priester und Schamanen "
        .. "und blendet die alte Gruppenanzeige aus. Einstellungen werden accountweit gespeichert.")

    local health = Register("health", Settings.VarType.Boolean, "Lebenspunkte in Prozent")
    local healthControl = Settings.CreateCheckbox(category, health,
        "Zeigt eine zusätzliche Lebenspunktezahl. Bereits sichtbare Blizzard-Statustexte haben Vorrang.")
    healthControl:SetParentInitializer(enabledControl, function() return enabled:GetValue() end)

    local prediction = Register("hotPrediction", Settings.VarType.Boolean, "HoT-Heilung im Lebensbalken")
    local predictionControl = Settings.CreateCheckbox(category, prediction,
        "Markiert die geschätzte verbleibende eigene HoT-Heilung türkis: "
        .. "Verjüngung, Nachwachsen, Erneuerung oder Springflut. "
        .. "Bereits eingehende Heilung erscheint separat grün. Die HoT-Prognose kann von der tatsächlichen "
        .. "Heilung abweichen, etwa wenn ein HoT im Kampf entfernt wird. "
        .. "Für Paladine bleibt eingehende Heilung aktiv; Schilde gelten nicht als HoT.")
    predictionControl:SetParentInitializer(enabledControl, function()
        local profile = ns.GetClassSpells()
        return enabled:GetValue() and profile ~= nil and profile.hasPeriodicHealing
    end)

    local markers = Register("healMarkers", Settings.VarType.Boolean, "Heilschwellen der Aktionsleiste")
    local markersControl = Settings.CreateCheckbox(category, markers,
        "Zeigt Zaubersymbole bei maximalem Leben minus durchschnittlicher Heilung pro Anwendung. "
        .. "Liegt der Lebensstand links vom Symbol, passt diese Heilmenge ohne durchschnittlichen Overheal. "
        .. "Gelernt werden eigene, lesbare Heilereignisse einschließlich kritischer Heilung und Overheal; "
        .. "HoTs werden pro Anwendung summiert. Ohne Messwerte erscheint keine Markierung.")
    markersControl:SetParentInitializer(enabledControl, function() return enabled:GetValue() end)

    local buffs = Register("buffs", Settings.VarType.Boolean, "Buffs und Buffhinweise anzeigen")
    local buffsControl = Settings.CreateCheckbox(category, buffs,
        "Zeigt Buffsymbole mit nativen Restzeiten und Stapelzahlen auch im Kampf. "
        .. "Eigene HoTs und wichtige Schilde oder Schutzzauber haben feste Plätze im Lebensbalken. "
        .. "Fehlende gelernte Klassenbuffs werden zusätzlich außerhalb des Kampfes markiert.")
    buffsControl:SetParentInitializer(enabledControl, function() return enabled:GetValue() end)

    local function BuffDropdown(key, label, choices, tooltip)
        local setting = Register(key, Settings.VarType.String, label)
        local function Options()
            local options = Settings.CreateControlTextContainer()
            for _, choice in ipairs(choices) do options:Add(unpack(choice)) end
            return options:GetData()
        end
        local control = Settings.CreateDropdown(category, setting, Options, tooltip)
        control:SetParentInitializer(buffsControl, function()
            return enabled:GetValue() and buffs:GetValue()
        end)
        control:AddEvaluateStateCVar(enabled:GetVariable())
    end
    if ns.GetPlayerClass() == "DRUID" then
        BuffDropdown("thorns", "Dornen erinnern für", {
            {"off", "Aus", "Keine Dornen-Erinnerungen anzeigen."},
            {"tank", "Nur Tanks", "Nur Mitglieder mit zugewiesener Tankrolle berücksichtigen."},
            {"all", "Alle Gruppenmitglieder", "Auch ohne zugewiesene Tankrollen an Dornen erinnern."},
        }, "Wähle, bei wem fehlende Dornen angezeigt werden. Ohne Tankrollen eignet sich „Alle Gruppenmitglieder“.")
    elseif ns.GetPlayerClass() == "PALADIN" then
        BuffDropdown("paladinBlessing", "Gewünschter Paladinsegen", {
            {"off", "Aus", "Keine Hinweise auf fehlende Segen."},
            {"auto", "Automatisch", "Weisheit für Mana-Nutzer, Macht für andere; Könige als gelernte Alternative."},
            {"might", "Segen der Macht", "An Macht oder die entsprechende Gruppenvariante erinnern."},
            {"wisdom", "Segen der Weisheit", "An Weisheit oder die entsprechende Gruppenvariante erinnern."},
            {"kings", "Segen der Könige", "An Könige oder die entsprechende Gruppenvariante erinnern."},
        }, "Wähle den gewünschten Segen. Pro Mitglied wird höchstens ein Segen angemahnt; nur gelernte Zauber zählen.")
    end

    local expiring = Register("expiring", Settings.VarType.Boolean, "Auslaufende Buffs anzeigen")
    local expiringControl = Settings.CreateCheckbox(category, expiring,
        "Färbt native Restzeittexte bei bald auslaufenden Buffs gelb, auch im Kampf. "
        .. "Zusätzliche Hinweise auf fehlende Klassenbuffs erscheinen außerhalb des Kampfes bei zugänglichen Daten.")
    expiringControl:SetParentInitializer(buffsControl, function()
        return enabled:GetValue() and buffs:GetValue()
    end)
    expiringControl:AddEvaluateStateCVar(enabled:GetVariable())

    local warning = Register("expireWarningSeconds", Settings.VarType.Number, "Buffwarnung vor Ablauf")
    local warningOptions = Settings.CreateSliderOptions(10, 300, 10)
    warningOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return string.format("%d Sek.", value)
    end)
    local warningControl = Settings.CreateSlider(category, warning, warningOptions,
        "Ab dieser Restzeit wird ein Buff als auslaufend angezeigt. Standard: 60 Sekunden.")
    warningControl:SetParentInitializer(expiringControl, function()
        return enabled:GetValue() and buffs:GetValue() and expiring:GetValue()
    end)
    warningControl:AddEvaluateStateCVar(enabled:GetVariable())
    warningControl:AddEvaluateStateCVar(buffs:GetVariable())

    local function DimensionSlider(key, label, minimum, maximum, step, tooltip)
        local setting = Register(key, Settings.VarType.Number, label)
        local options = Settings.CreateSliderOptions(minimum, maximum, step)
        options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
            return string.format("%d px", value)
        end)
        local control = Settings.CreateSlider(category, setting, options, tooltip)
        control:SetParentInitializer(enabledControl, function() return enabled:GetValue() end)
    end
    DimensionSlider("groupWidth", "Breite der Gruppen-/Raidfenster", 140, 320, 10,
        "Schafft tatsächlich mehr Platz für Namen und Anzeigen, bei gleicher Schriftgröße. "
        .. "Standard: 200 Pixel. Änderungen im Kampf werden danach angewandt.")
    DimensionSlider("groupHeight", "Höhe der Gruppen-/Raidfenster", 60, 100, 4,
        "Legt die Höhe jedes Gruppenfensters fest. Namen, Lebenspunkte und Buffhinweise bekommen "
        .. "eigene Bereiche. Standard: 64 Pixel. Im Bearbeitungsmodus ist die Blizzard-Anzeige zugänglich.")

    Settings.RegisterAddOnCategory(category)
    ns.settingsCategory = category
    return true
end

function ns.OpenSettings()
    if not ns.RegisterSettings() then return false end
    Settings.OpenToCategory(ns.settingsCategory:GetID())
    return true
end
