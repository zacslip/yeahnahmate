-- The Ladder probe (/ynm dev ladderprobe): counts kills (mine, others', hidden), deaths, AFK, flights,
-- levels and time played, reads my row after a fight, finds the level challenges and their dates, and
-- never trips over a secret value or keeps another player's name.
YeahNahMateDB = nil
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
Tick(5)
local P = ns.LadderProbe
local ME = "Player-1-ME"
UnitGUID = function(u) if u == "player" then return ME elseif u == "pet" then return "Pet-0-1" end end
local inside, isAfk, taxi = false, false, false
IsInInstance = function() return inside, inside and "party" or "none" end
UnitIsAFK = function() return isAfk end
UnitOnTaxi = function() return taxi end
local s = P.Store()
local function N(k) return P.Store().counts[k] or 0 end
local SECRET = SecretInfo({ x = "hidden" }, { "x" }).x
check(issecretvalue(SECRET), "the stub makes a secret")

-- Off: hears nothing.
FireEvent("PLAYER_DEAD")
check(N("deathOutside") == 0 and not P.On(), "off until switched on")
SlashCmdList.YEAHNAHMATE("dev ladderprobe on")
check(P.On() and s.events.PARTY_KILL == "listening", "on: listening")

-- Kills.
FireEvent("PARTY_KILL", ME, "Creature-0-1-2-3-99-A")
FireEvent("PARTY_KILL", "Player-1-BLUEY", "Creature-0-1-2-3-99-B")
FireEvent("PARTY_KILL", "Pet-0-1", "Creature-0-1-2-3-99-C")
check(N("killMineOutside") == 1 and N("killOtherOutside") == 1 and N("killPetOutside") == 1, "mine, another's and my pet's kills told apart")
inside = true
FireEvent("PARTY_KILL", SECRET, SECRET)
FireEvent("PARTY_KILL", ME, SECRET)
check(N("killHiddenInside") == 1 and N("killMineInside") == 1, "a hidden killer in a dungeon is counted as hidden")
FireEvent("PLAYER_DEAD")
check(N("deathInside") == 1, "a death in a dungeon")
inside = false

-- AFK and a flight, timed.
Tick(2)
isAfk = true; FireEvent("PLAYER_FLAGS_CHANGED", "player"); Tick(90)
isAfk = false; FireEvent("PLAYER_FLAGS_CHANGED", "player")
taxi = true; Tick(60); taxi = false; Tick(2)
check(N("afkOn") == 1 and N("afkOff") == 1 and N("flight") == 1, "one AFK spell and one flight")
local text = table.concat(s.rows, "\n")
check(text:find("AFK off: event, after 90 s", 1, true) and text:find("Flight: landed after", 1, true), "both with how long")
isAfk = SECRET; Tick(2)
check(N("afkSecret") > 0, "a secret AFK flag is counted, not compared")
isAfk = false; Tick(2)

-- Time played, a level, one-hit amounts.
FireEvent("TIME_PLAYED_MSG", 90000, 3600)
FireEvent("PLAYER_LEVEL_UP", 35)
FireEvent("UNIT_COMBAT", "target", "WOUND", "CRITICAL", 412, 1)
FireEvent("UNIT_COMBAT", "target", "WOUND", "", SECRET, 1)
FireEvent("UNIT_COMBAT", "nameplate3", "WOUND", "", 9999, 1)
check(N("played") == 1 and N("level") == 1, "time played and a level up")
check(s.biggest["hit target WOUND"] == 412 and N("hit target SECRET") == 1, "one hit's amount, readable or not")

-- After a fight: my row, with names left out.
C_DamageMeter = {
    GetAvailableCombatSessions = function() return { { sessionID = 7, durationSeconds = 12 } } end,
    GetCombatSessionSourceFromID = function(id, kind, guid)
        return { totalAmount = 500 + kind, name = "Bluey Heeler", combatSpells = { { spellID = 1, totalAmount = SECRET, creatureName = "Boar" } } }
    end,
}
FireEvent("PLAYER_REGEN_ENABLED"); Tick(2)
local f = s.fights[1]
check(f and f.DamageDone:find("totalAmount=number:500", 1, true) and f.Absorbs:find("504", 1, true), "damage and absorbs of the fight read")
check(f.DamageDone:find("totalAmount=SECRET", 1, true) and not f.DamageDone:find("Bluey", 1, true) and not f.DamageDone:find("Boar", 1, true),
    "secrets marked, names left out")

-- Check now: the level challenges with dates, the statistics, and time played asked for once.
local asked = 0
RequestTimePlayed = function() asked = asked + 1 end
GetCategoryList = function() return { 1 } end
GetStatisticsCategoryList = function() return { 2 } end
GetCategoryNumAchievements = function(cat) return cat == 1 and 2 or 1 end
GetAchievementInfo = function(cat, i)
    if cat == 2 then return 60, "Total deaths" end
    if i == 1 then return 501, "Master Warrior", 1, true, 12, 21, 26, "Reach level 60 as a Warrior.", 0, 1, "", false, true end
    return 502, "Gone Fishing", 1, false, nil, nil, nil, "Catch a fish."
end
GetStatistic = function() return "37" end
SlashCmdList.YEAHNAHMATE("dev ladderprobe check")
local c = P.Store().check
check(#c.legacy == 1 and c.legacy[1]:find("month number:12 day number:21 year number:26", 1, true), "the level 60 challenge with its date")
check(c.stats[1] == "60 Total deaths = string:37", "a statistic from before the addon")
check(asked == 1, "time played asked for once")
local kept = 0
for _, x in pairs(P.Store().checks) do if x == c then kept = kept + 1 end end
check(kept == 1, "kept under this character's class and level")
GetCategoryList = nil
SlashCmdList.YEAHNAHMATE("dev ladderprobe check")
check(P.Store().check.legacyResult == "functions missing", "no achievements on this client: said, no error")

-- The list the console shows.
local done = 0
for _, x in ipairs(P.List()) do if x[2] then done = done + 1 end end
check(done == #P.List(), "every step ticked off (" .. done .. " of " .. #P.List() .. ")")
SlashCmdList.YEAHNAHMATE("dev ladderprobe clear")
check(P.On() and N("level") == 0, "clear forgets the answers but stays on")
SlashCmdList.YEAHNAHMATE("dev ladderprobe off")
FireEvent("PLAYER_DEAD")
check(N("deathOutside") == 0 and not P.On(), "off again")
P.Check()
FireEvent("TIME_PLAYED_MSG", 90000, 3600)
FireEvent("PLAYER_DEAD")
check(P.Store().check.played == "number:90000 | number:3600" and N("deathOutside") == 0, "Check now hears time played with Watch off")
check(#(ns.db.errors or {}) == 0, "no errors kept")
