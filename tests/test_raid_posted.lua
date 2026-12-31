-- A guild without Discord raids (RaidNight.lua LinkPost): a raid posted in the addon makes the raid record
-- a guild raid, also for a raider who never signed up, while at least half the group are guildies.
math.randomseed(44)
YeahNahMateDB = nil
FAKE.myRank = 4
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
for _, who in ipairs({ "Bluey Heeler", "Chilli Heeler", "Bingo Heeler" }) do
    INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "GUILD", who)
end
Tick(15)
local RN = ns.RaidNight
local at = GetServerTime() + 600
INJECT("YNM", Msg({ t = "EVT", id = 7, k = "r", rd = "bd", ti = "Barrow Deeps", note = "", ld = "", at = at, ev = GetServerTime() }), "GUILD", "Bluey Heeler")
INJECT("YNM", Msg({ t = "RSVP", o = "Bluey Heeler", id = 7, a = "y", r = "h", at = at, rv = GetServerTime() }), "GUILD", "Chilli Heeler")
Tick(1)
check(#ns.Raids.List() == 1 and ns.Raids.StatusOf(ns.Raids.List()[1].e, "Chilli Heeler", at) ~= nil, "Bluey's raid, Chilli signed up, I didn't")

-- In the raid. group: { { key, guildie } }
local group = {}
local real = RN.Group
RN.Group = function()
    local out = {}
    for _, g in ipairs(group) do out[#out + 1] = { key = g[1], guild = g[2], class = "MAGE", on = true } end
    return out
end
local place = "Barrow Deeps"
function GetInstanceInfo() return place, "raid", 0, "", 10, 0, false, 1 end
FAKE.group, FAKE.party = 3, { "Chilli Heeler" }

group = { { "Ned Jones", true }, { "Chilli Heeler", true }, { "Pug One" }, { "Pug Two" }, { "Pug Three" } }
FireEvent("GROUP_ROSTER_UPDATE")
local n = RN.Check()
check(n and n.r == "bd", "a record starts")
check(not RN.IsGuild(n), "2 of 5 guildies: not a guild raid")
group = { { "Ned Jones", true }, { "Chilli Heeler", true }, { "Pug One" }, { "Pug Two" } }
RN.Check(); FireEvent("GROUP_ROSTER_UPDATE"); Tick(10)
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10); Tick(90)
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 1); Tick(5)
check(RN.IsGuild(RN.Current()) and RN.Current().p == ns.Raids.List()[1].key, "half guildies: linked to Bluey's raid, though I never signed up")
group = { { "Ned Jones", true }, { "Chilli Heeler", true }, { "Pug One" }, { "Pug Two" }, { "Pug Three" }, { "Pug Four" } }
FireEvent("GROUP_ROSTER_UPDATE"); Tick(10)
check(RN.IsGuild(RN.Current()), "after a kill it stays a guild raid, whoever comes and goes")

-- Nobody of ours on the raid: not linked.
RN.Nights()[RN.cur] = nil; RN.cur = nil
group = { { "Ned Jones", true }, { "Bingo Heeler", true } }
n = RN.Check()
check(n and not RN.IsGuild(n), "nobody in my group is on the posted raid: not linked")
-- Two raids posted: the link follows the one most of the group is on, with its roles, until the first kill.
RN.Nights()[RN.cur] = nil; RN.cur = nil
INJECT("YNM", Msg({ t = "EVT", id = 8, k = "r", rd = "bd", ti = "Barrow Deeps B", note = "", ld = "", at = at, ev = GetServerTime() }), "GUILD", "Bingo Heeler")
Tick(1)
group = { { "Ned Jones", true }, { "Bingo Heeler", true } }
n = RN.Check(); RN.ReadGroup(n)
check(n.p == "Bingo Heeler:8", "first only Bingo: Bingo's raid (" .. tostring(n.p) .. ")")
group = { { "Ned Jones", true }, { "Bingo Heeler", true }, { "Chilli Heeler", true }, { "Bluey Heeler", true } }
RN.ReadGroup(n)
local role
for i, k in ipairs(n.m) do if k == "Chilli Heeler" then role = n.ro[i] end end
check(n.p == "Bluey Heeler:7" and role == "h", "then two on Bluey's: that one, with its roles")
group = { { "Ned Jones", true }, { "Bingo Heeler", true } }
n.e[1] = { i = 1, n = "Gravelord", o = 1, s = 1, f = 60, p = {} }
RN.ReadGroup(n)
check(n.p == "Bluey Heeler:7", "after a kill it stays")
-- A weekly raid has the same key every week: each week is listed, copies of one week once.
local function Week(k, days) return { k = k, r = "bd", at = 1e9 + days * 86400, p = "Bluey Heeler:7", nv = 1, m = {}, c = {}, ro = {}, x = {}, l = {}, e = { { i = 1, n = "Gravelord", o = 1, s = 1, f = 60 } } } end
local nights = RN.Nights()
local saved = {}
for k, v in pairs(nights) do saved[k] = v; nights[k] = nil end
for _, w in ipairs({ Week("a", 0), Week("a2", 0.01), Week("b", 7), Week("c", 14) }) do nights[w.k] = w end
check(#RN.List() == 3, "three weeks of a weekly raid: three raids (" .. #RN.List() .. ")")
for k in pairs(nights) do nights[k] = nil end
for k, v in pairs(saved) do nights[k] = v end
-- Raids off: nothing is recorded.
RN.Nights()[RN.cur] = nil; RN.cur = nil
ns.GuildData().board = ns.GuildData().board or {}
ns.GuildData().board.feat = { off = { raids = true }, by = "Chilli Heeler", ev = 5 }
check(RN.Check() == nil, "Raids switched off: no record")
RN.Group = real
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
