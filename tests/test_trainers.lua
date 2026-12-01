-- Recipe levels read from profession trainers (Trainers.lua): matching rows to recipes, what's kept,
-- sharing only when professions are shared, and catching up.
YeahNahMateDB = nil
FAKE.roster = {
    { "Ned Jones", "Guild Master", 0, 22, "Shaman", "The Barrens", "", "", true, 0, "SHAMAN", 0, 0, false, false, 3, "Player-6797-0000NED1" },
    { "Bluey Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "WARRIOR" },
    { "Bandit Heeler", "Member", 3, 20, "x", "Durotar", "", "", true, 0, "MAGE" },
}
FAKE.spells[3326] = "Coarse Grinding Stone"
FAKE.spells[18560] = "Mooncloth"                -- exact: 230
FAKE.spells[3861], FAKE.spells[439094] = "Long Silken Cloak", "Long Silken Cloak"   -- two recipes, one name
FAKE.spells[2577], FAKE.spells[2578] = "Mining", "Mining"

local ns = LoadAddon("YeahNahMate", "YeahNahMate")
local Ser = LibStub("AceSerializer-3.0")
local T, P = ns.Trainers, ns.Prof

-- A fake trainer: rows of { name, profession, level, item }.
local rows, tradeskill, filters = {}, true, 0
function IsTradeskillTrainer() return tradeskill end
function GetNumTrainerServices() return #rows end
function GetTrainerServiceInfo(i) return rows[i][1], "available" end
function GetTrainerServiceSkillReq(i) return rows[i][2], rows[i][3], true end
function GetTrainerServiceItemLink(i) return rows[i][4] and ("|Hitem:" .. rows[i][4] .. "::::|h[x]|h") or nil end
function SetTrainerServiceTypeFilter() filters = filters + 1 end
function BuyTrainerService() filters = filters + 1 end

local sent = {}
ns.Listen("SENT", function(msg, channel, target)
    if msg.t == "TRN" or (msg.t == "REQ" and msg.w == "TRN") then
        sent[#sent + 1] = { m = msg, c = channel, to = target }
    end
end)
local function Get(t, channel)
    local out = {}
    for _, s in ipairs(sent) do if s.m.t == t and s.c == channel then out[#out + 1] = s end end
    return out
end
local function Say(msg, channel, from)
    msg.v = 1
    INJECT("YNM", Ser:Serialize(msg), channel, from)
    Deliver()
end
local function Open(list)
    rows = list
    FireEvent("TRAINER_SHOW")
    Tick(1)
    FireEvent("TRAINER_CLOSED")
end
local function R(level, ago) return (GetServerTime() - (ago or 0)) * 1000 + level end

LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(70)

---------------------------------------------------------------------------------------------------
-- Reading

local s, e = P.RecipeSkill(3326)
check(s == ns.RecipeSkillEst[3326] and e == true, "before any trainer: the estimate")
local stone = ns.RecipeItem[3326]
tradeskill = false
Open({ { "Coarse Grinding Stone", "Blacksmithing", 50, stone } })
check(T.Level(3326) == nil, "a class trainer is ignored")
tradeskill = true
rows = { { "Coarse Grinding Stone", "Blacksmithing", 50, stone } }
FireEvent("TRAINER_SHOW")
FireEvent("TRAINER_CLOSED")
Tick(2)
check(T.Level(3326) == nil, "closed straight away: nothing read")

Open({
    { "Coarse Grinding Stone", "Blacksmithing", 50, stone },
    { "Mooncloth", "Tailoring", 1, ns.RecipeItem[18560] },
    { "Long Silken Cloak", "Tailoring", 185 },
    { "Mining", "Mining", 60 },
    { "Nobody Knows This", "Tailoring", 10 },
    { "No Level", nil, nil },
    { "Coarse Grinding Stone", "Blacksmithing", 0, stone },
    { "Coarse Grinding Stone", "Blacksmithing", 5000, stone },
})
s, e = P.RecipeSkill(3326)
check(s == 50 and e == false, "read from the trainer: 50, no ~")
s, e = P.RecipeSkill(18560)
check(s == 230 and e == false and ns.db.trainerLevels[18560] == nil, "the game's files always win")
check(T.Level(3861) == nil and T.Level(439094) == nil, "two recipes with one name and no item: left out")
check(T.Level(2577) == nil and T.Level(2578) == nil, "Mining (several spells): left out")
local seen = ns.db.probe.trainer
check(seen.read == 1 and seen.new == 1 and seen.exactOther == 1 and seen.missedN == 3, "what it read is noted for checking")
check(filters == 0, "filters aren't touched and nothing is learned")

if ns.RecipeItem[3861] ~= ns.RecipeItem[439094] and ns.RecipeSkillEst[3861] then
    Open({ { "Long Silken Cloak", "Tailoring", 185, ns.RecipeItem[3861] } })
    check(T.Level(3861) == 185 and T.Level(439094) == nil, "the item tells two recipes with one name apart")
end
Open({ { "Coarse Grinding Stone", "Blacksmithing", 75, 999999 } })
check(T.Level(3326) == 50, "the right name but another item: left out")
local before = ns.db.trainerLevels[3326]
Tick(5)
Open({ { "Coarse Grinding Stone", "Blacksmithing", 50, stone } })
check(ns.db.trainerLevels[3326] > before and ns.db.probe.trainer.new == 0, "the same level again only makes mine newer")
before = ns.db.trainerLevels[3326]

---------------------------------------------------------------------------------------------------
-- Sharing

Tick(30)
check(#Get("TRN", "GUILD") == 0, "professions not shared: nothing goes to the guild")
ns.settings.shareProfessions = true
ns.Fire("SETTINGS")
Tick(15)
local out = Get("TRN", "GUILD")
check(#out == 1 and out[1].m.l[3326] == before, "sharing switched on: what I read goes out")
local fields = {}
for k in pairs(out[1].m) do fields[#fields + 1] = k end
table.sort(fields)
check(table.concat(fields, " ") == "l t v", "only levels are sent: " .. table.concat(fields, " "))
ns.Fire("SETTINGS")
Tick(15)
check(#Get("TRN", "GUILD") == 1, "and only once")
local old = before
Open({ { "Coarse Grinding Stone", "Blacksmithing", 50, stone } })
Tick(15)
check(#Get("TRN", "GUILD") == 1, "read again, the same level: nothing sent")
-- Someone else read another level between my two readings (and I only hear of it now).
Say({ t = "TRN", l = { [3326] = old + 1000 + 25 } }, "GUILD", "Bluey Heeler")
check(T.Level(3326) == 50, "my newest reading still counts")
Tick(15)
out = Get("TRN", "GUILD")
check(#out == 2 and out[2].m.l[3326] == ns.db.trainerLevels[3326], "and it goes out, so the guild has it too")

---------------------------------------------------------------------------------------------------
-- Receiving

Say({ t = "TRN", l = { [3326] = R(40, 50000) } }, "GUILD", "Bluey Heeler")
check(T.Level(3326) == 50, "an older reading doesn't replace a newer one")
Say({ t = "TRN", l = { [3326] = R(60) } }, "GUILD", "Bluey Heeler")
check(T.Level(3326) == 60, "a newer one does")
Say({ t = "TRN", l = { [3326] = R(70, -5000) } }, "GUILD", "Bluey Heeler")
check(T.Level(3326) == 60, "one from the future is refused")
Say({ t = "TRN", l = { [3326] = R(0), [18560] = R(5), [5] = R(5), x = R(5), [2577] = "junk", [2578] = 0 / 0, [3861] = 1e300 } },
    "GUILD", "Bluey Heeler")
Say({ t = "TRN", l = "junk" }, "GUILD", "Bluey Heeler")
check(T.Level(3326) == 60 and T.Level(5) == nil and P.RecipeSkill(18560) == 230, "junk, exact and unknown recipes are refused")
Say({ t = "TRN", l = { [3326] = R(80) } }, "WHISPER", "Bandit Heeler")
check(T.Level(3326) == 60, "copies we didn't ask for are dropped")

-- A level only I hold, from a slightly fast clock: what I read at a trainer still replaces it.
Say({ t = "TRN", l = { [3326] = R(65, -300) } }, "GUILD", "Bluey Heeler")
Open({ { "Coarse Grinding Stone", "Blacksmithing", 50, stone } })
check(T.Level(3326) == 50, "my new reading replaces one from a fast clock")
Tick(15)

---------------------------------------------------------------------------------------------------
-- Catching up

sent = {}
Say({ t = "REQ", w = "TRN", h = {} }, "WHISPER", "Bandit Heeler")
Tick(5)
out = Get("TRN", "WHISPER")
check(#out == 1 and out[1].to == "Bandit Heeler" and out[1].m.l[3326] % 1000 == 50, "asked: the levels that differ go back")
local ask = Get("REQ", "WHISPER")
check(#ask == 1 and ask[1].m.b == true and #ask[1].m.h == 16, "and I ask back, once")
local sums = ask[1] and ask[1].m.h

sent = {}
Tick(61)
Say({ t = "REQ", w = "TRN", h = sums, b = true }, "WHISPER", "Bandit Heeler")
Tick(5)
check(#sent == 0, "the same levels: no answer")
Say({ t = "REQ", w = "TRN", h = {}, b = true }, "WHISPER", "Bandit Heeler")
Tick(5)
check(#Get("REQ", "WHISPER") == 0 and #Get("TRN", "WHISPER") == 1, "asked back: answered, but never asks again")

sent = {}
Say({ t = "TRN", l = { [2331] = R(25) } }, "WHISPER", "Bandit Heeler")
check(T.Level(2331) == 25, "the copies I asked back for are kept")
Tick(10)
out = Get("TRN", "GUILD")
local n = 0
for _ in pairs(out[1] and out[1].m.l or {}) do n = n + 1 end
check(#out == 1 and n == 1 and out[1].m.l[2331] ~= nil, "and only what was new is passed on to the guild")
Tick(61)
sent = {}
for _ = 1, 6 do Say({ t = "REQ", w = "TRN", h = {}, b = true }, "WHISPER", "Bluey Heeler") end
Tick(10)
check(#Get("TRN", "WHISPER") == 3, "too many asks in a minute: only three answered")

-- A full set fits in the messages.
sent = {}
Tick(61)
local all, count = {}, 0
for id in pairs(ns.RecipeSkillEst) do
    all[id] = R(300); count = count + 1
    if count % 200 == 0 then Say({ t = "TRN", l = all }, "GUILD", "Bluey Heeler"); all = {} end
end
Say({ t = "TRN", l = all }, "GUILD", "Bluey Heeler")
check(T.Count() == count, "every estimate can be replaced (" .. count .. ")")
Say({ t = "REQ", w = "TRN", h = {}, b = true }, "WHISPER", "Bluey Heeler")
Tick(120)
n = 0
for _, m in ipairs(Get("TRN", "WHISPER")) do for _ in pairs(m.m.l) do n = n + 1 end end
check(n == count, "and all of them can be sent (" .. n .. ")")
-- The message log is saved: its lines about trainer levels never name a guildie.
Say({ t = "TRN", l = { [3326] = R(50) } }, "GUILD", "Bluey Heeler")
Tick(600)
Say({ t = "TRN", l = { [3326] = R(50) } }, "WHISPER", "Bandit Heeler")
Say({ t = "REQ", w = "TRN", h = {} }, "WHISPER", "Bluey Heeler")
ns.Comm.Send({ t = "TRN", l = { [3326] = R(50) } }, "WHISPER", "Bandit Heeler")
local kinds, named = {}, nil
for _, line in ipairs(ns.GetLog()) do
    if line:find("levels from trainers", 1, true) then
        if line:find("Heeler", 1, true) then named = line end
        for _, kind in ipairs({ "got recipe levels", "got request", "sent my recipe levels", "sent my request", "dropped" }) do
            if line:find(kind, 1, true) then kinds[kind] = true end
        end
    end
end
check(named == nil, "the log names nobody: " .. tostring(named))
check(kinds["got recipe levels"] and kinds["got request"] and kinds["sent my recipe levels"]
    and kinds["sent my request"] and kinds["dropped"], "and every kind of line was checked")
check(#ERRORS == 0, "no errors: " .. tostring(ERRORS[1]))
