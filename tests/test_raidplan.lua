-- RaidPlan.lua: one raid model for the addon's own raids and Discord's (Raid-Helper) raids.
-- Teams by raid size (a Barrow Deeps 10 comp with 20 placed in groups 1, 2, 4, 5 = two teams; a
-- Hyjal 20 with a skipped group = one team), the gap rule when the raid can't be told from the title,
-- no comp = everyone on the bench, Absence counted not listed, Raid-Helper classes and roles, the
-- addon's own raid (In = placed, signed up and bench = the bench), and All(): soonest first, Discord
-- raids only while Teams is on.
math.randomseed(37)
YeahNahMateDB = nil
FAKE.myRank = 4

local NOW = GetServerTime()
local function U(name, uid, cls, spec, role, st) return { n = name, u = uid, c = cls, s = spec, r = role or "Melee", st = st or "primary" } end
local function S(name, uid, cls, spec, g, o) return { n = name, u = uid, c = cls, s = spec, g = g, o = o } end

-- Barrow Deeps 10: 20 placed in groups 1, 2, 4, 5 (two raids of 10), 2 more signed up, 1 away.
local bdSign, bdSlots = {}, {}
local groupsBD = { 1, 2, 4, 5 }
for i = 1, 20 do
    local g = groupsBD[math.floor((i - 1) / 5) + 1]
    local uid = "b" .. i
    bdSign[#bdSign + 1] = U("Raider" .. i, uid, i == 1 and "Tank" or "Mage", i == 1 and "Protection" or "Frost",
        i == 1 and "Tanks" or "Ranged")
    bdSlots[#bdSlots + 1] = S("Raider" .. i, uid, i == 1 and "Tank" or "Mage", i == 1 and "Protection" or "Frost", g, (i - 1) % 5 + 1)
end
bdSign[#bdSign + 1] = U("Spare One", "s1", "Priest", "Holy", "Healers")
bdSign[#bdSign + 1] = U("Spare Two", "s2", "Rogue", "Combat", "Melee", "bench")
bdSign[#bdSign + 1] = U("Away Guy", "a1", "Absence", "Absence", "", "absence")

-- Hyjal 20: 20 placed in groups 1, 2, 3, 5 (the leader skipped 4): still one raid.
local hySign, hySlots = {}, {}
local groupsHY = { 1, 2, 3, 5 }
for i = 1, 20 do
    local uid = "h" .. i
    hySign[#hySign + 1] = U("Hyjaler" .. i, uid, "Warrior", "Fury")
    hySlots[#hySlots + 1] = S("Hyjaler" .. i, uid, "Warrior", "Fury", groupsHY[math.floor((i - 1) / 5) + 1], (i - 1) % 5 + 1)
end

YeahNahMateLinkData = { v = 1, at = NOW - 600, raids = {
    { id = "1", title = "WEDNESDAY NIGHT - Barrow Deeps - 10", start = NOW + 86400, leader = "Lead", read = NOW - 600,
      hasComp = true, signups = bdSign, slots = bdSlots },
    { id = "2", title = "THURSDAY NIGHT - Hyjal Summit: 20", start = NOW + 2 * 86400, leader = "Lead", read = NOW - 600,
      hasComp = true, signups = hySign, slots = hySlots },
    { id = "3", title = "SATURDAY DAY - Onyxia's Lair: 40-player raid", start = NOW + 4 * 86400, leader = "Lead",
      read = NOW - 600, hasComp = false, signups = { U("Bluey", "x1", "Warrior", "Arms"), U("Bingo", "x2", "Priest", "Holy", "Healers") }, slots = {} },
    { id = "4", title = "Mystery night", start = NOW + 5 * 86400, leader = "Lead", read = NOW - 600, hasComp = true,
      signups = {}, slots = { S("M1", "m1", "Mage", "Fire", 1, 1), S("M2", "m2", "Mage", "Fire", 3, 1) } },
    { id = "5", title = "Long gone - Barrow Deeps", start = NOW - 86400, leader = "Lead", read = NOW - 600, hasComp = false,
      signups = {}, slots = {} },
} }

RAID_TEAMS = true
local ns = LoadAddon("YeahNahMate", "YeahNahMate")
RAID_TEAMS = nil
LOGGED_IN = true
FireEvent("PLAYER_LOGIN")
ns.settings.sharePosition, ns.settings.shareProfessions = false, false
Tick(15)
local RP, L = ns.RaidPlan, ns.L

-- Raid-Helper words.
local c, r = RP.ClassRole("Tank", "Protection", "Tanks")
check(c == "WARRIOR" and r == "t", "a Raid-Helper Tank / Protection = warrior tank")
c, r = RP.ClassRole("Tank", "Guardian", "Tanks")
check(c == "DRUID" and r == "t", "Tank / Guardian = druid tank")
c, r = RP.ClassRole("Priest", "Holy", "Healers")
check(c == "PRIEST" and r == "h", "Priest / Healers = priest healer")
c, r = RP.ClassRole("Mage", "Frost", "Ranged")
check(c == "MAGE" and r == "d", "Mage / Ranged = damage")
c = RP.ClassRole("Absence", "", "")
check(c == "", "Absence: no class")
check(RP.RaidFromTitle("WEDNESDAY NIGHT - Barrow Deeps - 10").size == 10 and RP.RaidFromTitle("x Hyjal Summit").size == 20
    and RP.RaidFromTitle("Onyxia's Lair: 40").size == 40 and RP.RaidFromTitle("Mystery") == nil, "raid size from the title")

-- All: soonest first, the past one gone.
local all = RP.All()
check(#all == 4 and all[1].title:find("Barrow", 1, true) and all[4].title == "Mystery night", "Discord raids listed soonest first, an old one dropped")

-- Barrow Deeps 10: two teams of 10.
local bd = all[1]
check(bd.source == "discord" and bd.size == 10 and bd.rd == "bd" and bd.hasGroups, "Barrow Deeps: size 10 from the title, has groups")
local t = RP.Teams(bd)
check(#t.teams == 2, "20 placed in a 10-player raid = two teams (" .. #t.teams .. ")")
check(t.teams[1].label == string.format(L.RTEAMS_TEAM, "A") and #t.teams[1].people == 10
    and t.teams[1].groups[1] == 1 and t.teams[1].groups[2] == 2, "Team A = groups 1-2, 10 people")
check(t.teams[2].label == string.format(L.RTEAMS_TEAM, "B") and #t.teams[2].people == 10
    and t.teams[2].groups[1] == 4 and t.teams[2].groups[2] == 5, "Team B = groups 4-5, 10 people")
check(#t.bench == 2 and t.away == 1, "two on the bench, one away (not listed)")
local tank
for _, p in ipairs(bd.people) do if p.uid == "b1" then tank = p end end
check(tank and tank.class == "WARRIOR" and tank.role == "t" and tank.status == "in" and tank.group == 1, "a placed tank: class, role, group")
local s = RP.Summary(bd)
check(s.placed == 20 and s.signed == 22 and s.away == 1 and s.teams == 2 and not s.noComp, "Barrow Deeps summary")

-- Hyjal 20, a skipped group: still one team, no label.
t = RP.Teams(all[2])
check(#t.teams == 1 and t.teams[1].label == nil and #t.teams[1].people == 20 and #t.teams[1].groups == 4,
    "Hyjal 20 with group 4 skipped: one team of 20, no team label")

-- Onyxia, no comp: everyone on the bench.
t = RP.Teams(all[3])
check(#t.teams == 0 and #t.bench == 2 and RP.Summary(all[3]).noComp and RP.Summary(all[3]).teams == 0, "no comp: no teams, all on the bench")

-- An unknown raid: the gap rule.
t = RP.Teams(all[4])
check(all[4].size == nil and #t.teams == 2, "size unknown: split where a group is skipped")

-- Names go through RaidTeams.Match (Bluey -> Bluey Heeler).
local bluey
for _, p in ipairs(all[3].people) do if p.uid == "x1" then bluey = p end end
check(bluey and bluey.key == "Bluey Heeler", "Discord names matched to guildies")

-- The addon's own raid: In = placed, signed up and bench = the bench.
local key = ns.Raids.Post({ rd = "hy", at = GetServerTime() + 3600 })
local e = ns.Calendar.Store()[key]
local at = ns.Calendar.NextAt(e)
e.rs = e.rs or {}
e.rs["Bluey Heeler"] = { a = "y", at = at, r = "t" }
e.rs["Bingo Heeler"] = { a = "y", at = at, r = "h" }
e.rs["Chilli Heeler"] = { a = "m", at = at, r = "d" }
ns.Raids.SetIn(key, "Bluey Heeler", true)
all = RP.All()
check(#all == 5 and all[1].source == "game", "the addon's raid listed first (soonest)")
local g = all[1]
check(g.size == 20 and g.title == "Hyjal Summit" and not g.hasGroups, "our raid: size and name from the raid list")
t = RP.Teams(g)
check(#t.teams == 1 and #t.teams[1].people == 1 and t.teams[1].people[1].key == "Bluey Heeler", "In = placed")
check(#t.bench == 2 and t.bench[1].status == "signed" and t.bench[2].status == "bench", "signed up, then bench")
check(t.teams[1].people[1].role == "t", "roles kept")

-- Teams off: only the addon's raids.
ns.RaidTeams.ON = false
all = RP.All()
check(#all == 1 and all[1].source == "game", "Teams off: no Discord raids")
ns.RaidTeams.ON = true

check(#ERRORS == 0, "no errors (" .. (ERRORS[1] or "none") .. ")")
