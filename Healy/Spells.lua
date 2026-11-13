local _, ns = ...

-- Forever, level 60. Rank lists are shared by reminders, native indicators
-- and the own-cast prediction model; spell availability is checked at runtime.
-- Sources (reviewed 2026-11-09):
-- https://github.com/EllesmereGaming/EllesmereUI/blob/main/EllesmereUI_BuffPresets.lua
--   ForeverCatalogue + FOREVER_BUFF_FAMILIES: trainable ranks/group variants,
--   Renew's second aura-rank set and priest/paladin indicator ranks.
-- https://www.curseforge.com/wow/addons/healkit/files/9511930
--   1.4.0 Spells.lua/BuffHelper.lua: healer spells, priest buff families,
--   Riptide 408521; Light and Salvation removed before launch.
-- https://github.com/rgd87/Aptechka/blob/master/config.classic.lua
--   Shadow Protection's three Classic ranks plus its prayer variant.
-- https://github.com/gunba/wow-forever-sim/blob/forever/docs/beta-pass/shaman.md
--   Client-data review: Riptide's Forever ranks 408521/1239242/1239243.
-- https://github.com/Nyte-fyre/NyteLytePaladinToolkit/blob/main/Data/Spells.lua
--   Sanctuary marked removed. No removed blessing or speculative Earth Shield
--   is offered here. Totems are situational, not mandatory group buffs.

local rejuvenation = {774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299}
local regrowth = {8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858}
local renew = {139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315,
    425268, 425269, 425270, 425271, 425272, 425273, 425274, 425275, 425276, 425277}
local powerWordShield = {17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901}
local riptide = {408521, 1239242, 1239243}

ns.classSpells = {
    DRUID = {
        label = "Druide",
        hasPeriodicHealing = true,
        buffKeys = {"mark", "thorns"},
        indicators = {
            {key = "rejuvenation", ids = rejuvenation},
            {key = "regrowth", ids = regrowth},
        },
    },
    PRIEST = {
        label = "Priester",
        hasPeriodicHealing = true,
        buffKeys = {"fortitude", "spirit", "shadowProtection"},
        indicators = {
            {key = "renew", ids = renew},
            {key = "powerWordShield", ids = powerWordShield},
        },
    },
    PALADIN = {
        label = "Paladin",
        hasPeriodicHealing = false,
        buffKeys = {"blessingMight", "blessingWisdom", "blessingKings"},
        indicators = {
            {key = "blessingProtection", ids = {1022, 5599, 10278}},
            {key = "blessingFreedom", ids = {1044}},
        },
    },
    SHAMAN = {
        label = "Schamane",
        hasPeriodicHealing = true,
        buffKeys = {},
        indicators = {{key = "riptide", ids = riptide}},
    },
}

ns.buffFamilies = {
    mark = {
        label = "Mal / Gabe der Wildnis", icon = 136078, class = "DRUID",
        spellIDs = {1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850},
    },
    thorns = {
        label = "Dornen", icon = 136104, class = "DRUID",
        spellIDs = {467, 782, 1075, 8914, 9756, 9910},
    },
    fortitude = {
        label = "Machtwort: Seelenstärke / Gebet der Seelenstärke", class = "PRIEST",
        icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
        spellIDs = {1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564},
    },
    spirit = {
        label = "Göttlicher Wille / Willensgebet", class = "PRIEST",
        icon = "Interface\\Icons\\Spell_Holy_DivineSpirit",
        spellIDs = {14752, 14818, 14819, 27841, 27681},
    },
    shadowProtection = {
        label = "Schattenschutz / Gebet des Schattenschutzes", class = "PRIEST",
        icon = "Interface\\Icons\\Spell_Shadow_AntiShadow",
        spellIDs = {976, 10957, 10958, 27683},
    },
    blessingMight = {
        label = "Segen der Macht", class = "PALADIN",
        icon = "Interface\\Icons\\Spell_Holy_FistOfJustice",
        spellIDs = {19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916},
    },
    blessingWisdom = {
        label = "Segen der Weisheit", class = "PALADIN",
        icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
        spellIDs = {19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918},
    },
    blessingKings = {
        label = "Segen der Könige", class = "PALADIN",
        icon = "Interface\\Icons\\Spell_Magic_MageArmor",
        spellIDs = {20217, 25898},
    },
}

-- Only predictable single-target periodic healing belongs in this map.
-- Shields, triggered heals, direct heals and totems never become HoT totals.
ns.periodicSpells = {}
for key, ids in pairs({rejuvenation = rejuvenation, regrowth = regrowth,
    renew = renew, riptide = riptide}) do
    for _, spellID in ipairs(ids) do ns.periodicSpells[spellID] = key end
end

local function Secret(value)
    return issecretvalue and issecretvalue(value) or false
end

-- Prefer the supported player spell bank; use the legacy shim only if absent.
-- Unreadable or failed queries stay unknown rather than guessing knowledge.
function ns.IsPlayerSpellKnown(spellID)
    local query = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    if type(query) ~= "function" then return nil end
    local ok, known = pcall(query, spellID)
    if ok and not Secret(known) and type(known) == "boolean" then return known end
end

function ns.GetPlayerClass()
    if not UnitClass then return nil end
    local ok, _, class = pcall(UnitClass, "player")
    if ok and not Secret(class) and type(class) == "string" then return class end
end

function ns.IsSupportedClass(class)
    return not Secret(class) and type(class) == "string" and ns.classSpells[class] ~= nil
end

function ns.GetClassSpells()
    local class = ns.GetPlayerClass()
    if ns.IsSupportedClass(class) then return ns.classSpells[class] end
end
