-- The check of the review's own fixes, 29 Dec: raid records never mix teams, bring resets back, count an item
-- twice or all go out at once; the recorder takes the pulls it lacks from an older copy; a weekly raid's
-- records count one by one; a weekly event can move further than a week; a lineup moves with its raid; the
-- loot master pick for someone who left and came back; claims, meetings and gatherings that ended.
math.randomseed(31)
YeahNahMateDB = nil
FAKE.myRank = 0
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
local out = {}                  -- what I send (caught before a big message is cut up)
ns.Listen("SENT", function(m, channel, target) out[#out + 1] = { m = m, channel = channel, target = target } end)
local function Sent(t, from)
    local list = {}
    for i = (from or 1), #out do if out[i].m.t == t then list[#list + 1] = out[i] end end
    return list
end
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
for _, who in ipairs({ "Bluey Heeler", "Bingo Heeler", "Chilli Heeler" }) do INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "WHISPER", who) end
Tick(70)
local DAY, WEEK = 86400, 7 * 86400
local now = GetServerTime()

---------------------------------------------------------------------------------------------------
-- Raid records.
local RN = ns.RaidNight
RN.FRESH_AT, RN.MIN_VER = 0, "0"
local t0 = now - 7000
local function Pull(i, s, f, o) return { i = i, n = "Boss " .. i, s = t0 + s, f = t0 + f, o = o or 1 } end
local function Rec(k, p, li, e, l, nv)
    return { k = k, r = "bd", p = p, li = li, at = t0, lt = t0 + 100, nv = nv or t0, x = {}, g = 0,
        m = { "Ned Jones", "Bluey Heeler" }, c = { "SHAMAN", "WARRIOR" }, ro = { "h", "t" }, e = e, l = l or {} }
end
check(RN.Merge(Rec("a", "d:5/2", nil, {}), Rec("b", "d:5/1", nil, { Pull(1, 0, 100) })) == 0, "another team's bosses stay out")
check(RN.Merge(Rec("a", "d:5", 11, {}), Rec("b", "d:5", 12, { Pull(1, 0, 100) })) == 0, "another lockout's too")
check(RN.Merge(Rec("a", "d:5", nil, {}), Rec("b", nil, 12, { Pull(1, 0, 100) })) == 1, "not known on one side: the same raid")
check(RN.Merge(Rec("a", "d:5", nil, { Pull(2, 500, 600) }), Rec("b", "d:5", nil, { Pull(1, 100, 100, 0), Pull(1, 200, 220, 0), Pull(1, 300, 390, 0) })) == 1,
    "a reset (short, or no known length) isn't brought back; a real wipe is")
local a = Rec("a", "d:5", nil, { Pull(2, 500, 600) }, { { i = 77, e = 0, c = "MAGE", q = 4 } })
RN.Merge(a, Rec("b", "d:5", nil, { Pull(1, 0, 100) }, { { i = 77, e = 1, c = "MAGE", q = 4 }, { i = 78, e = 1, c = "MAGE", q = 4 } }))
local l77, l78 = {}, 0
for _, l in ipairs(a.l) do if l.i == 77 then l77[#l77 + 1] = l.e else l78 = l78 + 1 end end
check(#l77 == 1 and l77[1] == 1 and l78 == 1, "a drop they had as trash loot goes to its boss, once")

local nights = RN.Nights()
local function Wire(rec) return { t = "RN", rf = RN.RF, n = rec.k, r = rec.r, p = rec.p, at = rec.at, nv = rec.nv, g = 0, x = {}, m = rec.m, c = rec.c, ro = rec.ro, e = rec.e, l = rec.l } end
-- I record, joined at boss 3; a raider's fuller but older copy arrives.
local mine = Rec("Ned Jones@5", "d:6", nil, { Pull(3, 1900, 2100) }, {}, now)
mine.mine = true
nights[mine.k] = mine
RN.cur = mine.k
local from = #out + 1
INJECT("YNM", Msg(Wire(Rec("Ned Jones@5", "d:6", nil, { Pull(1, 100, 300), Pull(3, 1900, 2100) }, {}, now - 50))), "GUILD", "Bluey Heeler"); Tick(1)
check(#nights["Ned Jones@5"].e == 2, "an older copy with a boss mine lacks: taken from it")
-- The group is gone: I wait my turn, and stay quiet when someone else has sent it.
check(#Sent("RN", from) == 0, "no group any more: it isn't sent straight away")
INJECT("YNM", Msg(Wire(Rec("Ned Jones@5", "d:6", nil, { Pull(1, 100, 300), Pull(3, 1900, 2100) }, {}, now + 1))), "GUILD", "Bluey Heeler"); Tick(60)
check(#Sent("RN", from) == 0, "someone else sent the whole one first: not at all")
-- My record is Team 1's; Team 2's comes in with me in it, from someone in my group.
nights["Ned Jones@5"].p = "d:7/1"
FAKE.group = 2; FAKE.party = { "Bluey Heeler" }
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
INJECT("YNM", Msg(Wire(Rec("Bluey Heeler@9", "d:7/2", nil, { Pull(1, 5000, 5100) }, {}, now))), "GUILD", "Bluey Heeler"); Tick(1)
check(nights["Ned Jones@5"] and #nights["Ned Jones@5"].e == 2 and #nights["Bluey Heeler@9"].e == 1, "both teams' records stay, unmixed")
check(RN.cur == "Bluey Heeler@9", "and I'm in Team 2's now")
RN.cur = nil
for k in pairs(nights) do nights[k] = nil end
-- A weekly raid posted in the addon: the same p every week.
for w = 0, 2 do
    local r = Rec("w@" .. w, "Bluey Heeler:12", nil, { Pull(1, 0, 100) })
    r.at = now - (RN.KEEP_DAYS + 1) * DAY - w * WEEK
    nights[r.k] = r
end
local young = Rec("w@young", "Bluey Heeler:12", nil, { Pull(1, 0, 100) }); nights[young.k] = young
local kills = (RN.Totals().kills or {})["bd:1"] or 0
check(RN.Prune() == 3 and nights["w@young"] and RN.Totals().kills["bd:1"] == kills + 3, "three old weeks counted one by one, this week's stays")

---------------------------------------------------------------------------------------------------
-- Weekly events and lineups.
local C, Raids = ns.Calendar, ns.Raids
local first = now - 4 * WEEK + 6 * DAY
local function Weekly(id, k) C.Store()["Ned Jones:" .. id] = { owner = "Ned Jones", id = id, title = "Dance", at = first, k = k or "s", w = true, v = first, im = 0,
    nt = 0, nh = 0, nd = 0, note = "", rs = { ["Bluey Heeler"] = { a = "y", at = now + 6 * DAY, v = 1 } }, direct = true } return C.Store()["Ned Jones:" .. id] end
for _, days in ipairs({ 8, 7, 1, -2 }) do
    local e = Weekly(40)
    local to = now + (6 + days) * DAY
    C.Save("Ned Jones:40", { title = "Dance", at = to, k = "s", w = true })
    check(C.NextAt(e) == to and #C.Answers(e, to).y == 1, "moved by " .. days .. " days: on the day I picked, with who's going")
end
local e = Weekly(41, "r")
e.rd, e.ln, e.lv = "hy", { "Bluey Heeler" }, now - DAY / 2
Raids.Post({ rd = "hy", at = now + 2 * DAY, w = true }, "Ned Jones:41")
check(C.NextAt(e) == now + 2 * DAY and Raids.StatusOf(e, "Bluey Heeler") == "in", "a weekly raid moved four days earlier keeps this week's lineup")

---------------------------------------------------------------------------------------------------
-- The loot master pick, for someone who left and came back.
FAKE.leader = true
FAKE.group = 3; FAKE.party = { "Bluey Heeler", "Bingo Heeler" }
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
Raids.PickLootMaster("Bluey Heeler")
FAKE.group = 2; FAKE.party = { "Bluey Heeler" }
FireEvent("GROUP_ROSTER_UPDATE"); Tick(1)
from = #out + 1
FAKE.group = 3; FAKE.party = { "Bluey Heeler", "Bingo Heeler" }
FireEvent("GROUP_ROSTER_UPDATE"); Tick(8)
check(#Sent("RLM", from) == 1 and Sent("RLM", from)[1].target == "Bingo Heeler", "Bingo left and came back: told again")

---------------------------------------------------------------------------------------------------
-- "I'll make it": only my own word goes to the poster.
local R = ns.Requests
INJECT("YNM", Msg({ t = "RQ", id = 5, ev = now, it = "Linen Bag", n = 1, u = now + DAY, cl = { ns.me } }), "GUILD", "Bluey Heeler"); Tick(61)
from = #out + 1
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "WHISPER", "Bluey Heeler"); Tick(15)
check(#Sent("CL", from) == 0, "named by someone else's copy only: I say nothing")
local r = R.Store()["Bluey Heeler:5"]
R.Claim("Bluey Heeler:5", true)
r.uncl["Alt Jones"] = true
Tick(61); from = #out + 1
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "WHISPER", "Bluey Heeler"); Tick(15)
check(#Sent("CL", from) == 1 and Sent("CL", from)[1].m.x == nil, "my own click: I do, whatever another character of mine took back")
INJECT("YNM", Msg({ t = "RQ", id = 5, ev = now + 1, it = "Linen Bag", n = 1, u = now + DAY, cl = { "Alt Jones" } }), "GUILD", "Bluey Heeler"); Tick(1)
check(not r.cl["Alt Jones"], "and that one isn't put back")

---------------------------------------------------------------------------------------------------
-- An organiser who may no longer run it can still end it.
local CM, G = ns.ClanMeet, ns.Gather
ns.ClanChallenge.deputies.Troll = { who = "Chilli Heeler", un = GetServerTime() + 60, by = "Bluey Heeler" }
INJECT("YNM", Msg({ t = "CMT", r = "Troll", on = true }), "GUILD", "Chilli Heeler"); Tick(1)
check(CM.ActiveFor("Troll") ~= nil, "(a second in command's meeting)")
ns.ClanChallenge.deputies.Troll = nil
INJECT("YNM", Msg({ t = "CMT", r = "Troll" }), "GUILD", "Bingo Heeler"); Tick(1)
check(CM.ActiveFor("Troll") ~= nil, "someone else can't end it")
INJECT("YNM", Msg({ t = "CMT", r = "Troll" }), "GUILD", "Chilli Heeler"); Tick(1)
check(CM.ActiveFor("Troll") == nil, "they can, after their time is up")
now = GetServerTime()
INJECT("YNM", Msg({ t = "EVT", id = 9, ev = now, ti = "Dance", at = now + 1800, k = "s" }), "GUILD", "Bluey Heeler"); Tick(1)
INJECT("YNM", Msg({ t = "GTH", o = "Bluey Heeler", id = 9, at = now + 1800, on = true }), "GUILD", "Bluey Heeler"); Tick(1)
check(G.ActiveFor("Bluey Heeler:9", now + 1800) ~= nil, "(a gathering)")
C.Store()["Bluey Heeler:9"].x = true
INJECT("YNM", Msg({ t = "GTH", o = "Bluey Heeler", id = 9, at = now + 1800 }), "GUILD", "Bluey Heeler"); Tick(1)
check(G.ActiveFor("Bluey Heeler:9", now + 1800) == nil, "its event cancelled: it still ends")

---------------------------------------------------------------------------------------------------
-- Second in command: kept through a /reload, not a longer absence.
local X = ns.ClanChallenge
X.deputies.Orc = { who = "Bingo Heeler", un = GetServerTime() + 1800, by = "Bluey Heeler" }
FireEvent("PLAYER_LOGOUT")
X.deputies.Orc = nil
Tick(400)
ns.Fire("LOGIN"); Tick(1)
check(not ns.Clans.IsDeputy("Bingo Heeler", "Orc"), "away for longer: not assumed")

check(#ns.db.errors == 0, "no errors " .. tostring((ns.db.errors[1] or {}).msg))
