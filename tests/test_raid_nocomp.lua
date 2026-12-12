-- A Discord raid with no comp (13 Dec: Saturday's Onyxia 40 had 58 sign-ups and no groups, so its kill
-- never linked to it, stayed private and was never shared). Now: no comp = one team of everyone signed
-- up (not Tentative, Bench or Absence); a record made before the raid could link (or by an older
-- version) links when matched again within a week and goes out; raids the lists dropped are remembered
-- on this PC for a week so the link can still be made; a copy the guild already has isn't sent again.
math.randomseed(44)
YeahNahMateDB = nil
FAKE.myRank = 4
RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
ns.RaidNight.FRESH_AT, ns.RaidNight.MIN_VER = 0, "0"
RAID_TEAMS = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RN, RP, RT = ns.RaidNight, ns.RaidPlan, ns.RaidTeams
local OUT = {}
ns.Listen("SENT", function(m) OUT[#OUT + 1] = m end)
local function SentRN()
    for i = #OUT, 1, -1 do
        local m = OUT[i]
        if m.t == "RN" or m.t == "RNP" then return m end
    end
end

-- Discord: an Onyxia 40 in 10 minutes, sign-ups only. Chilli signed up, Bingo is Tentative, Bandit
-- is away (Absence), Bluey on the bench, three others signed up.
local START = GetServerTime() + 600
local ONY = { id = "900000000000000021", title = "SATURDAY DAY - Onyxia's Lair: 40-player raid", start = START,
    leader = "Lead", read = GetServerTime() - 60, hasComp = true, slots = {}, signups = {
        { n = "Chilli Heeler", u = "2", c = "Priest", s = "Holy", r = "Healers", st = "primary" },
        { n = "Bingo Heeler", u = "3", c = "Tentative", s = "Holy", r = "Healers", st = "tentative" },
        { n = "Bandit Heeler", u = "4", c = "Absence", s = "", r = "", st = "absence" },
        { n = "Bluey Heeler", u = "1", c = "Bench", s = "Protection", r = "Tanks", st = "bench" },
        { n = "Other One", u = "5", c = "Mage", s = "Frost", r = "Ranged", st = "primary" },
        { n = "Other Two", u = "6", c = "Mage", s = "Frost", r = "Ranged", st = "primary" },
        { n = "Other Three", u = "7", c = "Rogue", s = "Combat", r = "Melee", st = "primary" },
    } }
local BD = { id = "900000000000000022", title = "SUNDAY - Barrow Deeps 10", start = START + 86400, leader = "Lead",
    read = GetServerTime() - 60, hasComp = false, slots = {}, signups = {} }

YeahNahMateLinkData = { v = 1, at = GetServerTime() - 60, raids = { ONY, BD } }
RT.Load()

local f = RP.FindTeam("on", GetServerTime(), { ["Ned Jones"] = true, ["Chilli Heeler"] = true })
check(f and f.plan.raid.id == ONY.id and f.index == 1 and f.teams == 1,
    "no comp: my group links to the raid (Chilli signed up)")
check(f and #f.team.people == 4 and f.bench == 2,
    "the team is the 4 signed up; Tentative and Bench are the bench, Absence left out (" ..
    tostring(f and #f.team.people) .. ", " .. tostring(f and f.bench) .. ")")
check(RP.FindTeam("on", GetServerTime(), { ["Ned Jones"] = true, ["Bingo Heeler"] = true }) == nil,
    "only a Tentative guildie in my group: no link")
check(RP.FindTeam("on", GetServerTime(), { ["Ned Jones"] = true, ["Bluey Heeler"] = true }) == nil,
    "only a benched guildie in my group: no link")
check(RP.Summary(RP.FromDiscord(RT.Raids()[1])).noComp == true, "the Raids list still says no comp")

-- The game: Onyxia, my group has Chilli. A kill. The record links and goes to the guild.
function GetInstanceInfo() return "Onyxia's Lair", "raid", 0, "", 40, 0, false, 249 end
FAKE.group, FAKE.party = 2, { "Chilli Heeler" }
FAKE.groupLeader, FAKE.leader = "Ned Jones", true
FireEvent("GROUP_ROSTER_UPDATE")
local n = RN.Current() or RN.Check()
check(n and n.r == "on" and n.p == "d:" .. ONY.id .. "/1" and n.pa == START, "the Onyxia record links to the Discord raid")
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(60)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
Tick(5)
local m = SentRN()
check(m and (m.t == "RNP" or m.p == n.p), "the kill goes to the guild")

-- Half the group must be guildies (Zacslip, 10 Dec, back 13 Dec). Chilli is signed up for the guild's
-- Onyxia but joins a pug at the same time: she and I with three strangers. Not a guild raid.
RN.cur = nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
FAKE.group, FAKE.party = 5, { "Chilli Heeler", "Pug One", "Pug Two", "Pug Three" }
FireEvent("GROUP_ROSTER_UPDATE")
n = RN.Current() or RN.Check()
RN.ReadGroup(n)
check(n and n.p == nil, "2 guildies of 5: the pug doesn't link to the guild raid [" .. tostring(n and n.p) .. "]")
OUT = {}
FireEvent("ENCOUNTER_START", 1084, "Onyxia", 1, 40)
Tick(60)
FireEvent("ENCOUNTER_END", 1084, "Onyxia", 1, 40, 1)
Tick(60)
check(SentRN() == nil and not RN.IsGuild(n), "its kill stays on this PC")
check(RN.Relink() == 0 and n.p == nil, "matched again later: still not a guild raid")
-- Half and half: a guild raid with pugs filling in.
RN.cur = nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
FAKE.group, FAKE.party = 4, { "Chilli Heeler", "Pug One", "Pug Two" }
FireEvent("GROUP_ROSTER_UPDATE")
n = RN.Current() or RN.Check()
RN.ReadGroup(n)
check(n and n.p == "d:" .. ONY.id .. "/1", "2 guildies of 4: half is enough, it links")
-- Before a kill the link follows the group: two more strangers join, under half now.
FAKE.group, FAKE.party = 6, { "Chilli Heeler", "Pug One", "Pug Two", "Pug Three", "Pug Four" }
FireEvent("GROUP_ROSTER_UPDATE")
Tick(5)
check(n.p == nil, "2 of 6 before any kill: the link is dropped")
FAKE.group, FAKE.party = 2, { "Chilli Heeler" }
FireEvent("GROUP_ROSTER_UPDATE")
Tick(5)
check(n.p == "d:" .. ONY.id .. "/1", "the strangers leave: linked again")
check(RN.HalfGuild({ m = { "a" }, x = { "WARRIOR", "MAGE" }, gs = 3 }) == false
    and RN.HalfGuild({ m = { "a", "b" }, x = { "MAGE" }, gs = 3 }) == true
    and RN.HalfGuild({ m = { "a", "b", "c" }, x = {}, gs = 0 }) == true,
    "a saved record: guildies it holds against the biggest the group was")
FAKE.group, FAKE.party = 0, {}

-- Saturday as it happened: the record was made while it couldn't link (it stayed on this PC).
-- The new version matches it again at log-in, days later, after the app dropped the raid.
RN.cur = nil
for k in pairs(RN.Nights()) do RN.Nights()[k] = nil end
function GetInstanceInfo() return "Orgrimmar", "none", 0, "", 0, 0, false, 1 end
FAKE.group, FAKE.party = 0, {}
local old = { k = "Ned Jones@" .. (START + 300), r = "on", at = START + 300, lt = START + 900, by = "Ned Jones",
    m = { "Ned Jones", "Chilli Heeler" }, c = { "SHAMAN", "MAGE" }, ro = { "", "" }, x = {},
    e = { { i = 1084, nm = "Onyxia", s = START + 600, t = START + 700, o = 1 } }, l = {}, g = 0, nv = START + 900, mine = true }
RN.Nights()[old.k] = old
check(not RN.IsGuild(old), "Saturday's record: not linked, private")
NOW = NOW + 2 * 86400                                    -- two days later
YeahNahMateLinkData = { v = 1, at = GetServerTime() - 60, raids = { BD } }   -- the app dropped Onyxia
RT.Load()
check(#RT.Raids() == 1 and RT.Raids()[1].id == BD.id, "the lists no longer have Onyxia")
check(#RT.Known() == 2, "but this PC remembers it for the record links")
OUT = {}
check(RN.Relink() == 1, "matched again: it links now")
check(old.p == "d:" .. ONY.id .. "/1", "linked to Saturday's Onyxia")
m = SentRN()
check(m ~= nil, "and goes out to the guild")

-- Another raider's copy is already here: mine links but isn't sent again.
old.p, old.pa, old.pi, old.ps = nil, nil, nil, nil
RN.Nights()["Chilli Heeler@1"] = { k = "Chilli Heeler@1", r = "on", at = START + 300, p = "d:" .. ONY.id .. "/1",
    m = { "Chilli Heeler" }, c = { "MAGE" }, ro = { "" }, x = {}, e = { { i = 1084, o = 1 } }, l = {}, g = 0, nv = 5 }
OUT = {}
check(RN.Relink() == 1 and old.p ~= nil, "my copy links")
check(SentRN() == nil, "the guild already has a copy: mine isn't sent")

-- A week on, the remembered raid is gone.
NOW = NOW + 6 * 86400
RT.Load()
check(#RT.Known() == 1, "8 days after its start the remembered raid is dropped")
local g = ns.GuildData()
check(g.rtSeen[ONY.id] == nil and g.rtSeen[BD.id] ~= nil, "the saved list keeps only the last week")
check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
