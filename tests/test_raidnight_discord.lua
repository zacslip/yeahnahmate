-- Raid records linked to Discord raids (Zacslip, 9 Dec: raids are organised on Discord, so the stats
-- link to Discord's raid and team, not to a raid posted in the addon). A Barrow Deeps 10 on Discord with
-- two teams (groups 1-2 = Team A, 4-5 = Team B). The record picks the team my group is in, picks again
-- while people drift in after zoning, keeps it after the first kill, takes roles from Discord, and the
-- stats then have attendance and on time. Not linked: a raid 4 hours away, another raid, Teams off.
math.randomseed(43)
YeahNahMateDB = nil
FAKE.myRank = 4
RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
-- The fake clock is in 2025 and fake guildies announce this build: no 10 Dec clear, any version records.
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
RAID_TEAMS = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RN, RP, RS = ns.RaidNight, ns.RaidPlan, ns.RaidStats
local OUT = {}
ns.Listen("SENT", function(m) OUT[#OUT + 1] = m end)

-- Discord: Barrow Deeps starting in 10 minutes. Team A (groups 1, 2): Bluey (tank) and 9 others.
-- Team B (groups 4, 5): Chilli and Bingo (healers) and 8 others. Me (Ned Jones) isn't on it: a fill-in.
-- Two more signed up, not placed (the bench, shared by both teams).
local START = GetServerTime() + 600
local signups, slots = {}, {}
local function Add(name, uid, cls, spec, role, g, o)
    signups[#signups + 1] = { n = name, u = uid, c = cls, s = spec, r = role, st = "primary" }
    if g then slots[#slots + 1] = { n = name, u = uid, c = cls, s = spec, g = g, o = o } end
end
Add("Bluey Heeler", "1", "Tank", "Protection", "Tanks", 1, 1)
for i = 2, 10 do Add("A" .. i, "a" .. i, "Mage", "Frost", "Ranged", i <= 5 and 1 or 2, (i - 1) % 5 + 1) end
Add("Chilli Heeler", "2", "Priest", "Holy", "Healers", 4, 1)
Add("Bingo Heeler", "3", "Priest", "Holy", "Healers", 4, 2)
for i = 3, 10 do Add("B" .. i, "b" .. i, "Rogue", "Combat", "Melee", i <= 5 and 4 or 5, (i - 1) % 5 + 1) end
Add("Spare One", "s1", "Mage", "Fire", "Ranged")
Add("Spare Two", "s2", "Mage", "Fire", "Ranged")
YeahNahMateLinkData = { v = 1, at = GetServerTime() - 60, raids = {
    { id = "900000000000000011", title = "WEDNESDAY NIGHT - Barrow Deeps - 10", start = START, leader = "Lead",
      read = GetServerTime() - 60, hasComp = true, signups = signups, slots = slots },
    { id = "900000000000000012", title = "THURSDAY - Hyjal Summit 20", start = GetServerTime() + 900, leader = "Lead",
      read = GetServerTime() - 60, hasComp = false, signups = {}, slots = {} },
} }
ns.RaidTeams.Load()

-- The model: my group's team.
local f = RP.FindTeam("bd", GetServerTime(), { ["Ned Jones"] = true, ["Chilli Heeler"] = true })
check(f and f.index == 2 and #f.team.people == 10 and f.teams == 2 and f.bench == 2, "FindTeam: Chilli's team (B, 10 placed, bench 2)")
f = RP.FindTeam("bd", GetServerTime(), { ["Ned Jones"] = true })
check(f == nil, "nobody of mine placed: no match (a pug at the same time isn't ours)")
check(RP.FindTeam("on", GetServerTime(), { ["Ned Jones"] = true }) == nil, "another raid: no link")
check(RP.FindTeam("bd", GetServerTime() + 4 * 3600, { ["Ned Jones"] = true }) == nil, "4 hours off: no link")
check(RP.DiscordRole("900000000000000011", "Bluey Heeler") == "t" and RP.DiscordRole("900000000000000011", "Chilli Heeler") == "h",
    "roles from Discord (Bluey tank, Chilli healer)")

-- The game: Barrow Deeps, my group Chilli and Bingo (Team B). I lead.
function GetInstanceInfo() return "Barrow Deeps", "raid", 0, "", 10, 0, false, 1 end
FAKE.group, FAKE.party = 3, { "Chilli Heeler" }
FAKE.groupLeader, FAKE.leader = "Ned Jones", true
FireEvent("GROUP_ROSTER_UPDATE")
local n = RN.Current()
check(n and n.r == "bd", "the record starts")
check(n.p == "d:900000000000000011/2" and n.pa == START, "linked to the Discord raid, Team B, its start time")
check(n.pi == 10 and n.ps == 11, "placed 10 in Team B; sign-ups 10 + half the bench of 2 = 11")

-- Bingo joins; a wipe, then a kill with all three there.
FAKE.group, FAKE.party = 3, { "Chilli Heeler", "Bingo Heeler" }
FireEvent("GROUP_ROSTER_UPDATE")
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10)
Tick(30)
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 0)
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10)
Tick(60)
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 1)
local roles = {}
for i, k in ipairs(n.m) do roles[k] = n.ro[i] end
check(roles["Chilli Heeler"] == "h" and roles["Bingo Heeler"] == "h", "members get their Discord roles")
check(roles["Ned Jones"] == "", "a fill-in not on Discord: no role")
local att = RS.NightAttendance(n)
check(att and math.abs(att - 0.3) < 0.001, "attendance: 3 at the kill of 10 placed (" .. tostring(att) .. ")")
check(RS.OnTime(n) == true, "on time: in before the Discord start + 15 min")

-- After the first kill the team stays, even if the group changes to Team A's people.
FAKE.group, FAKE.party = 2, { "Bluey Heeler" }
FireEvent("GROUP_ROSTER_UPDATE")
FireEvent("ENCOUNTER_START", 3002, "Second", 1, 10)
Tick(30)
FireEvent("ENCOUNTER_END", 3002, "Second", 1, 10, 1)
check(n.p == "d:900000000000000011/2" and n.pi == 10, "after a kill: still Team B")
for i, k in ipairs(n.m) do roles[k] = n.ro[i] end
check(roles["Bluey Heeler"] == "t", "a late joiner still gets their Discord role (Bluey tank)")

-- The record that goes to the guild carries the link.
local sentRN
for _, m in ipairs(OUT) do if m.t == "RN" then sentRN = m end end
check(sentRN and sentRN.p == n.p and sentRN.pi == 10 and sentRN.pa == START, "the record sent to the guild carries the link")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")

-- Before the first kill, the team is picked again as people arrive: a new record with Bluey first.
RN.cur = nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
FAKE.group, FAKE.party = 2, { "Chilli Heeler" }
FireEvent("GROUP_ROSTER_UPDATE")
n = RN.Current() or RN.Check()
check(n and n.p == "d:900000000000000011/2", "zoned in with Chilli: Team B")
FAKE.group, FAKE.party = 4, { "Chilli Heeler", "Bluey Heeler", "Bandit Heeler" }
FireEvent("GROUP_ROSTER_UPDATE")
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10)
Tick(20)
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 0)
check(n.p == "d:900000000000000011/2", "a wipe with one of each team: stays on B (a tie isn't a change)")
-- Chilli was only helping out: she leaves, Bluey (Team A) stays. Before any kill, the team follows.
FAKE.group, FAKE.party = 2, { "Bluey Heeler" }
FireEvent("GROUP_ROSTER_UPDATE")
FireEvent("ENCOUNTER_START", 3001, "Gravelord", 1, 10)
Tick(20)
FireEvent("ENCOUNTER_END", 3001, "Gravelord", 1, 10, 0)
check(n.p == "d:900000000000000011/1" and n.pi == 10, "no kill yet and the group is Team A's: picked again, Team A")

-- Fallback: Bluey leads and records but has no Discord data. His copies come without a link; mine
-- keeps the link it made (the raid, time, counts and roles).
RN.cur = nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
local Ser = LibStub("AceSerializer-3.0")
local function Msg(t) t.v = 1; return Ser:Serialize(t) end
INJECT("YNM", Msg({ t = "HI", ver = ns.VERSION }), "GUILD", "Bluey Heeler")
FAKE.group, FAKE.party = 4, { "Chilli Heeler", "Bingo Heeler", "Bluey Heeler" }
FAKE.groupLeader, FAKE.leader = "Bluey Heeler", false
FireEvent("GROUP_ROSTER_UPDATE")
local mine = RN.Current()
check(mine and mine.p == "d:900000000000000011/2", "my copy is linked (Team B: Chilli and Bingo)")
local theirs = { t = "RN", n = "Bluey Heeler@" .. mine.at, r = "bd", at = mine.at, m = { "Bluey Heeler", "Ned Jones", "Chilli Heeler", "Bingo Heeler" },
    c = { "WARRIOR", "SHAMAN", "PRIEST", "PRIEST" }, ro = { "t", "", "h", "h" }, x = {}, e = {}, l = {}, g = 0, nv = GetServerTime(),
    rf = 2, p = "d:900000000000000011/2", pa = START, pi = 10 }
INJECT("YNM", Msg(theirs), "GUILD", "Bluey Heeler"); Tick(2)
local now = RN.Current()
check(now and now.k == theirs.n, "Bluey's record is taken (his key) [" .. tostring(now and now.k) .. " vs " .. theirs.n .. "]")
check(now.p == "d:900000000000000011/2" and now.pa == START and now.pi == 10, "and keeps my copy's link")
local r3 = {}
for i, k in ipairs(now.m) do r3[k] = now.ro[i] end
check(r3["Chilli Heeler"] == "h" and r3["Bluey Heeler"] == "t", "and the Discord roles")
Tick(5)
theirs.nv = GetServerTime() + 1
INJECT("YNM", Msg(theirs), "GUILD", "Bluey Heeler"); Tick(2)
check(RN.Current().p == "d:900000000000000011/2", "a newer copy from Bluey without a link: still linked")
-- A copy that has its own link keeps it.
theirs.nv, theirs.p, theirs.pa, theirs.pi, theirs.ps = GetServerTime() + 2, "d:900000000000000011/1", START, 10, 11
INJECT("YNM", Msg(theirs), "GUILD", "Bluey Heeler"); Tick(2)
check(RN.Current().p == "d:900000000000000011/1", "a copy with its own link: that link")
FAKE.groupLeader, FAKE.leader = "Ned Jones", true

-- Teams off: no Discord link.
RN.cur = nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
ns.RaidTeams.ON = false
n = RN.Check()
check(n and n.p == nil and n.pi == nil, "Teams off: not linked")
ns.RaidTeams.ON = true
check(#ERRORS == 0, "no errors at the end (" .. (ERRORS[1] or "none") .. ")")
