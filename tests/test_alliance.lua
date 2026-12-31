-- An Alliance guild new to the addon: every tab opens, with Alliance dungeons and clans, no errors.
math.randomseed(45)
YeahNahMateDB = nil
FAKE.myRank = 0
FAKE.guild = "The Good Sorts"
function UnitFactionGroup() return "Alliance", "Alliance" end
function UnitRace() return "Night Elf", "NightElf", 4 end
NEW_GUILD = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
NEW_GUILD = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
ns.settings.sharePosition, ns.settings.shareProfessions = true, true
local RACES = { "Human", "Dwarf", "Gnome" }
for i, who in ipairs({ "Bluey Heeler", "Chilli Heeler", "Bingo Heeler" }) do
    INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION, ra = RACES[i], ro = "h" }), "GUILD", who)
end
Tick(20)
local UI, F = ns.UI, ns.Features
local function Everywhere(what)
    for _, tab in ipairs({ "home", "breakdown", "roster", "calendar", "clans", "raids", "dungeons", "professions", "ask", "streamers", "ladder", "info", "gm", "leveling", "settings" }) do
        UI.Open(tab); Tick(1)
    end
    for i = 1, 4 do UI.OpenGM(({ "managers", "moderators", "welcome", "features" })[i]); Tick(1) end
    check(#ERRORS == 0, what .. ": every tab opens (" .. (ERRORS[1] or "none") .. ")")
end
Everywhere("Alliance")
F.Set("clans", true); Tick(1)
check(F.On("clans"), "the guild master turns Clans on")
Everywhere("Alliance with Clans")
local races = {}
for _, c in ipairs((ns.Clans.List())) do races[c.race] = true end
check(races.NightElf and races.Human and races.Dwarf and races.Gnome, "a clan for each Alliance race")
-- Dungeons: Alliance's own, not Horde's.
local names = {}
for _, d in ipairs(ns.Dungeons.MyList()) do names[d.key or d[1]] = true end
check(names.stocks and names.hot and not names.rfc, "The Stockade and Hall of Thanes, not Ragefire Chasm")
